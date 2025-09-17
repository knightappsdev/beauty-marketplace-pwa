class Admin::DashboardController < Admin::BaseController
  before_action :require_admin!
  
  def index
    @admin_count = Administrator.all.size
    
    # Booking statistics
    @booking_stats = {
      pending_allocation: Booking.pending_allocation.count,
      total_today: Booking.where('DATE(created_at) = ?', Date.current).count,
      total_this_week: Booking.where(created_at: Date.current.beginning_of_week..Date.current.end_of_week).count,
      total_this_month: Booking.where(created_at: Date.current.beginning_of_month..Date.current.end_of_month).count,
      completed: Booking.completed.count,
      cancelled: Booking.cancelled.count
    }
    
    # Service provider statistics
    @provider_stats = {
      total: ServiceProvider.count,
      active: ServiceProvider.active.count,
      with_subscription: ServiceProvider.with_active_subscription.count,
      pending_approval: ServiceProvider.where(active: false).count
    }
    
    # User statistics
    @user_stats = {
      total: User.count,
      customers: User.where(role: 'customer').count,
      hairstylists: User.where(role: 'hairstylist').count,
      new_this_month: User.where(created_at: Date.current.beginning_of_month..Date.current.end_of_month).count
    }
    
    # Recent activity
    @recent_bookings = Booking.includes(:user, :service_provider, :service)
                             .order(created_at: :desc)
                             .limit(10)
    
    @pending_allocations = Booking.pending_allocation
                                 .includes(:user, :service)
                                 .order(created_at: :desc)
                                 .limit(5)
                                 
    @pending_reviews = Review.pending_approval
                            .includes(:user, :service_provider)
                            .order(created_at: :desc)
                            .limit(5)
  end
  
  private
  
  def require_admin!
    redirect_to root_path unless current_user&.super_admin?
  end
end
