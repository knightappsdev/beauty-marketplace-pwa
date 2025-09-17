class Admin::BookingsController < Admin::BaseController
  before_action :set_booking, only: [:show, :edit, :update, :destroy, :allocate, :change_status]
  before_action :require_admin!

  def index
    @bookings = Booking.includes(:user, :service_provider, :service)
                      .order(created_at: :desc)
    
    # Filter by status if provided
    if params[:status].present?
      @bookings = @bookings.where(status: params[:status])
    end
    
    # Filter by allocation status
    case params[:allocation]
    when 'pending'
      @bookings = @bookings.pending_allocation
    when 'allocated'
      @bookings = @bookings.where.not(status: 'pending_allocation')
    end
    
    @bookings = @bookings.page(params[:page]).per(10)
    
    # Statistics for dashboard
    @stats = {
      pending_allocation: Booking.pending_allocation.count,
      total_today: Booking.where('DATE(created_at) = ?', Date.current).count,
      total_this_month: Booking.where(created_at: Date.current.beginning_of_month..Date.current.end_of_month).count,
      cancelled: Booking.cancelled.count
    }
  end

  def show
  end

  def new
    @booking = Booking.new
  end

  def create
    @booking = Booking.new(booking_params)

    if @booking.save
      redirect_to admin_booking_path(@booking), notice: 'Booking was successfully created.'
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @booking.update(booking_params)
      redirect_to admin_booking_path(@booking), notice: 'Booking was successfully updated.'
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @booking.destroy
    redirect_to admin_bookings_path, notice: 'Booking was successfully deleted.'
  end
  
  # Custom allocation action
  def allocate
    @available_providers = ServiceProvider.active
                                         .with_active_subscription
                                         .includes(:user)
                                         .order(:business_name)
    
    if request.post?
      provider = ServiceProvider.find(params[:provider_id])
      
      @booking.update!(
        service_provider: provider,
        status: 'allocated',
        allocated_by_admin: true,
        admin_notes: params[:admin_notes]
      )
      
      redirect_to admin_booking_path(@booking), notice: 'Booking successfully allocated to #{provider.business_name}'
    end
  end
  
  # Change booking status
  def change_status
    new_status = params[:new_status]
    
    if Booking::STATUSES.include?(new_status)
      @booking.update!(status: new_status, admin_notes: params[:admin_notes])
      redirect_to admin_booking_path(@booking), notice: "Booking status changed to #{new_status.humanize}"
    else
      redirect_to admin_booking_path(@booking), alert: 'Invalid status'
    end
  end

  private

  def set_booking
    @booking = Booking.find(params[:id])
  end

  def booking_params
    params.require(:booking).permit(:user_id, :service_provider_id, :service_id, :status, :scheduled_at, :whatsapp_phone, :customer_notes, :provider_notes, :total_amount, :allocated_by_admin, :admin_notes, :created_via, :booking_reference)
  end
  
  def require_admin!
    redirect_to root_path unless current_user&.super_admin?
  end
end
