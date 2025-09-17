class Admin::ChatMonitoringController < Admin::BaseController
  def index
    @active_chats = Booking.joins(:chat_messages)
                          .where(chat_messages: { created_at: 24.hours.ago.. })
                          .includes(:user, :service_provider, :service, :chat_messages)
                          .distinct
                          .order('chat_messages.created_at DESC')
                          .limit(20)

    @flagged_messages = ChatMessage.flagged
                                  .includes(:booking, :user, :service_provider)
                                  .recent
                                  .limit(15)

    @recent_activity = ChatMessage.where(created_at: 1.hour.ago..)
                                 .includes(:booking, :user, :service_provider)
                                 .recent
                                 .limit(10)

    @stats = {
      total_chats: @active_chats.count,
      flagged_messages: @flagged_messages.count,
      active_now: @active_chats.joins(:chat_messages)
                              .where(chat_messages: { created_at: 1.hour.ago.. }).count,
      total_messages_today: ChatMessage.where(created_at: Date.current.beginning_of_day..).count
    }
  end

  def show
    @booking = Booking.find(params[:id])
    @chat_messages = @booking.chat_messages
                             .includes(:user, :service_provider)
                             .order(:created_at)

    respond_to do |format|
      format.html
      format.json do
        render json: {
          booking: {
            id: @booking.id,
            reference: @booking.booking_reference,
            customer: @booking.user.name,
            hairstylist: @booking.service_provider.business_name,
            service: @booking.service.name,
            status: @booking.status
          },
          messages: @chat_messages.map do |msg|
            {
              id: msg.id,
              message: msg.message,
              sender_type: msg.sender_type,
              sender_name: msg.sender_name,
              created_at: msg.created_at,
              read_at: msg.read_at,
              admin_flagged: msg.admin_flagged?,
              admin_notes: msg.admin_notes
            }
          end
        }
      end
    end
  end

  def flag_message
    @message = ChatMessage.find(params[:message_id])
    @message.flag_for_admin!(params[:notes])

    respond_to do |format|
      format.json do
        render json: { 
          status: 'success', 
          message: 'Message flagged successfully',
          flagged: @message.admin_flagged?
        }
      end
      format.html { redirect_back(fallback_location: admin_chat_monitoring_index_path) }
    end
  end

  def unflag_message
    @message = ChatMessage.find(params[:message_id])
    @message.update!(admin_flagged: false, admin_notes: nil)

    respond_to do |format|
      format.json do
        render json: { 
          status: 'success', 
          message: 'Message unflagged successfully',
          flagged: @message.admin_flagged?
        }
      end
      format.html { redirect_back(fallback_location: admin_chat_monitoring_index_path) }
    end
  end

  def send_admin_message
    @booking = Booking.find(params[:booking_id])
    
    @message = @booking.chat_messages.create!(
      user: @booking.user, # Associate with booking user for relation
      service_provider: @booking.service_provider,
      message: params[:message],
      sender_type: 'admin',
      admin_monitored: true
    )

    if @message.persisted?
      render json: { 
        status: 'success', 
        message: 'Admin message sent',
        message_data: {
          id: @message.id,
          message: @message.message,
          sender_type: 'admin',
          sender_name: 'Admin',
          created_at: @message.created_at.strftime('%H:%M')
        }
      }
    else
      render json: { 
        status: 'error', 
        errors: @message.errors.full_messages 
      }
    end
  end

  def export_conversation
    @booking = Booking.find(params[:booking_id])
    @messages = @booking.chat_messages.includes(:user, :service_provider).order(:created_at)

    respond_to do |format|
      format.csv do
        csv_data = generate_csv_export(@booking, @messages)
        send_data csv_data, 
                  filename: "chat_export_#{@booking.booking_reference}_#{Date.current}.csv",
                  type: 'text/csv'
      end
      
      format.json do
        render json: {
          booking: @booking.booking_reference,
          exported_at: Time.current,
          messages: @messages.map do |msg|
            {
              timestamp: msg.created_at,
              sender: msg.sender_name,
              sender_type: msg.sender_type,
              message: msg.message,
              flagged: msg.admin_flagged?,
              notes: msg.admin_notes
            }
          end
        }
      end
    end
  end

  def bulk_action
    message_ids = params[:message_ids]
    action = params[:bulk_action]

    case action
    when 'flag'
      ChatMessage.where(id: message_ids).update_all(
        admin_flagged: true, 
        admin_monitored: true,
        admin_notes: params[:bulk_notes]
      )
      message = "#{message_ids.count} messages flagged"
    when 'unflag'
      ChatMessage.where(id: message_ids).update_all(
        admin_flagged: false,
        admin_notes: nil
      )
      message = "#{message_ids.count} messages unflagged"
    when 'mark_monitored'
      ChatMessage.where(id: message_ids).update_all(admin_monitored: true)
      message = "#{message_ids.count} messages marked as monitored"
    else
      return render json: { status: 'error', message: 'Invalid action' }
    end

    render json: { status: 'success', message: message }
  end

  def statistics
    # Comprehensive chat statistics for admin dashboard
    @stats = {
      daily_messages: ChatMessage.where(created_at: 7.days.ago..)
                                .group("DATE(created_at)")
                                .count,
      messages_by_type: ChatMessage.group(:sender_type).count,
      flagged_by_day: ChatMessage.flagged
                                .where(created_at: 7.days.ago..)
                                .group("DATE(created_at)")
                                .count,
      top_active_bookings: Booking.joins(:chat_messages)
                                 .select('bookings.*, COUNT(chat_messages.id) as message_count')
                                 .group('bookings.id')
                                 .order('message_count DESC')
                                 .limit(10),
      response_times: calculate_response_times,
      peak_hours: ChatMessage.where(created_at: 7.days.ago..)
                            .group("EXTRACT(hour FROM created_at)")
                            .count
    }

    respond_to do |format|
      format.html
      format.json { render json: @stats }
    end
  end

  private

  def generate_csv_export(booking, messages)
    require 'csv'
    
    CSV.generate(headers: true) do |csv|
      csv << [
        'Booking Reference', 'Customer', 'Hairstylist', 'Service',
        'Timestamp', 'Sender', 'Sender Type', 'Message', 'Flagged', 'Admin Notes'
      ]
      
      messages.each do |message|
        csv << [
          booking.booking_reference,
          booking.user.name,
          booking.service_provider.business_name,
          booking.service.name,
          message.created_at.strftime('%Y-%m-%d %H:%M:%S'),
          message.sender_name,
          message.sender_type,
          message.message,
          message.admin_flagged? ? 'Yes' : 'No',
          message.admin_notes
        ]
      end
    end
  end

  def calculate_response_times
    # Calculate average response times between customer and hairstylist messages
    response_times = []
    
    Booking.joins(:chat_messages).distinct.limit(50).each do |booking|
      messages = booking.chat_messages.order(:created_at)
      
      messages.each_cons(2) do |prev_msg, curr_msg|
        if prev_msg.sender_type != curr_msg.sender_type
          response_time = curr_msg.created_at - prev_msg.created_at
          response_times << response_time if response_time < 24.hours
        end
      end
    end
    
    return {} if response_times.empty?
    
    {
      average: response_times.sum / response_times.length,
      median: response_times.sort[response_times.length / 2],
      fastest: response_times.min,
      slowest: response_times.max
    }
  end
end