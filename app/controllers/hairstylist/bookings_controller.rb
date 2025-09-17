class Hairstylist::BookingsController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_hairstylist!
  before_action :set_service_provider
  before_action :set_booking, only: [:show, :accept, :complete, :cancel]

  def index
    @bookings = @service_provider.bookings
                                 .includes(:user, :service)
                                 .order(created_at: :desc)
                                 .page(params[:page]).per(10)
    
    # Filter by status if provided
    if params[:status].present? && params[:status] != 'all'
      @bookings = @bookings.where(status: params[:status])
    end
    
    @booking_counts = {
      all: @service_provider.bookings.count,
      allocated: @service_provider.bookings.allocated.count,
      completed: @service_provider.bookings.completed.count,
      cancelled: @service_provider.bookings.cancelled.count
    }
  end

  def show
    @messages = @booking.chat_messages.includes(:user).order(created_at: :asc)
  end

  def accept
    if @booking.allocated?
      @booking.update(status: 'confirmed', confirmed_at: Time.current)
      
      # Log the status change
      @booking.chat_messages.create!(
        user: current_user,
        message: "Booking has been accepted by #{@service_provider.business_name}",
        message_type: 'system'
      )
      
      redirect_to hairstylist_booking_path(@booking), notice: 'Booking accepted successfully!'
    else
      redirect_to hairstylist_bookings_path, alert: 'Unable to accept this booking.'
    end
  end

  def complete
    if @booking.confirmed?
      @booking.update(status: 'completed', completed_at: Time.current)
      
      # Log the completion
      @booking.chat_messages.create!(
        user: current_user,
        message: "Service has been completed. Thank you for choosing #{@service_provider.business_name}!",
        message_type: 'system'
      )
      
      redirect_to hairstylist_booking_path(@booking), notice: 'Booking marked as completed!'
    else
      redirect_to hairstylist_bookings_path, alert: 'Unable to complete this booking.'
    end
  end

  def cancel
    if @booking.allocated? || @booking.confirmed?
      @booking.update(
        status: 'cancelled', 
        cancelled_at: Time.current,
        cancellation_reason: params[:cancellation_reason] || 'Cancelled by service provider'
      )
      
      # Log the cancellation
      @booking.chat_messages.create!(
        user: current_user,
        message: "Booking has been cancelled by #{@service_provider.business_name}. Reason: #{@booking.cancellation_reason}",
        message_type: 'system'
      )
      
      redirect_to hairstylist_bookings_path, notice: 'Booking cancelled successfully.'
    else
      redirect_to hairstylist_bookings_path, alert: 'Unable to cancel this booking.'
    end
  end

  private
  
  def ensure_hairstylist!
    unless current_user&.hairstylist?
      redirect_to root_path, alert: 'Access denied. Hairstylist account required.'
    end
  end
  
  def set_service_provider
    @service_provider = current_user.service_provider
    
    unless @service_provider
      redirect_to root_path, alert: 'Service provider profile not found. Please contact support.'
    end
  end
  
  def set_booking
    @booking = @service_provider.bookings.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    redirect_to hairstylist_bookings_path, alert: 'Booking not found.'
  end
end