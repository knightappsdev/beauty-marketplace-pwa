class WhatsappService
  include HTTParty
  base_uri 'https://graph.facebook.com/v18.0'

  def initialize
    @phone_number_id = Rails.application.credentials.whatsapp[:phone_number_id] || ENV['WHATSAPP_PHONE_NUMBER_ID']
    @access_token = Rails.application.credentials.whatsapp[:access_token] || ENV['WHATSAPP_ACCESS_TOKEN']
    @webhook_verify_token = Rails.application.credentials.whatsapp[:webhook_verify_token] || ENV['WHATSAPP_WEBHOOK_VERIFY_TOKEN']
    @business_phone = '+447756183484'
  end

  # Send a text message
  def send_message(to_number, message, message_type: 'text')
    payload = {
      messaging_product: 'whatsapp',
      to: format_phone_number(to_number),
      type: 'text',
      text: { body: message }
    }

    response = self.class.post(
      "/#{@phone_number_id}/messages",
      headers: headers,
      body: payload.to_json
    )

    log_message_sent(to_number, message, response, message_type)
    response
  end

  # Send a template message (for booking confirmations, etc.)
  def send_template_message(to_number, template_name, language_code = 'en', parameters = [])
    payload = {
      messaging_product: 'whatsapp',
      to: format_phone_number(to_number),
      type: 'template',
      template: {
        name: template_name,
        language: { code: language_code },
        components: build_template_components(parameters)
      }
    }

    response = self.class.post(
      "/#{@phone_number_id}/messages",
      headers: headers,
      body: payload.to_json
    )

    log_message_sent(to_number, "Template: #{template_name}", response, 'template')
    response
  end

  # Send booking confirmation
  def send_booking_confirmation(booking)
    message = build_booking_confirmation_message(booking)
    send_message(booking.customer_phone, message, message_type: 'booking_confirmation')
  end

  # Send booking allocated notification
  def send_booking_allocated_notification(booking)
    message = build_booking_allocated_message(booking)
    send_message(booking.customer_phone, message, message_type: 'booking_allocated')
    
    # Also notify the service provider
    if booking.service_provider.phone.present?
      provider_message = build_provider_notification_message(booking)
      send_message(booking.service_provider.phone, provider_message, message_type: 'provider_notification')
    end
  end

  # Send booking status update
  def send_booking_status_update(booking, previous_status)
    message = build_status_update_message(booking, previous_status)
    send_message(booking.customer_phone, message, message_type: 'status_update')
  end

  # Send reminder message
  def send_booking_reminder(booking)
    message = build_reminder_message(booking)
    send_message(booking.customer_phone, message, message_type: 'reminder')
  end

  # Send welcome message for new customers
  def send_welcome_message(phone_number, name)
    message = build_welcome_message(name)
    send_message(phone_number, message, message_type: 'welcome')
  end

  # Process incoming webhook
  def process_webhook(webhook_data)
    webhook_data.dig('entry')&.each do |entry|
      entry.dig('changes')&.each do |change|
        if change.dig('value', 'messages')
          process_incoming_messages(change['value'])
        elsif change.dig('value', 'statuses')
          process_message_statuses(change['value'])
        end
      end
    end
  end

  # Verify webhook
  def verify_webhook(mode, token, challenge)
    if mode == 'subscribe' && token == @webhook_verify_token
      Rails.logger.info "WhatsApp webhook verified successfully"
      challenge
    else
      Rails.logger.error "WhatsApp webhook verification failed"
      nil
    end
  end

  # Get media URL
  def get_media_url(media_id)
    response = self.class.get(
      "/#{media_id}",
      headers: headers
    )
    
    if response.success?
      response.dig('url')
    else
      Rails.logger.error "Failed to get media URL for #{media_id}: #{response.body}"
      nil
    end
  end

  private

  def headers
    {
      'Authorization' => "Bearer #{@access_token}",
      'Content-Type' => 'application/json'
    }
  end

  def format_phone_number(number)
    # Remove all non-numeric characters
    cleaned = number.gsub(/\D/, '')
    
    # Add country code if not present
    unless cleaned.start_with?('1', '44', '91') # Add more country codes as needed
      cleaned = "1#{cleaned}" if cleaned.length == 10 # US number
    end
    
    cleaned
  end

  def build_template_components(parameters)
    return [] if parameters.empty?

    [{
      type: 'body',
      parameters: parameters.map { |param| { type: 'text', text: param.to_s } }
    }]
  end

  def build_booking_confirmation_message(booking)
    <<~MESSAGE
      🎉 *Booking Confirmed!*
      
      Hi #{booking.customer_name}! Your beauty service booking has been submitted successfully.
      
      📅 *Service:* #{booking.service.name}
      💰 *Price:* $#{booking.service.price}
      📆 *Preferred Date:* #{booking.preferred_date.strftime('%B %d, %Y')}
      ⏰ *Preferred Time:* #{booking.preferred_time}
      
      📍 *Provider:* #{booking.service_provider.business_name}
      📞 *Contact:* #{booking.service_provider.phone}
      
      We'll match you with a verified beauty professional and notify you once your booking is confirmed!
      
      *Booking Reference:* #BM#{booking.id}
      
      Questions? Reply to this message or call us at #{@business_phone}
      
      Thank you for choosing Beauty Marketplace! 💄✨
    MESSAGE
  end

  def build_booking_allocated_message(booking)
    <<~MESSAGE
      ✅ *Great News! Your Booking is Confirmed*
      
      Hi #{booking.customer_name}! We've found the perfect beauty professional for you.
      
      👩‍💼 *Your Stylist:* #{booking.service_provider.business_name}
      ⭐ *Rating:* #{booking.service_provider.average_rating}/5.0 (#{booking.service_provider.total_reviews} reviews)
      
      📅 *Service:* #{booking.service.name}
      💰 *Price:* $#{booking.service.price}
      📆 *Date:* #{booking.preferred_date.strftime('%B %d, %Y')}
      ⏰ *Time:* #{booking.preferred_time}
      
      📍 *Location:* #{booking.service_provider.address}, #{booking.service_provider.city}
      📞 *Stylist Contact:* #{booking.service_provider.phone}
      
      Your stylist will contact you soon to finalize the appointment details!
      
      *Booking Reference:* #BM#{booking.id}
      
      Need to make changes? Reply to this message or contact us at #{@business_phone}
    MESSAGE
  end

  def build_provider_notification_message(booking)
    <<~MESSAGE
      🎯 *New Booking Alert!*
      
      Hello #{booking.service_provider.business_name}! You have a new booking to review.
      
      👤 *Customer:* #{booking.customer_name}
      📞 *Phone:* #{booking.customer_phone}
      
      📅 *Service:* #{booking.service.name}
      💰 *Earning:* $#{booking.service.price}
      📆 *Requested Date:* #{booking.preferred_date.strftime('%B %d, %Y')}
      ⏰ *Requested Time:* #{booking.preferred_time}
      
      #{booking.special_requests.present? ? "💬 *Special Requests:* #{booking.special_requests}" : ""}
      
      Please log into your dashboard to accept or manage this booking:
      #{Rails.application.routes.url_helpers.hairstylist_bookings_url(host: 'beautymarketplace.com')}
      
      *Booking Reference:* #BM#{booking.id}
      
      Questions? Contact support at #{@business_phone}
    MESSAGE
  end

  def build_status_update_message(booking, previous_status)
    status_messages = {
      'confirmed' => "✅ Your booking has been accepted by #{booking.service_provider.business_name}! They'll contact you soon to finalize details.",
      'completed' => "🎉 Your beauty service is complete! We hope you love your new look. Don't forget to leave a review!",
      'cancelled' => "❌ Unfortunately, your booking has been cancelled. #{booking.cancellation_reason if booking.cancellation_reason.present?} Please book again or contact us for assistance."
    }

    message = status_messages[booking.status] || "📋 Your booking status has been updated to: #{booking.status.humanize}"

    <<~MESSAGE
      *Booking Update - #BM#{booking.id}*
      
      Hi #{booking.customer_name}!
      
      #{message}
      
      📅 *Service:* #{booking.service.name}
      📆 *Date:* #{booking.preferred_date.strftime('%B %d, %Y')}
      ⏰ *Time:* #{booking.preferred_time}
      
      Need help? Contact us at #{@business_phone}
    MESSAGE
  end

  def build_reminder_message(booking)
    hours_until = ((booking.preferred_date.to_time + booking.preferred_time_as_time - Time.current) / 1.hour).round
    
    <<~MESSAGE
      ⏰ *Appointment Reminder*
      
      Hi #{booking.customer_name}! This is a friendly reminder about your upcoming beauty appointment.
      
      📅 *Service:* #{booking.service.name}
      👩‍💼 *Stylist:* #{booking.service_provider.business_name}
      📆 *Date:* #{booking.preferred_date.strftime('%B %d, %Y')}
      ⏰ *Time:* #{booking.preferred_time}
      📍 *Location:* #{booking.service_provider.city}
      
      #{booking.service.preparation_notes.present? ? "📝 *Preparation:* #{booking.service.preparation_notes}" : ""}
      
      *Stylist Contact:* #{booking.service_provider.phone}
      
      Looking forward to seeing you! If you need to make any changes, please contact your stylist or us at #{@business_phone}
      
      *Booking Reference:* #BM#{booking.id}
    MESSAGE
  end

  def build_welcome_message(name)
    <<~MESSAGE
      🌟 *Welcome to Beauty Marketplace!*
      
      Hi #{name}! Welcome to the easiest way to book beauty services.
      
      ✨ Browse verified professionals
      📅 Book instantly via WhatsApp
      💄 Enjoy amazing beauty services
      
      Start browsing: #{Rails.application.routes.url_helpers.service_providers_url(host: 'beautymarketplace.com')}
      
      Questions? Just reply to this message or call #{@business_phone}
      
      Let's make you look and feel amazing! 💫
    MESSAGE
  end

  def process_incoming_messages(value)
    messages = value.dig('messages') || []
    
    messages.each do |message|
      from_number = message.dig('from')
      message_text = message.dig('text', 'body')
      message_type = message.dig('type')
      timestamp = Time.at(message.dig('timestamp').to_i)

      # Create WhatsApp conversation record
      conversation = create_or_update_conversation(from_number, message, timestamp)
      
      # Process different message types
      case message_type
      when 'text'
        process_text_message(conversation, message_text, timestamp)
      when 'image', 'document', 'audio', 'video'
        process_media_message(conversation, message, timestamp)
      when 'button', 'interactive'
        process_interactive_message(conversation, message, timestamp)
      end
    end
  end

  def process_message_statuses(value)
    statuses = value.dig('statuses') || []
    
    statuses.each do |status|
      message_id = status.dig('id')
      status_type = status.dig('status')
      timestamp = Time.at(status.dig('timestamp').to_i)
      
      # Update message delivery status in database
      update_message_status(message_id, status_type, timestamp)
    end
  end

  def create_or_update_conversation(phone_number, message, timestamp)
    # Find existing conversation or create new one
    conversation = WhatsappConversation.find_or_create_by(
      customer_phone: format_phone_number(phone_number)
    ) do |conv|
      conv.status = 'active'
      conv.last_message_at = timestamp
    end

    # Update last message timestamp
    conversation.update(last_message_at: timestamp) if timestamp > conversation.last_message_at

    conversation
  end

  def process_text_message(conversation, text, timestamp)
    # Create chat message record
    ChatMessage.create!(
      whatsapp_conversation: conversation,
      message: text,
      sender_type: 'customer',
      message_type: 'text',
      sent_at: timestamp,
      whatsapp_message_id: SecureRandom.uuid
    )

    # Auto-respond to common queries
    auto_respond_to_message(conversation, text.downcase)
  end

  def process_media_message(conversation, message, timestamp)
    media_id = message.dig(message['type'], 'id')
    caption = message.dig(message['type'], 'caption')
    
    ChatMessage.create!(
      whatsapp_conversation: conversation,
      message: caption || "Media message received",
      sender_type: 'customer',
      message_type: message['type'],
      sent_at: timestamp,
      whatsapp_message_id: message.dig('id'),
      media_url: get_media_url(media_id)
    )
  end

  def process_interactive_message(conversation, message, timestamp)
    # Handle button responses and interactive messages
    interactive_data = message.dig('interactive') || message.dig('button')
    
    ChatMessage.create!(
      whatsapp_conversation: conversation,
      message: interactive_data.to_s,
      sender_type: 'customer',
      message_type: 'interactive',
      sent_at: timestamp,
      whatsapp_message_id: message.dig('id')
    )
  end

  def auto_respond_to_message(conversation, text)
    responses = {
      'hi' => 'Hello! How can I help you with your beauty booking today?',
      'hello' => 'Hi there! Welcome to Beauty Marketplace. How can I assist you?',
      'help' => 'I can help you with bookings, finding stylists, or answering questions. What do you need help with?',
      'booking' => 'To make a booking, please visit our website or tell me what service you\'re looking for!',
      'cancel' => 'To cancel a booking, please provide your booking reference number (e.g., #BM123)',
      'price' => 'Prices vary by service and provider. You can browse our services and prices on our website.',
      'location' => 'We serve multiple locations. What area are you looking for services in?'
    }

    # Simple keyword matching
    response = responses.find { |keyword, _| text.include?(keyword) }&.last
    
    if response
      # Send auto-response after a short delay
      send_message(conversation.customer_phone, response, message_type: 'auto_response')
    end
  end

  def update_message_status(message_id, status, timestamp)
    # Update message delivery status if we track WhatsApp message IDs
    ChatMessage.where(whatsapp_message_id: message_id).update_all(
      delivery_status: status,
      delivered_at: timestamp
    )
  end

  def log_message_sent(phone_number, message, response, message_type)
    if response.success?
      Rails.logger.info "WhatsApp message sent successfully to #{phone_number}: #{message_type}"
    else
      Rails.logger.error "Failed to send WhatsApp message to #{phone_number}: #{response.body}"
    end
  end
end