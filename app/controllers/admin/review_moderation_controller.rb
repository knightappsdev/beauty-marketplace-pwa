class Admin::ReviewModerationController < Admin::BaseController
  before_action :set_review, only: [:show, :approve, :reject, :flag, :unflag]

  def index
    @filter = params[:filter] || 'pending'
    
    @reviews = case @filter
              when 'pending'
                Review.pending_approval
              when 'flagged'
                Review.flagged_for_moderation
              when 'approved'
                Review.approved
              when 'rejected'
                Review.rejected
              when 'all'
                Review.all
              else
                Review.pending_approval
              end

    @reviews = @reviews.includes(:user, :service_provider, :booking)
                      .order(created_at: :desc)
                      .page(params[:page])
                      .per(20)

    @stats = {
      pending: Review.pending_approval.count,
      flagged: Review.flagged_for_moderation.count,
      approved: Review.approved.count,
      rejected: Review.rejected.count,
      total: Review.count
    }

    respond_to do |format|
      format.html
      format.json do
        render json: {
          reviews: @reviews.map { |review| serialize_review(review) },
          stats: @stats,
          pagination: {
            current_page: @reviews.current_page,
            total_pages: @reviews.total_pages,
            total_count: @reviews.total_count
          }
        }
      end
    end
  end

  def show
    @review_history = Review.where(user: @review.user)
                           .where.not(id: @review.id)
                           .includes(:service_provider)
                           .order(created_at: :desc)
                           .limit(10)

    @user_stats = {
      total_reviews: @review.user.reviews.count,
      approved_reviews: @review.user.reviews.approved.count,
      average_rating: @review.user.reviews.approved.average(:rating)&.round(2) || 0,
      flagged_reviews: @review.user.reviews.flagged_for_moderation.count
    }
  end

  def approve
    @review.approve!(current_admin)
    
    respond_to do |format|
      format.json do
        render json: { 
          status: 'success', 
          message: 'Review approved successfully',
          review: serialize_review(@review)
        }
      end
      format.html do
        redirect_back(
          fallback_location: admin_review_moderation_index_path,
          notice: 'Review approved successfully'
        )
      end
    end
  rescue => e
    respond_to do |format|
      format.json { render json: { status: 'error', message: e.message } }
      format.html { redirect_back(fallback_location: admin_review_moderation_index_path, alert: e.message) }
    end
  end

  def reject
    reason = params[:reason] || 'Rejected by admin'
    @review.reject!(reason, current_admin)
    
    respond_to do |format|
      format.json do
        render json: { 
          status: 'success', 
          message: 'Review rejected successfully',
          review: serialize_review(@review)
        }
      end
      format.html do
        redirect_back(
          fallback_location: admin_review_moderation_index_path,
          notice: 'Review rejected successfully'
        )
      end
    end
  rescue => e
    respond_to do |format|
      format.json { render json: { status: 'error', message: e.message } }
      format.html { redirect_back(fallback_location: admin_review_moderation_index_path, alert: e.message) }
    end
  end

  def flag
    reason = params[:reason] || 'Flagged for review'
    @review.flag_for_moderation!(reason)
    
    respond_to do |format|
      format.json do
        render json: { 
          status: 'success', 
          message: 'Review flagged for moderation',
          review: serialize_review(@review)
        }
      end
      format.html do
        redirect_back(
          fallback_location: admin_review_moderation_index_path,
          notice: 'Review flagged for moderation'
        )
      end
    end
  end

  def unflag
    @review.unflag!
    
    respond_to do |format|
      format.json do
        render json: { 
          status: 'success', 
          message: 'Review unflagged successfully',
          review: serialize_review(@review)
        }
      end
      format.html do
        redirect_back(
          fallback_location: admin_review_moderation_index_path,
          notice: 'Review unflagged successfully'
        )
      end
    end
  end

  def bulk_action
    review_ids = params[:review_ids]
    action = params[:bulk_action]
    
    return render json: { status: 'error', message: 'No reviews selected' } if review_ids.blank?
    
    reviews = Review.where(id: review_ids)
    
    case action
    when 'approve'
      reviews.each { |review| review.approve!(current_admin) }
      message = "#{reviews.count} reviews approved"
    when 'reject'
      reason = params[:bulk_reason] || 'Bulk rejection by admin'
      reviews.each { |review| review.reject!(reason, current_admin) }
      message = "#{reviews.count} reviews rejected"
    when 'flag'
      reason = params[:bulk_reason] || 'Bulk flagged by admin'
      reviews.each { |review| review.flag_for_moderation!(reason) }
      message = "#{reviews.count} reviews flagged"
    when 'unflag'
      reviews.each { |review| review.unflag! }
      message = "#{reviews.count} reviews unflagged"
    else
      return render json: { status: 'error', message: 'Invalid action' }
    end
    
    render json: { status: 'success', message: message }
  rescue => e
    render json: { status: 'error', message: e.message }
  end

  def statistics
    # Comprehensive review moderation statistics
    @stats = {
      overview: {
        total_reviews: Review.count,
        pending_moderation: Review.pending_approval.count,
        flagged_reviews: Review.flagged_for_moderation.count,
        approved_reviews: Review.approved.count,
        rejected_reviews: Review.rejected.count
      },
      
      daily_activity: Review.where(created_at: 30.days.ago..)
                           .group("DATE(created_at)")
                           .count,
      
      moderation_activity: Review.where(moderated_at: 30.days.ago..)
                                .group("DATE(moderated_at)")
                                .group(:approved)
                                .count,
      
      sentiment_distribution: Review.approved
                                   .group_by(&:sentiment_score)
                                   .transform_values(&:count),
      
      rating_distribution: Review.approved.group(:rating).count,
      
      top_flagged_reasons: Review.flagged_for_moderation
                                .where.not(flag_reason: nil)
                                .group(:flag_reason)
                                .count
                                .sort_by { |_, count| -count }
                                .first(10),
      
      auto_approval_rate: calculate_auto_approval_rate,
      
      moderation_workload: Review.where(created_at: 7.days.ago..)
                                .group(:approved)
                                .count
    }

    respond_to do |format|
      format.html
      format.json { render json: @stats }
    end
  end

  def export
    reviews = Review.includes(:user, :service_provider, :booking)
                   .where(created_at: params[:start_date]..params[:end_date])

    respond_to do |format|
      format.csv do
        csv_data = generate_csv_export(reviews)
        send_data csv_data,
                  filename: "review_moderation_export_#{Date.current}.csv",
                  type: 'text/csv'
      end
    end
  end

  private

  def set_review
    @review = Review.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    respond_to do |format|
      format.json { render json: { status: 'error', message: 'Review not found' }, status: 404 }
      format.html { redirect_to admin_review_moderation_index_path, alert: 'Review not found' }
    end
  end



  def serialize_review(review)
    {
      id: review.id,
      title: review.title,
      comment: review.comment,
      rating: review.rating,
      user_name: review.user.name,
      user_email: review.user.email,
      service_provider: review.service_provider.business_name,
      service_name: review.booking.service.name,
      created_at: review.created_at,
      updated_at: review.updated_at,
      approval_status: review.approval_status,
      flagged_for_moderation: review.flagged_for_moderation?,
      flag_reason: review.flag_reason,
      admin_notes: review.admin_notes,
      moderated_at: review.moderated_at,
      sentiment_score: review.sentiment_score,
      needs_moderation: review.needs_moderation?,
      has_images: review.review_images.attached?
    }
  end

  def calculate_auto_approval_rate
    total_reviews = Review.where(created_at: 30.days.ago..).count
    return 0 if total_reviews == 0
    
    auto_approved = Review.where(
      created_at: 30.days.ago..,
      approved: true,
      moderated_by: nil
    ).count
    
    ((auto_approved.to_f / total_reviews) * 100).round(2)
  end

  def generate_csv_export(reviews)
    require 'csv'
    
    CSV.generate(headers: true) do |csv|
      csv << [
        'Review ID', 'User', 'Email', 'Service Provider', 'Service',
        'Rating', 'Title', 'Comment', 'Status', 'Flagged',
        'Flag Reason', 'Admin Notes', 'Created At', 'Moderated At',
        'Sentiment', 'Has Images'
      ]
      
      reviews.find_each do |review|
        csv << [
          review.id,
          review.user.name,
          review.user.email,
          review.service_provider.business_name,
          review.booking.service.name,
          review.rating,
          review.title,
          review.comment,
          review.approval_status,
          review.flagged_for_moderation? ? 'Yes' : 'No',
          review.flag_reason,
          review.admin_notes,
          review.created_at.strftime('%Y-%m-%d %H:%M:%S'),
          review.moderated_at&.strftime('%Y-%m-%d %H:%M:%S'),
          review.sentiment_score,
          review.review_images.attached? ? 'Yes' : 'No'
        ]
      end
    end
  end
end