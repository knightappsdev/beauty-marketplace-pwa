class ServiceProvidersController < ApplicationController
  before_action :set_service_provider, only: [:show]

  def index
    @service_providers = ServiceProvider.active
                                        .with_active_subscription
                                        .includes(:user, :services, :reviews)
    
    # Location-based search
    @user_location = detect_user_location
    @location_search = params[:location].present?
    @proximity_results = []
    
    if @location_search
      handle_location_search
    else
      handle_regular_search
    end

    # Filter by city
    if params[:city].present?
      @service_providers = @service_providers.by_city(params[:city])
    end

    # Filter by service category
    if params[:category].present?
      @service_providers = @service_providers.joins(:services)
                                            .where(services: { category: params[:category] })
                                            .distinct
    end

    # Filter by minimum rating
    if params[:min_rating].present?
      @service_providers = @service_providers.by_rating(params[:min_rating])
    end

    # Sort options (location-aware if applicable)
    apply_sorting

    @service_providers = @service_providers.page(params[:page]).per(12)

    # Get available cities and categories for filters
    @available_cities = ServiceProvider.active
                                      .with_active_subscription
                                      .pluck(:city)
                                      .uniq
                                      .compact
                                      .sort

    @available_categories = Service.active
                                  .joins(:service_provider)
                                  .where(service_providers: { active: true })
                                  .pluck(:category)
                                  .uniq
                                  .sort
  end

  def show
    @services = @service_provider.services.active.order(:category, :name)
    @reviews = @service_provider.reviews.approved
                                       .includes(:user)
                                       .order(created_at: :desc)
                                       .page(params[:reviews_page]).per(10)
    
    # Get similar providers - prioritize nearby if user location available
    @similar_providers = find_similar_providers
    
    # Calculate distance if user location is available
    @provider_distance = nil
    if @user_location && @service_provider.coordinates_present?
      @provider_distance = @service_provider.distance_to(
        @user_location[:latitude], 
        @user_location[:longitude]
      )
    end
  end

  private

  def set_service_provider
    @service_provider = ServiceProvider.active
                                      .with_active_subscription
                                      .includes(:user, :services, :reviews)
                                      .find(params[:id])
  end
  
  def detect_user_location
    # Priority order: URL params -> session -> IP geolocation
    if params[:lat].present? && params[:lng].present?
      {
        latitude: params[:lat].to_f,
        longitude: params[:lng].to_f,
        source: 'params'
      }
    elsif session[:user_location].present?
      session[:user_location].symbolize_keys.merge(source: 'session')
    elsif request.remote_ip != '127.0.0.1' && request.remote_ip != '::1'
      # Get location from IP (placeholder - in production use a real service)
      location = GeolocationService.get_location_from_ip(request.remote_ip)
      session[:user_location] = location # Cache for session
      location.merge(source: 'ip')
    else
      nil
    end
  end
  
  def handle_location_search
    location_query = params[:location].strip
    radius_km = (params[:radius] || 50).to_i
    
    # Try to geocode the location query
    geocoded = GeolocationService.geocode_address(location_query)
    
    if geocoded
      # Use the geocoded coordinates
      geo_service = GeolocationService.new(geocoded[:latitude], geocoded[:longitude])
      @proximity_results = geo_service.find_providers_with_distances(radius_km)
      provider_ids = @proximity_results.map { |result| result[:provider].id }
      @service_providers = @service_providers.where(id: provider_ids) if provider_ids.any?
      @search_location = geocoded
    else
      # Fallback to text-based search
      @service_providers = @service_providers.by_location_query(location_query)
    end
  end
  
  def handle_regular_search
    # Traditional search by name, business, or city
    if params[:search].present?
      search_term = params[:search].strip.downcase
      @service_providers = @service_providers.joins(:user)
                                            .where(
                                              "LOWER(business_name) LIKE :search OR LOWER(city) LIKE :search OR LOWER(users.name) LIKE :search",
                                              search: "%#{search_term}%"
                                            )
    end
  end
  
  def apply_sorting
    case params[:sort]
    when 'distance'
      # Sort by distance if location search is active
      if @location_search && @proximity_results.any?
        provider_order = @proximity_results.map { |r| r[:provider].id }
        @service_providers = @service_providers.order(
          Arel.sql("CASE #{provider_order.map.with_index { |id, idx| "WHEN id = #{id} THEN #{idx}" }.join(' ')} END")
        ) if provider_order.any?
      else
        # Default to rating if no location context
        @service_providers = @service_providers.order(rating: :desc, total_reviews: :desc)
      end
    when 'rating'
      @service_providers = @service_providers.order(rating: :desc, total_reviews: :desc)
    when 'reviews'
      @service_providers = @service_providers.order(total_reviews: :desc, rating: :desc)
    when 'name'
      @service_providers = @service_providers.order(:business_name)
    else
      # Default sort - prioritize distance if location search, otherwise rating
      if @location_search && @proximity_results.any?
        # Apply distance sorting directly to avoid recursion
        provider_order = @proximity_results.map { |r| r[:provider].id }
        @service_providers = @service_providers.order(
          Arel.sql("CASE #{provider_order.map.with_index { |id, idx| "WHEN id = #{id} THEN #{idx}" }.join(' ')} END")
        ) if provider_order.any?
      else
        @service_providers = @service_providers.order(rating: :desc, total_reviews: :desc)
      end
    end
  end
  
  def find_similar_providers
    base_query = ServiceProvider.active
                               .with_active_subscription
                               .where.not(id: @service_provider.id)
                               .where('rating >= ?', 4.0)
    
    if @user_location && @service_provider.coordinates_present?
      # Find nearby providers first
      geo_service = GeolocationService.new(@user_location[:latitude], @user_location[:longitude])
      nearby_results = geo_service.find_providers_with_distances(25, limit: 6) # 25km radius
      
      nearby_provider_ids = nearby_results.map { |r| r[:provider].id }
      nearby_providers = base_query.where(id: nearby_provider_ids).limit(3)
      
      if nearby_providers.count < 3
        # Fill with providers from same city/state
        remaining = 3 - nearby_providers.count
        city_providers = base_query.where(
          city: @service_provider.city, 
          state: @service_provider.state
        ).where.not(id: nearby_provider_ids)
        .order(rating: :desc, total_reviews: :desc)
        .limit(remaining)
        
        nearby_providers.to_a + city_providers.to_a
      else
        nearby_providers
      end
    else
      # Fallback to same city/state
      base_query.where(
        city: @service_provider.city, 
        state: @service_provider.state
      ).order(rating: :desc, total_reviews: :desc)
      .limit(3)
    end
  end
end
