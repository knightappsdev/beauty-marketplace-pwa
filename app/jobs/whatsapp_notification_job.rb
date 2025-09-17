class WhatsappNotificationJob < ApplicationJob
  queue_as :default
  
  retry_on StandardError, wait: :exponentially_longer, attempts: 3

  def perform(booking_id, notification_type, *args)
    booking = Booking.find(booking_id)
    whatsapp_service = WhatsappService.new
    
    case notification_type
    when 'booking_confirmation'
      whatsapp_service.send_booking_confirmation(booking)
    when 'booking_allocated'
      whatsapp_service.send_booking_allocated_notification(booking)
    when 'status_update'
      previous_status = args.first
      whatsapp_service.send_booking_status_update(booking, previous_status)
    when 'booking_reminder'
      whatsapp_service.send_booking_reminder(booking)
    when 'welcome_message'
      phone_number, name = args
      whatsapp_service.send_welcome_message(phone_number, name)
    else
      Rails.logger.error "Unknown WhatsApp notification type: #{notification_type}"
    end
    
  rescue ActiveRecord::RecordNotFound
    Rails.logger.error "Booking #{booking_id} not found for WhatsApp notification"
  rescue => e
    Rails.logger.error "WhatsApp notification error for booking #{booking_id}: #{e.message}"
    raise e # Re-raise for retry mechanism
  end
end