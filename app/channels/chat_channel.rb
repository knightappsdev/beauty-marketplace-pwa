class ChatChannel < ApplicationCable::Channel
  def subscribed
    # Subscribe to booking-specific chat room
    booking = find_booking
    return reject unless booking && can_access_booking?(booking)
    
    stream_from "chat_#{booking.id}"
    
    # Also subscribe to admin monitoring if user is admin
    if current_user.is_a?(Administrator)
      stream_from "admin_monitoring"
    end
    
    # Broadcast user online status
    broadcast_user_status('online')
  end

  def unsubscribed
    # Broadcast user offline status
    broadcast_user_status('offline')
  end

  def speak(data)
    booking = find_booking
    return unless booking && can_access_booking?(booking)

    # Create the chat message
    chat_message = booking.chat_messages.build(
      user: data['user_id'] ? User.find(data['user_id']) : nil,
      service_provider: data['service_provider_id'] ? ServiceProvider.find(data['service_provider_id']) : nil,
      message: data['message'],
      sender_type: determine_sender_type
    )

    if chat_message.save
      # Broadcast to booking chat room
      ActionCable.server.broadcast("chat_#{booking.id}", {
        id: chat_message.id,
        message: chat_message.message,
        sender_type: chat_message.sender_type,
        sender_name: chat_message.sender_name,
        created_at: chat_message.created_at.strftime('%H:%M'),
        user_id: chat_message.user_id,
        service_provider_id: chat_message.service_provider_id,
        admin_flagged: chat_message.admin_flagged?
      })

      # Broadcast to admin monitoring
      ActionCable.server.broadcast("admin_monitoring", {
        type: 'new_message',
        booking_id: booking.id,
        booking_reference: booking.booking_reference,
        message: chat_message.message,
        sender_type: chat_message.sender_type,
        sender_name: chat_message.sender_name,
        created_at: chat_message.created_at,
        requires_attention: should_flag_message?(chat_message)
      })

      # Auto-flag potentially problematic messages
      if should_flag_message?(chat_message)
        chat_message.flag_for_admin!("Auto-flagged by system")
        
        ActionCable.server.broadcast("admin_alerts", {
          type: 'flagged_message',
          booking_id: booking.id,
          message_id: chat_message.id,
          reason: 'Auto-flagged by content filter'
        })
      end
    end
  end

  def typing(data)
    booking = find_booking
    return unless booking && can_access_booking?(booking)

    ActionCable.server.broadcast("chat_#{booking.id}", {
      type: 'typing',
      sender_type: determine_sender_type,
      sender_name: current_user_name,
      is_typing: data['typing']
    })
  end

  def mark_as_read(data)
    booking = find_booking
    return unless booking && can_access_booking?(booking)

    message_ids = data['message_ids']
    booking.chat_messages.where(id: message_ids).update_all(read_at: Time.current)

    ActionCable.server.broadcast("chat_#{booking.id}", {
      type: 'messages_read',
      message_ids: message_ids,
      reader_type: determine_sender_type
    })
  end

  private

  def find_booking
    @booking ||= Booking.find_by(id: params[:booking_id])
  end

  def can_access_booking?(booking)
    case current_user
    when Administrator
      true # Admins can access all chats
    when User
      booking.user == current_user
    when ServiceProvider
      booking.service_provider == current_user
    else
      false
    end
  end

  def determine_sender_type
    case current_user
    when Administrator
      'admin'
    when User
      'customer'
    when ServiceProvider
      'hairstylist'
    end
  end

  def current_user_name
    case current_user
    when Administrator
      'Admin'
    when User
      current_user.name
    when ServiceProvider
      current_user.business_name
    end
  end

  def broadcast_user_status(status)
    return unless find_booking

    ActionCable.server.broadcast("chat_#{find_booking.id}", {
      type: 'user_status',
      sender_type: determine_sender_type,
      sender_name: current_user_name,
      status: status
    })
  end

  def should_flag_message?(message)
    # Simple content filtering - can be enhanced with AI/ML
    flagged_words = ['urgent', 'emergency', 'problem', 'complaint', 'refund', 'cancel']
    
    message.message.downcase.split.any? { |word| flagged_words.include?(word) }
  end
end