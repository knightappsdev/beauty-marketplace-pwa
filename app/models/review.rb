class Review < ApplicationRecord
  belongs_to :user
  belongs_to :service_provider
  belongs_to :booking
  
  validates :rating, presence: true, inclusion: { in: 1..5 }
  validates :title, presence: true, length: { minimum: 5, maximum: 100 }
  validates :comment, presence: true, length: { minimum: 10, maximum: 1000 }
  validates :user_id, uniqueness: { scope: :booking_id, message: 'can only review each booking once' }
  
  scope :approved, -> { where(approved: true) }
  scope :pending_approval, -> { where(approved: [nil, false]) }
  scope :rejected, -> { where(approved: false) }
  scope :recent, -> { order(created_at: :desc) }
  scope :by_rating, ->(rating) { where(rating: rating) if rating.present? }
  scope :high_rating, -> { where(rating: [4, 5]) }
  scope :low_rating, -> { where(rating: [1, 2]) }
  scope :with_images, -> { where.not(images: [nil, '']) }
  scope :flagged_for_moderation, -> { where(flagged_for_moderation: true) }
  
  after_create :update_provider_rating, :check_auto_approval
  after_update :update_provider_rating, if: :saved_change_to_approved?
  
  # Image attachments using Active Storage
  has_many_attached :review_images
  
  def approval_status
    return 'pending' if approved.nil?
    approved? ? 'approved' : 'rejected'
  end
  
  def can_be_moderated?
    !approved?
  end
  
  def approve!(admin_user = nil)
    update!(
      approved: true, 
      moderated_by: admin_user&.id,
      moderated_at: Time.current
    )
  end
  
  def reject!(reason = nil, admin_user = nil)
    update!(
      approved: false,
      admin_notes: reason,
      moderated_by: admin_user&.id,
      moderated_at: Time.current
    )
  end
  
  def flag_for_moderation!(reason = nil)
    update!(
      flagged_for_moderation: true,
      flag_reason: reason
    )
  end
  
  def unflag!
    update!(
      flagged_for_moderation: false,
      flag_reason: nil
    )
  end
  
  def display_rating
    '★' * rating + '☆' * (5 - rating)
  end
  
  def sentiment_score
    # Simple sentiment analysis based on keywords
    positive_words = %w[excellent amazing wonderful great fantastic perfect love]
    negative_words = %w[terrible awful horrible bad worst hate disappointing]
    
    text = "#{title} #{comment}".downcase
    positive_count = positive_words.count { |word| text.include?(word) }
    negative_count = negative_words.count { |word| text.include?(word) }
    
    return 'positive' if positive_count > negative_count
    return 'negative' if negative_count > positive_count
    'neutral'
  end
  
  def needs_moderation?
    return true if flagged_for_moderation?
    return true if low_rating_with_harsh_words?
    return true if contains_inappropriate_content?
    false
  end
  
  private
  
  def update_provider_rating
    service_provider.update_rating! if approved?
  end
  
  def check_auto_approval
    # Auto-approve reviews that meet certain criteria
    if auto_approvable?
      update_column(:approved, true)
    elsif needs_moderation?
      flag_for_moderation!('Auto-flagged by system')
    end
  end
  
  def auto_approvable?
    return false if rating <= 2 # Low ratings need review
    return false if comment.length < 20 # Very short comments need review
    return false if contains_suspicious_patterns?
    return false if user.reviews.count < 1 # New users need review for first review
    true
  end
  
  def low_rating_with_harsh_words?
    return false unless rating <= 2
    
    harsh_words = %w[scam fraud fake terrible awful horrible disgusting]
    text = "#{title} #{comment}".downcase
    harsh_words.any? { |word| text.include?(word) }
  end
  
  def contains_inappropriate_content?
    inappropriate_patterns = [
      /\b\d{10,}\b/, # Phone numbers
      /@\w+\.\w+/, # Email addresses
      /https?:\/\/\S+/, # URLs
      /\b(fuck|shit|damn|bitch)\b/i # Profanity (basic list)
    ]
    
    text = "#{title} #{comment}"
    inappropriate_patterns.any? { |pattern| text.match?(pattern) }
  end
  
  def contains_suspicious_patterns?
    # Check for repetitive characters or obvious spam
    text = "#{title} #{comment}"
    return true if text.match?(/([a-z])\1{4,}/i) # More than 4 repeated characters
    return true if text.match?(/[A-Z]{10,}/) # Too many caps
    false
  end
end
