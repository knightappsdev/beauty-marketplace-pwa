class AdminMonitoringChannel < ApplicationCable::Channel
  def subscribed
    # Only admins can subscribe to monitoring
    return reject unless current_user.is_a?(Administrator)
    
    # Subscribe to admin monitoring stream
    stream_from "admin_monitoring"
    stream_from "admin_alerts"
    
    # Get current active chats for dashboard
    send_initial_data
  end

  def unsubscribed
    # Clean up any admin-specific subscriptions
  end

  def join_chat(data)
    return unless current_user.is_a?(Administrator)
    
    booking_id = data['booking_id']
    booking = Booking.find_by(id: booking_id)
    
    return unless booking
    
    # Subscribe admin to specific chat
    stream_from "chat_#{booking_id}"
    
    # Notify other participants that admin has joined
    ActionCable.server.broadcast("chat_#{booking_id}", {
      type: 'admin_joined',
      message: 'An admin has joined the conversation for monitoring',
      timestamp: Time.current
    })
    
    # Mark all messages in this chat as monitored
    booking.chat_messages.update_all(admin_monitored: true)
  end

  def leave_chat(data)
    return unless current_user.is_a?(Administrator)
    
    booking_id = data['booking_id']
    
    # Notify participants that admin has left
    ActionCable.server.broadcast("chat_#{booking_id}", {
      type: 'admin_left',
      message: 'Admin monitoring has ended',
      timestamp: Time.current
    })
  end

  def flag_message(data)
    return unless current_user.is_a?(Administrator)
    
    message = ChatMessage.find_by(id: data['message_id'])
    return unless message
    
    message.flag_for_admin!(data['notes'])
    
    # Broadcast flag update
    ActionCable.server.broadcast("chat_#{message.booking_id}", {
      type: 'message_flagged',
      message_id: message.id,
      flagged_by: 'Admin',
      notes: data['notes']
    })
    
    # Update admin dashboard
    ActionCable.server.broadcast("admin_monitoring", {
      type: 'message_flagged',
      booking_id: message.booking_id,
      message_id: message.id
    })
  end

  def unflag_message(data)
    return unless current_user.is_a?(Administrator)
    
    message = ChatMessage.find_by(id: data['message_id'])
    return unless message
    
    message.update!(admin_flagged: false, admin_notes: nil)
    
    # Broadcast unflag update
    ActionCable.server.broadcast("chat_#{message.booking_id}", {
      type: 'message_unflagged',
      message_id: message.id
    })
  end

  def send_admin_message(data)
    return unless current_user.is_a?(Administrator)
    
    booking = Booking.find_by(id: data['booking_id'])
    return unless booking
    
    # Create admin message
    chat_message = booking.chat_messages.create!(
      user: booking.user, # Associate with booking user for relation
      service_provider: booking.service_provider,
      message: data['message'],
      sender_type: 'admin',
      admin_monitored: true
    )
    
    # Broadcast to chat
    ActionCable.server.broadcast("chat_#{booking.id}", {
      id: chat_message.id,
      message: chat_message.message,
      sender_type: 'admin',
      sender_name: 'Admin',
      created_at: chat_message.created_at.strftime('%H:%M'),
      admin_message: true
    })
  end

  def get_chat_history(data)
    return unless current_user.is_a?(Administrator)
    
    booking = Booking.find_by(id: data['booking_id'])
    return unless booking
    
    messages = booking.chat_messages.includes(:user, :service_provider)
                     .order(:created_at)
                     .limit(100)
    
    transmit({
      type: 'chat_history',
      booking_id: booking.id,
      messages: messages.map do |msg|
        {
          id: msg.id,
          message: msg.message,
          sender_type: msg.sender_type,
          sender_name: msg.sender_name,
          created_at: msg.created_at.strftime('%Y-%m-%d %H:%M'),
          admin_flagged: msg.admin_flagged?,
          admin_notes: msg.admin_notes,
          read_at: msg.read_at
        }
      end
    })
  end

  private

  def send_initial_data
    # Send current dashboard data to admin
    active_chats = Booking.joins(:chat_messages)
                          .where(chat_messages: { created_at: 24.hours.ago.. })
                          .distinct
                          .includes(:user, :service_provider, :chat_messages)
                          .limit(20)

    flagged_messages = ChatMessage.flagged
                                 .includes(:booking, :user, :service_provider)
                                 .recent
                                 .limit(10)

    transmit({
      type: 'initial_data',
      active_chats: active_chats.map do |booking|
        {
          id: booking.id,
          reference: booking.booking_reference,
          customer: booking.user.name,
          hairstylist: booking.service_provider.business_name,
          last_message_at: booking.chat_messages.maximum(:created_at),
          unread_count: booking.chat_messages.unread.count,
          flagged_count: booking.chat_messages.flagged.count
        }
      end,
      flagged_messages: flagged_messages.map do |msg|
        {
          id: msg.id,
          booking_id: msg.booking_id,
          booking_reference: msg.booking.booking_reference,
          message: msg.message,
          sender_name: msg.sender_name,
          created_at: msg.created_at,
          admin_notes: msg.admin_notes
        }
      end
    })
  end
end