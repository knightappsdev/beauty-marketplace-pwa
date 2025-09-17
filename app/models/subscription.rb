class Subscription < ApplicationRecord
  belongs_to :service_provider
  
  # Subscription plans with comprehensive features
  PLANS = {
    'basic' => {
      name: 'Basic Plan',
      price: 29.99,
      features: [
        'Up to 5 services',
        'Basic customer management',
        'Standard booking system',
        'Email support'
      ],
      service_limit: 5
    },
    'premium' => {
      name: 'Premium Plan',
      price: 79.99,
      features: [
        'Unlimited services',
        'Advanced analytics',
        'Priority listing',
        'WhatsApp notifications',
        'Chat support',
        'Custom scheduling'
      ],
      service_limit: Float::INFINITY
    },
    'enterprise' => {
      name: 'Enterprise Plan',
      price: 199.99,
      features: [
        'All Premium features',
        'Custom branding',
        'API access',
        'Dedicated support',
        'Multi-location management',
        'Advanced reporting'
      ],
      service_limit: Float::INFINITY
    }
  }.freeze
  
  BILLING_CYCLES = %w[monthly yearly].freeze
  STATUSES = %w[pending active inactive cancelled past_due].freeze
  
  validates :plan_name, inclusion: { in: PLANS.keys }
  validates :price, presence: true, numericality: { greater_than: 0 }
  validates :billing_cycle, inclusion: { in: BILLING_CYCLES }
  validates :status, inclusion: { in: STATUSES }
  validates :starts_at, presence: true
  validates :stripe_subscription_id, uniqueness: { allow_blank: true }
  
  scope :active, -> { where(status: 'active') }
  scope :expired, -> { where('expires_at < ?', Time.current) }
  scope :expiring_soon, -> { where('expires_at BETWEEN ? AND ?', Time.current, 7.days.from_now) }
  scope :by_plan, ->(plan) { where(plan_name: plan) }
  scope :by_status, ->(status) { where(status: status) }
  
  before_validation :set_price_from_plan, on: :create
  before_validation :set_expiration_date, on: :create
  
  def active?
    status == 'active' && (expires_at.nil? || expires_at > Time.current)
  end
  
  def expired?
    expires_at && expires_at <= Time.current
  end
  
  def days_until_expiry
    return 0 if expired? || expires_at.nil?
    (expires_at.to_date - Date.current).to_i
  end
  
  def plan_features
    PLANS[plan_name]&.dig(:features) || []
  end
  
  def plan_display_name
    PLANS[plan_name]&.dig(:name) || plan_name.titleize
  end
  
  def service_limit
    PLANS[plan_name]&.dig(:service_limit) || 0
  end
  
  def can_add_service?
    return true if service_limit == Float::INFINITY
    service_provider.services.count < service_limit
  end
  
  def has_feature?(feature_name)
    case feature_name
    when 'unlimited_services'
      plan_name.in?(['premium', 'enterprise'])
    when 'analytics'
      plan_name.in?(['premium', 'enterprise'])
    when 'priority_listing'
      plan_name.in?(['premium', 'enterprise'])
    when 'custom_branding'
      plan_name == 'enterprise'
    when 'whatsapp_notifications'
      plan_name.in?(['premium', 'enterprise'])
    when 'api_access'
      plan_name == 'enterprise'
    when 'chat_support'
      plan_name.in?(['premium', 'enterprise'])
    when 'custom_scheduling'
      plan_name.in?(['premium', 'enterprise'])
    else
      false
    end
  end
  
  def monthly_price
    billing_cycle == 'yearly' ? (price / 12).round(2) : price
  end
  
  def yearly_price
    billing_cycle == 'monthly' ? (price * 10) : price # 2 months free
  end
  
  def next_billing_date
    return nil unless active? && expires_at
    expires_at
  end
  
  def cancel_at_period_end?
    !auto_renew && expires_at && expires_at > Time.current
  end
  
  def stripe_managed?
    stripe_subscription_id.present?
  end
  
  def self.available_plans
    PLANS
  end
  
  def self.plan_names
    PLANS.keys
  end
  
  # Class method to check feature access for a service provider
  def self.has_access?(service_provider, feature_name)
    subscription = service_provider.current_subscription
    return false unless subscription&.active?
    subscription.has_feature?(feature_name)
  end
  
  # Class method to get service limit for a service provider
  def self.service_limit_for(service_provider)
    subscription = service_provider.current_subscription
    return 0 unless subscription&.active?
    subscription.service_limit
  end
  
  private
  
  def set_price_from_plan
    plan_data = PLANS[plan_name]
    return unless plan_data
    
    base_price = plan_data[:price]
    self.price = billing_cycle == 'yearly' ? base_price * 10 : base_price # 2 months free for yearly
  end
  
  def set_expiration_date
    return unless starts_at
    
    self.expires_at = billing_cycle == 'yearly' ? starts_at + 1.year : starts_at + 1.month
  end
end
