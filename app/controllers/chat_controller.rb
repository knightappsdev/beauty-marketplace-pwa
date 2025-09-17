class ChatController < ApplicationController
  before_action :authenticate_user!
  before_action :set_booking, except: [:index]

  def index
    @bookings = current_user_bookings
                  .includes(:user, :service_provider, :service, :chat_messages)
                  .where(chat_messages: { created_at: 7.days.ago.. })
                  .distinct
                  .order('chat_messages.created_at DESC')
    
    @active_chats = @bookings.limit(10)
  end

  def show
    return redirect_to chat_index_path unless can_access_chat?
    
    @chat_messages = @booking.chat_messages
                             .includes(:user, :service_provider)
                             .order(:created_at)
                             .limit(100)
    
    @current_user_type = determine_user_type
    @current_user_id = determine_user_id
    
    # Mark messages as read for current user
    mark_messages_as_read
  end

  def create_message
    return head :forbidden unless can_access_chat?

    @chat_message = @booking.chat_messages.build(message_params)
    @chat_message.sender_type = determine_user_type
    
    # Set the appropriate user/service_provider based on sender type
    case @chat_message.sender_type
    when 'customer'
      @chat_message.user = current_user if current_user.is_a?(User)
    when 'hairstylist'
      @chat_message.service_provider = current_user if current_user.is_a?(ServiceProvider)
    when 'admin'
      @chat_message.user = @booking.user # Associate with booking user for relation
    end

    if @chat_message.save
      # ActionCable will handle the broadcasting via the channel
      render json: { status: 'success', message: 'Message sent' }
    else
      render json: { status: 'error', errors: @chat_message.errors.full_messages }
    end
  end

  def mark_read
    return head :forbidden unless can_access_chat?

    message_ids = params[:message_ids]
    if message_ids.present?
      @booking.chat_messages.where(id: message_ids).update_all(read_at: Time.current)
      render json: { status: 'success' }
    else
      render json: { status: 'error', message: 'No message IDs provided' }
    end
  end

  def upload_file
    return head :forbidden unless can_access_chat?

    if params[:file].present?
      # Handle file upload (could be integrated with Active Storage)
      uploaded_file = params[:file]
      
      # Create a message with file attachment
      @chat_message = @booking.chat_messages.create!(
        user: determine_user_type == 'customer' ? current_user : @booking.user,
        service_provider: @booking.service_provider,
        message: "📎 Shared a file: #{uploaded_file.original_filename}",
        sender_type: determine_user_type
      )

      # Here you would typically attach the file using Active Storage
      # @chat_message.file.attach(uploaded_file)

      render json: { 
        status: 'success', 
        message: 'File uploaded successfully',
        message_id: @chat_message.id
      }
    else
      render json: { status: 'error', message: 'No file provided' }
    end
  end

  private

  def set_booking
    @booking = Booking.find(params[:booking_id] || params[:id])
  rescue ActiveRecord::RecordNotFound
    redirect_to chat_index_path, alert: 'Chat not found'
  end

  def current_user_bookings
    case current_user
    when User
      current_user.bookings
    when ServiceProvider
      current_user.bookings
    when Administrator
      Booking.all
    else
      Booking.none
    end
  end

  def can_access_chat?
    case current_user
    when Administrator
      true # Admins can access all chats
    when User
      @booking.user == current_user
    when ServiceProvider
      @booking.service_provider == current_user
    else
      false
    end
  end

  def determine_user_type
    case current_user
    when Administrator
      'admin'
    when User
      'customer'
    when ServiceProvider
      'hairstylist'
    end
  end

  def determine_user_id
    current_user.id
  end

  def mark_messages_as_read
    # Mark messages as read for the current user type
    unread_messages = @booking.chat_messages.where(read_at: nil)
    
    # Don't mark own messages as read
    case determine_user_type
    when 'customer'
      unread_messages.where.not(sender_type: 'customer').update_all(read_at: Time.current)
    when 'hairstylist'
      unread_messages.where.not(sender_type: 'hairstylist').update_all(read_at: Time.current)
    when 'admin'
      # Admins can see all messages but don't need to mark as read
    end
  end

  def message_params
    params.require(:chat_message).permit(:message)
  end
end