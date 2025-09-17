class WhatsappConversation < ApplicationRecord
  belongs_to :booking
  belongs_to :user
  belongs_to :service_provider
  
  # Conversation statuses
  STATUSES = %w[active paused closed].freeze
  
  validates :whatsapp_phone, presence: true, format: { with: /\A[+]?[0-9\s\-()]+\z/ }
  validates :conversation_id, presence: true, uniqueness: true
  validates :status, inclusion: { in: STATUSES }
  
  scope :active, -> { where(status: 'active') }
  scope :recent, -> { order(last_message_at: :desc) }
  
  def update_last_message_timestamp!
    update!(last_message_at: Time.current)
  end
  
  def formatted_phone
    whatsapp_phone.gsub(/\A\+/, '')
  end
  
  def webhook_payload
    return {} if webhook_data.blank?
    
    begin
      JSON.parse(webhook_data)
    rescue JSON::ParserError
      {}
    end
  end
  
  def store_webhook_data(data)
    update!(webhook_data: data.to_json)
  end
  
  # WhatsApp integration methods
  def customer_name
    user&.name || booking&.user&.name || "Customer #{whatsapp_phone.last(4)}"
  end
  
  def customer_phone
    whatsapp_phone
  end
  
  def unread_messages_count
    # This would be implemented with proper message tracking
    0 # Placeholder for now
  end
  
  def last_message_preview
    "WhatsApp conversation with #{customer_name}"
  end
  
  def mark_as_read!
    # Mark conversation as read by admin
    update!(status: 'active') if status == 'paused'
  end
  
  def close_conversation!
    update!(status: 'closed', closed_at: Time.current)
  end
end
