class GeolocationService < ApplicationService
  EARTH_RADIUS_KM = 6371.0
  EARTH_RADIUS_MILES = 3959.0
  
  attr_reader :latitude, :longitude, :unit
  
  def initialize(latitude, longitude, unit: :km)
    @latitude = latitude.to_f
    @longitude = longitude.to_f
    @unit = unit.to_sym
  end
  
  # Calculate distance between two points using Haversine formula
  def distance_to(other_lat, other_lng)
    return 0.0 if latitude == other_lat.to_f && longitude == other_lng.to_f
    
    lat1_rad = to_radians(latitude)
    lat2_rad = to_radians(other_lat.to_f)
    delta_lat = to_radians(other_lat.to_f - latitude)
    delta_lng = to_radians(other_lng.to_f - longitude)
    
    # Haversine formula
    a = Math.sin(delta_lat / 2) ** 2 +
        Math.cos(lat1_rad) * Math.cos(lat2_rad) *
        Math.sin(delta_lng / 2) ** 2
    
    c = 2 * Math.asin(Math.sqrt(a))
    
    radius = unit == :miles ? EARTH_RADIUS_MILES : EARTH_RADIUS_KM
    (radius * c).round(2)
  end
  
  # Find service providers within a certain radius
  def find_service_providers_within_radius(radius_km = 50)
    return ServiceProvider.none unless valid_coordinates?
    
    # Convert to bounding box for initial filtering (performance optimization)
    bounding_box = calculate_bounding_box(radius_km)
    
    # Get providers within bounding box first, then calculate exact distances
    providers = ServiceProvider.active
                              .where(
                                latitude: bounding_box[:min_lat]..bounding_box[:max_lat],
                                longitude: bounding_box[:min_lng]..bounding_box[:max_lng]
                              )
    
    # Calculate exact distances and filter
    providers_with_distance = providers.map do |provider|
      distance = distance_to(provider.latitude, provider.longitude)
      next if distance > radius_km
      
      { provider: provider, distance: distance }
    end.compact
    
    # Sort by distance and return providers
    providers_with_distance.sort_by { |item| item[:distance] }
                          .map { |item| item[:provider] }
  end
  
  # Get detailed results with distances
  def find_providers_with_distances(radius_km = 50, limit: 20)
    return [] unless valid_coordinates?
    
    # Convert to bounding box for initial filtering
    bounding_box = calculate_bounding_box(radius_km)
    
    providers = ServiceProvider.active
                              .includes(:user, :reviews, :services)
                              .where(
                                latitude: bounding_box[:min_lat]..bounding_box[:max_lat],
                                longitude: bounding_box[:min_lng]..bounding_box[:max_lng]
                              )
    
    # Calculate distances and filter
    results = []
    providers.find_each do |provider|
      distance = distance_to(provider.latitude, provider.longitude)
      next if distance > radius_km
      
      results << {
        provider: provider,
        distance: distance,
        distance_text: format_distance(distance),
        travel_time: estimate_travel_time(distance)
      }
    end
    
    # Sort by distance and limit results
    results.sort_by { |item| item[:distance] }
           .first(limit)
  end
  
  # Search for service providers by location query (city, address, etc.)
  def self.search_by_location(query, current_lat: nil, current_lng: nil, radius_km: 50)
    return ServiceProvider.none if query.blank?
    
    # If coordinates provided, use proximity search
    if current_lat.present? && current_lng.present?
      geo_service = new(current_lat, current_lng)
      return geo_service.find_service_providers_within_radius(radius_km)
    end
    
    # Fallback to text-based location search
    query = query.strip.downcase
    
    ServiceProvider.active.where(
      "LOWER(city) LIKE ? OR LOWER(state) LIKE ? OR LOWER(address) LIKE ? OR LOWER(country) LIKE ?",
      "%#{query}%", "%#{query}%", "%#{query}%", "%#{query}%"
    )
  end
  
  # Get coordinates for an address using a simple geocoding approximation
  # In production, you'd use a real geocoding service like Google Maps or Mapbox
  def self.geocode_address(address)
    return nil if address.blank?
    
    # This is a simplified version - in production use a real geocoding service
    case address.downcase
    when /new york|nyc|manhattan/
      { latitude: 40.7128, longitude: -74.0060, city: 'New York', state: 'NY' }
    when /los angeles|la/
      { latitude: 34.0522, longitude: -118.2437, city: 'Los Angeles', state: 'CA' }
    when /chicago/
      { latitude: 41.8781, longitude: -87.6298, city: 'Chicago', state: 'IL' }
    when /houston/
      { latitude: 29.7604, longitude: -95.3698, city: 'Houston', state: 'TX' }
    when /phoenix/
      { latitude: 33.4484, longitude: -112.0740, city: 'Phoenix', state: 'AZ' }
    when /philadelphia/
      { latitude: 39.9526, longitude: -75.1652, city: 'Philadelphia', state: 'PA' }
    when /san antonio/
      { latitude: 29.4241, longitude: -98.4936, city: 'San Antonio', state: 'TX' }
    when /san diego/
      { latitude: 32.7157, longitude: -117.1611, city: 'San Diego', state: 'CA' }
    when /dallas/
      { latitude: 32.7767, longitude: -96.7970, city: 'Dallas', state: 'TX' }
    when /san jose/
      { latitude: 37.3382, longitude: -121.8863, city: 'San Jose', state: 'CA' }
    when /austin/
      { latitude: 30.2672, longitude: -97.7431, city: 'Austin', state: 'TX' }
    when /miami/
      { latitude: 25.7617, longitude: -80.1918, city: 'Miami', state: 'FL' }
    else
      # Return approximate coordinates for testing
      { latitude: 40.7128, longitude: -74.0060, city: address, state: 'Unknown' }
    end
  end
  
  # Calculate estimated travel time (very basic estimation)
  def estimate_travel_time(distance_km)
    # Assume average city driving speed of 30 km/h
    travel_minutes = (distance_km / 30.0 * 60).round
    
    if travel_minutes < 60
      "#{travel_minutes} min"
    else
      hours = travel_minutes / 60
      minutes = travel_minutes % 60
      "#{hours}h #{minutes}m"
    end
  end
  
  # Format distance for display
  def format_distance(distance_km)
    if unit == :miles
      distance_miles = km_to_miles(distance_km)
      "#{distance_miles} mi"
    else
      "#{distance_km} km"
    end
  end
  
  # Get user's location from IP (simplified version)
  def self.get_location_from_ip(ip_address)
    # In production, use a service like IPinfo, MaxMind, or similar
    # This is a placeholder implementation
    {
      latitude: 40.7128,
      longitude: -74.0060,
      city: 'New York',
      state: 'NY',
      country: 'US'
    }
  end
  
  # Generate map URL for directions
  def generate_directions_url(destination_lat, destination_lng, provider_name: nil)
    # Google Maps directions URL
    origin = "#{latitude},#{longitude}"
    destination = "#{destination_lat},#{destination_lng}"
    
    base_url = "https://www.google.com/maps/dir/"
    "#{base_url}#{origin}/#{destination}"
  end
  
  # Check if coordinates are valid
  def valid_coordinates?
    latitude.between?(-90, 90) && longitude.between?(-180, 180)
  end
  
  private
  
  def to_radians(degrees)
    degrees * Math::PI / 180
  end
  
  def km_to_miles(km)
    (km * 0.621371).round(2)
  end
  
  def miles_to_km(miles)
    (miles * 1.609344).round(2)
  end
  
  # Calculate bounding box for initial filtering (performance optimization)
  def calculate_bounding_box(radius_km)
    # Approximate degrees per km (varies by latitude, this is a simplification)
    lat_degree_km = 111.32 # km per degree of latitude
    lng_degree_km = 111.32 * Math.cos(to_radians(latitude)) # km per degree of longitude
    
    lat_delta = radius_km / lat_degree_km
    lng_delta = radius_km / lng_degree_km
    
    {
      min_lat: latitude - lat_delta,
      max_lat: latitude + lat_delta,
      min_lng: longitude - lng_delta,
      max_lng: longitude + lng_delta
    }
  end
end