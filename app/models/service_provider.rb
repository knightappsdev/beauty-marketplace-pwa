class ServiceProvider < ApplicationRecord
  belongs_to :user
  has_many :services, dependent: :destroy
  has_many :bookings, dependent: :destroy
  has_many :reviews, dependent: :destroy
  has_many :subscriptions, dependent: :destroy
  has_many :chat_messages, dependent: :destroy
  has_many :whatsapp_conversations, dependent: :destroy
  
  # Subscription types
  SUBSCRIPTION_TYPES = %w[basic premium enterprise].freeze
  
  validates :business_name, presence: true, length: { minimum: 2, maximum: 100 }
  validates :description, presence: true, length: { minimum: 10, maximum: 500 }
  validates :phone, presence: true, format: { with: /\A[+]?[0-9\s\-()]+\z/ }
  validates :address, presence: true
  validates :city, presence: true
  validates :state, presence: true
  validates :postal_code, presence: true
  validates :country, presence: true
  validates :minimum_charge, presence: true, numericality: { greater_than: 0 }
  validates :subscription_type, inclusion: { in: SUBSCRIPTION_TYPES }
  validates :latitude, :longitude, presence: true, numericality: true
  validates :rating, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 5 }, allow_nil: true
  validates :total_reviews, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  
  scope :active, -> { where(active: true) }
  scope :with_active_subscription, -> { where('subscription_expires_at > ?', Time.current) }
  scope :by_city, ->(city) { where('LOWER(city) = ?', city.downcase) if city.present? }
  scope :by_rating, ->(min_rating) { where('rating >= ?', min_rating) if min_rating.present? }
  
  def active_subscription?
    subscription_expires_at.present? && subscription_expires_at > Time.current
  end
  
  def subscription_status
    return 'inactive' unless subscription_expires_at
    subscription_expires_at > Time.current ? 'active' : 'expired'
  end
  
  def average_rating
    return 0 if total_reviews.nil? || total_reviews.zero?
    rating || 0
  end
  
  def update_rating!
    approved_reviews = reviews.where(approved: true)
    self.total_reviews = approved_reviews.count
    self.rating = approved_reviews.average(:rating)&.round(2) || 0
    save!
  end
  
  # New subscription management methods
  def current_subscription
    subscriptions.where(status: 'active').order(created_at: :desc).first
  end
  
  def has_active_subscription?
    current_subscription&.active? || false
  end
  
  def subscription_plan
    current_subscription&.plan_name || 'none'
  end
  
  def can_add_service?
    subscription = current_subscription
    return false unless subscription&.active?
    subscription.can_add_service?
  end
  
  def service_limit
    subscription = current_subscription
    return 0 unless subscription&.active?
    subscription.service_limit
  end
  
  def has_subscription_feature?(feature_name)
    subscription = current_subscription
    return false unless subscription&.active?
    subscription.has_feature?(feature_name)
  end
  
  def subscription_expires_at_new
    current_subscription&.expires_at
  end
  
  def days_until_subscription_renewal
    current_subscription&.days_until_expiry || 0
  end
  
  # Geolocation methods
  def distance_to(lat, lng)
    return nil unless coordinates_present?
    GeolocationService.new(latitude, longitude).distance_to(lat, lng)
  end
  
  def coordinates_present?
    latitude.present? && longitude.present?
  end
  
  def full_address
    [address, city, state, postal_code, country].compact.join(', ')
  end
  
  def display_location
    [city, state].compact.join(', ')
  end
  
  def geocode_and_update_coordinates!
    return false if address.blank?
    
    geocoded = GeolocationService.geocode_address(full_address)
    return false unless geocoded
    
    update!(
      latitude: geocoded[:latitude],
      longitude: geocoded[:longitude]
    )
    true
  end
  
  # Scope for location-based searches
  scope :near_location, ->(lat, lng, radius_km = 50) {
    return none unless lat.present? && lng.present?
    
    geo_service = GeolocationService.new(lat, lng)
    where(id: geo_service.find_service_providers_within_radius(radius_km).pluck(:id))
  }
  
  scope :in_city, ->(city_name) {
    where('LOWER(city) = ?', city_name.downcase) if city_name.present?
  }
  
  scope :in_state, ->(state_name) {
    where('LOWER(state) = ?', state_name.downcase) if state_name.present?
  }
  
  scope :by_location_query, ->(query) {
    return none if query.blank?
    
    query = query.strip.downcase
    where(
      "LOWER(city) LIKE ? OR LOWER(state) LIKE ? OR LOWER(address) LIKE ?",
      "%#{query}%", "%#{query}%", "%#{query}%"
    )
  }
end
