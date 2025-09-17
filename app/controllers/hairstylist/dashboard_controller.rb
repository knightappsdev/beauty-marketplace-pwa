class Hairstylist::DashboardController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_hairstylist!
  before_action :set_service_provider

  def index
    @stats = {
      total_bookings: @service_provider.bookings.count,
      pending_bookings: @service_provider.bookings.allocated.count,
      completed_bookings: @service_provider.bookings.completed.count,
      total_revenue: @service_provider.bookings.completed.joins(:service).sum('services.price'),
      average_rating: @service_provider.average_rating,
      total_reviews: @service_provider.total_reviews
    }
    
    # Recent bookings
    @recent_bookings = @service_provider.bookings
                                       .includes(:user, :service)
                                       .order(created_at: :desc)
                                       .limit(5)
    
    # Recent reviews
    @recent_reviews = @service_provider.reviews
                                      .approved
                                      .includes(:user)
                                      .order(created_at: :desc)
                                      .limit(3)
  end

  def bookings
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

  def profile
    @service_provider = current_user.service_provider
    @services = @service_provider.services.order(:category, :name)
  end

  def settings
    @service_provider = current_user.service_provider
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
end