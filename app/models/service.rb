class Service < ApplicationRecord
  belongs_to :service_provider
  has_many :bookings, dependent: :destroy
  
  # Service categories
  CATEGORIES = %w[
    hair_cut
    hair_color
    hair_styling
    hair_treatment
    manicure
    pedicure
    facial
    makeup
    eyebrow
    eyelashes
    massage
    other
  ].freeze
  
  validates :name, presence: true, length: { minimum: 2, maximum: 100 }
  validates :description, presence: true, length: { minimum: 10, maximum: 500 }
  validates :category, presence: true, inclusion: { in: CATEGORIES }
  validates :duration, presence: true, numericality: { greater_than: 0, less_than_or_equal_to: 480 } # max 8 hours
  validates :price, presence: true, numericality: { greater_than: 0 }
  
  scope :active, -> { where(active: true) }
  scope :by_category, ->(category) { where(category: category) if category.present? }
  scope :by_price_range, ->(min_price, max_price) do
    scope = all
    scope = scope.where('price >= ?', min_price) if min_price.present?
    scope = scope.where('price <= ?', max_price) if max_price.present?
    scope
  end
  
  def formatted_duration
    hours = duration / 60
    minutes = duration % 60
    
    parts = []
    parts << "#{hours}h" if hours > 0
    parts << "#{minutes}m" if minutes > 0
    
    parts.join(' ')
  end
  
  def category_display_name
    category.humanize
  end
end
