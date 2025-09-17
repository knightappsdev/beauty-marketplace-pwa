class ChatMessage < ApplicationRecord
  belongs_to :user
  belongs_to :booking
  belongs_to :service_provider
  
  # Sender types
  SENDER_TYPES = %w[customer hairstylist admin].freeze
  
  validates :message, presence: true, length: { minimum: 1, maximum: 1000 }
  validates :sender_type, inclusion: { in: SENDER_TYPES }
  
  scope :unread, -> { where(read_at: nil) }
  scope :flagged, -> { where(admin_flagged: true) }
  scope :monitored, -> { where(admin_monitored: true) }
  scope :recent, -> { order(created_at: :desc) }
  scope :for_booking, ->(booking_id) { where(booking_id: booking_id) }
  
  def mark_as_read!
    update!(read_at: Time.current) if read_at.nil?
  end
  
  def flag_for_admin!(notes = nil)
    update!(admin_flagged: true, admin_notes: notes, admin_monitored: true)
  end
  
  def sender_name
    case sender_type
    when 'customer'
      user.name
    when 'hairstylist'
      service_provider.business_name
    when 'admin'
      'Admin'
    end
  end
end
