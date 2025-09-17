class Booking < ApplicationRecord
  belongs_to :user
  belongs_to :service_provider
  belongs_to :service
  has_many :chat_messages, dependent: :destroy
  has_many :reviews, dependent: :destroy
  has_one :whatsapp_conversation, dependent: :destroy
  
  # Booking statuses
  STATUSES = %w[pending_allocation allocated confirmed in_progress completed cancelled].freeze
  CREATED_VIA = %w[whatsapp website admin_panel].freeze
  
  validates :status, inclusion: { in: STATUSES }
  validates :scheduled_at, presence: true
  validates :whatsapp_phone, presence: true, format: { with: /\A[+]?[0-9\s\-()]+\z/ }
  validates :total_amount, presence: true, numericality: { greater_than: 0 }
  validates :created_via, inclusion: { in: CREATED_VIA }
  validates :booking_reference, presence: true, uniqueness: true
  
  scope :pending_allocation, -> { where(status: 'pending_allocation') }
  scope :allocated, -> { where(status: 'allocated') }
  scope :confirmed, -> { where(status: 'confirmed') }
  scope :completed, -> { where(status: 'completed') }
  scope :cancelled, -> { where(status: 'cancelled') }
  scope :for_super_admin, -> { where(allocated_by_admin: true) }
  scope :recent, -> { order(created_at: :desc) }
  scope :upcoming, -> { where('scheduled_at > ?', Time.current) }
  
  before_validation :generate_booking_reference, on: :create
  before_validation :set_default_status, on: :create
  before_validation :calculate_total_amount, on: :create
  
  # WhatsApp integration callbacks
  after_create :send_booking_confirmation_whatsapp
  after_update :send_status_update_whatsapp, if: :saved_change_to_status?
  after_update :send_allocation_notification_whatsapp, if: :booking_allocated?
  
  def can_be_reviewed?
    status == 'completed' && reviews.where(user: user).empty?
  end
  
  def allocation_pending?
    status == 'pending_allocation'
  end
  
  def allocated_to_provider?
    status.in?(['allocated', 'confirmed', 'in_progress', 'completed'])
  end
  
  private
  
  def generate_booking_reference
    self.booking_reference ||= "BK#{Time.current.strftime('%Y%m%d')}#{SecureRandom.hex(4).upcase}"
  end
  
  def set_default_status
    self.status ||= 'pending_allocation'
  end
  
  def calculate_total_amount
    self.total_amount ||= service&.price || 0
  end
  
  # WhatsApp integration methods
  def send_booking_confirmation_whatsapp
    return unless whatsapp_phone.present? && created_via == 'whatsapp'
    
    WhatsappNotificationJob.perform_later(id, 'booking_confirmation')
  rescue => e
    Rails.logger.error "Failed to queue WhatsApp booking confirmation for booking #{id}: #{e.message}"
  end
  
  def send_status_update_whatsapp
    return unless whatsapp_phone.present?
    
    WhatsappNotificationJob.perform_later(id, 'status_update', status_before_last_save)
  rescue => e
    Rails.logger.error "Failed to queue WhatsApp status update for booking #{id}: #{e.message}"
  end
  
  def send_allocation_notification_whatsapp
    return unless whatsapp_phone.present?
    
    WhatsappNotificationJob.perform_later(id, 'booking_allocated')
  rescue => e
    Rails.logger.error "Failed to queue WhatsApp allocation notification for booking #{id}: #{e.message}"
  end
  
  def booking_allocated?
    saved_change_to_status? && status == 'allocated' && status_before_last_save == 'pending_allocation'
  end
  
  def customer_name
    user&.name || "Customer"
  end
  
  def customer_phone
    whatsapp_phone
  end
  
  def preferred_date
    scheduled_at&.to_date
  end
  
  def preferred_time
    scheduled_at&.strftime('%I:%M %p')
  end
  
  def preferred_time_as_time
    Time.parse(preferred_time) if preferred_time
  rescue
    nil
  end
end
