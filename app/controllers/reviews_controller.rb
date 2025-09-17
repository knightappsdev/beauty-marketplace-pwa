class ReviewsController < ApplicationController
  before_action :authenticate_user!, except: [:index, :show]
  before_action :set_review, only: [:show, :edit, :update, :destroy]
  before_action :set_service_provider, only: [:index, :new, :create]
  before_action :set_booking, only: [:new, :create]

  def index
    @reviews = @service_provider.reviews.approved
                               .includes(:user, :booking)
                               .recent
                               .page(params[:page])
                               .per(10)

    @average_rating = @reviews.average(:rating)&.round(1) || 0
    @rating_distribution = @reviews.group(:rating).count
    @total_reviews = @reviews.count

    respond_to do |format|
      format.html
      format.json do
        render json: {
          reviews: @reviews.map do |review|
            {
              id: review.id,
              rating: review.rating,
              title: review.title,
              comment: review.comment,
              user_name: review.user.name,
              created_at: review.created_at,
              sentiment: review.sentiment_score,
              images: review.review_images.attached? ? review.review_images.map { |img| url_for(img) } : []
            }
          end,
          stats: {
            average_rating: @average_rating,
            total_reviews: @total_reviews,
            rating_distribution: @rating_distribution
          }
        }
      end
    end
  end

  def show
    @service_provider = @review.service_provider
    redirect_to service_provider_reviews_path(@service_provider) unless @review.approved?
  end

  def new
    @review = @booking.build_review
    @review.service_provider = @service_provider
    @review.user = current_user

    # Check if user can leave a review
    unless can_create_review?
      redirect_to service_provider_path(@service_provider), 
                  alert: 'You can only review completed bookings or have already reviewed this booking.'
      return
    end
  end

  def create
    @review = @booking.build_review(review_params)
    @review.service_provider = @service_provider
    @review.user = current_user

    if @review.save
      if @review.approved?
        redirect_to service_provider_path(@service_provider), 
                    notice: 'Review submitted successfully!'
      else
        redirect_to service_provider_path(@service_provider), 
                    notice: 'Review submitted and is pending approval. Thank you for your feedback!'
      end
    else
      render :new
    end
  end

  def edit
    # Only allow editing if review hasn't been approved yet or within 24 hours
    unless can_edit_review?
      redirect_to service_provider_path(@review.service_provider),
                  alert: 'This review can no longer be edited.'
      return
    end
  end

  def update
    if @review.update(review_params)
      # Reset approval status when edited
      @review.update_column(:approved, nil) unless @review.approved == false
      
      redirect_to service_provider_path(@review.service_provider),
                  notice: 'Review updated successfully.'
    else
      render :edit
    end
  end

  def destroy
    service_provider = @review.service_provider
    
    if can_delete_review?
      @review.destroy
      redirect_to service_provider_path(service_provider),
                  notice: 'Review deleted successfully.'
    else
      redirect_to service_provider_path(service_provider),
                  alert: 'This review cannot be deleted.'
    end
  end

  # Ajax endpoint for reporting a review
  def report
    @review = Review.find(params[:id])
    reason = params[:reason] || 'Inappropriate content'
    
    @review.flag_for_moderation!(reason)
    
    render json: { 
      status: 'success', 
      message: 'Review has been reported and will be reviewed by our moderation team.' 
    }
  rescue ActiveRecord::RecordNotFound
    render json: { status: 'error', message: 'Review not found.' }, status: 404
  end

  # Ajax endpoint for helpful votes (future enhancement)
  def vote
    @review = Review.find(params[:id])
    vote_type = params[:vote_type] # 'helpful' or 'not_helpful'
    
    # This could be expanded to track helpful votes per user
    # For now, just return success
    
    render json: { 
      status: 'success',
      message: 'Thank you for your feedback!'
    }
  rescue ActiveRecord::RecordNotFound
    render json: { status: 'error', message: 'Review not found.' }, status: 404
  end

  private

  def set_review
    @review = Review.find(params[:id])
    
    # Ensure user can only access their own reviews for editing/deleting
    if action_name.in?(['edit', 'update', 'destroy']) && @review.user != current_user
      redirect_to root_path, alert: 'Access denied.'
    end
  end

  def set_service_provider
    @service_provider = ServiceProvider.find(params[:service_provider_id])
  rescue ActiveRecord::RecordNotFound
    redirect_to service_providers_path, alert: 'Service provider not found.'
  end

  def set_booking
    @booking = current_user.bookings.find(params[:booking_id]) if params[:booking_id]
    
    if @booking.nil?
      redirect_to service_provider_path(@service_provider),
                  alert: 'Booking not found. You can only review completed bookings.'
    end
  end

  def review_params
    params.require(:review).permit(:rating, :title, :comment, review_images: [])
  end

  def can_create_review?
    return false unless @booking
    return false unless @booking.completed?
    return false if @booking.review.present? # Already reviewed
    return false unless @booking.user == current_user
    true
  end

  def can_edit_review?
    return false unless @review.user == current_user
    return false if @review.approved == false # Rejected reviews can't be edited
    return false if @review.approved? && @review.created_at < 24.hours.ago # Approved reviews can only be edited within 24h
    true
  end

  def can_delete_review?
    return false unless @review.user == current_user
    return false if @review.approved? && @review.created_at < 24.hours.ago # Same rule as editing
    true
  end
end