class WhatsappBookingsController < ApplicationController
  skip_before_action :verify_authenticity_token
  before_action :find_or_create_user_by_phone, only: [:create]
  
  # Handle WhatsApp-initiated bookings
  def create
    @booking = @user.bookings.build(booking_params)
    @booking.created_via = 'whatsapp'
    @booking.whatsapp_phone = params[:phone]
    
    if @booking.save
      # Send confirmation via WhatsApp
      WhatsappNotificationJob.perform_later(@booking.id, 'booking_confirmation')
      
      render json: { 
        success: true, 
        booking_id: @booking.id, 
        reference: @booking.booking_reference,
        message: 'Booking created successfully and confirmation sent via WhatsApp'
      }, status: :created
    else
      render json: { 
        success: false, 
        errors: @booking.errors.full_messages 
      }, status: :unprocessable_entity
    end
  end
  
  # Handle WhatsApp booking status inquiries
  def status
    booking = Booking.find_by(booking_reference: params[:reference])
    
    if booking
      render json: {
        success: true,
        booking: {
          reference: booking.booking_reference,
          status: booking.status,
          service: booking.service.name,
          provider: booking.service_provider&.business_name,
          scheduled_at: booking.scheduled_at,
          total_amount: booking.total_amount
        }
      }
    else
      render json: {
        success: false,
        message: 'Booking not found'
      }, status: :not_found
    end
  end
  
  # Handle WhatsApp booking cancellations
  def cancel
    booking = Booking.find_by(booking_reference: params[:reference])
    
    if booking && booking.status.in?(['pending_allocation', 'allocated', 'confirmed'])
      booking.update!(
        status: 'cancelled',
        cancelled_at: Time.current,
        cancellation_reason: 'Cancelled via WhatsApp'
      )
      
      render json: {
        success: true,
        message: 'Booking cancelled successfully'
      }
    elsif booking
      render json: {
        success: false,
        message: "Cannot cancel booking with status: #{booking.status}"
      }, status: :unprocessable_entity
    else
      render json: {
        success: false,
        message: 'Booking not found'
      }, status: :not_found
    end
  end
  
  # List available services for WhatsApp booking
  def services
    city = params[:city]&.downcase
    category = params[:category]&.downcase
    
    services = Service.active
                     .joins(:service_provider)
                     .where(service_providers: { active: true })
    
    services = services.where('LOWER(service_providers.city) = ?', city) if city.present?
    services = services.where(category: category) if category.present?
    
    services = services.includes(:service_provider)
                      .limit(10)
                      .order(:price)
    
    render json: {
      success: true,
      services: services.map do |service|
        {
          id: service.id,
          name: service.name,
          description: service.description,
          price: service.price,
          duration: service.duration,
          category: service.category,
          provider: {
            id: service.service_provider.id,
            name: service.service_provider.business_name,
            city: service.service_provider.city,
            rating: service.service_provider.average_rating,
            phone: service.service_provider.phone
          }
        }
      end
    }
  end
  
  # Get available time slots for a service
  def availability
    service = Service.find(params[:service_id])
    date = Date.parse(params[:date]) rescue Date.current
    
    # Simple availability logic - in production this would be more complex
    available_slots = generate_time_slots(service, date)
    
    render json: {
      success: true,
      date: date.strftime('%Y-%m-%d'),
      service: {
        id: service.id,
        name: service.name,
        duration: service.duration,
        provider: service.service_provider.business_name
      },
      available_slots: available_slots
    }
  rescue ActiveRecord::RecordNotFound
    render json: {
      success: false,
      message: 'Service not found'
    }, status: :not_found
  end

  private

  def find_or_create_user_by_phone
    phone = params[:phone]
    name = params[:name] || "WhatsApp User #{phone.last(4)}"
    
    @user = User.find_by(phone: phone)
    
    unless @user
      # Create a new user for WhatsApp booking
      @user = User.create!(
        name: name,
        phone: phone,
        role: 'customer',
        email: "whatsapp_#{SecureRandom.hex(8)}@beautymarketplace.temp",
        password: SecureRandom.hex(16),
        email_verified_at: Time.current # Skip email verification for WhatsApp users
      )
      
      # Send welcome message
      WhatsappNotificationJob.perform_later(nil, 'welcome_message', phone, name)
    end
  end

  def booking_params
    params.require(:booking).permit(
      :service_id,
      :scheduled_at,
      :special_requests,
      :total_amount
    ).tap do |booking_params|
      # Parse scheduled_at if it's a string
      if booking_params[:scheduled_at].is_a?(String)
        booking_params[:scheduled_at] = DateTime.parse(booking_params[:scheduled_at])
      end
      
      # Set service_provider_id from service
      if booking_params[:service_id].present?
        service = Service.find(booking_params[:service_id])
        booking_params[:service_provider_id] = service.service_provider_id
        booking_params[:total_amount] ||= service.price
      end
    end
  end

  def generate_time_slots(service, date)
    # Skip past dates
    return [] if date < Date.current
    
    # Basic time slots from 9 AM to 6 PM
    base_slots = [
      '09:00', '09:30', '10:00', '10:30', '11:00', '11:30',
      '12:00', '12:30', '13:00', '13:30', '14:00', '14:30',
      '15:00', '15:30', '16:00', '16:30', '17:00', '17:30'
    ]
    
    # Filter out slots that are too close to current time for today
    if date == Date.current
      current_hour = Time.current.hour
      current_minute = Time.current.min
      
      base_slots = base_slots.select do |slot|
        slot_hour, slot_minute = slot.split(':').map(&:to_i)
        slot_time = Time.current.change(hour: slot_hour, min: slot_minute)
        slot_time > Time.current + 2.hours # Minimum 2 hours advance booking
      end
    end
    
    # In a real application, you'd check against existing bookings
    # For now, randomly remove some slots to simulate bookings
    if date <= Date.current + 2.days
      base_slots.sample(base_slots.length - 3) # Remove 3 random slots for recent dates
    else
      base_slots
    end
  end
end