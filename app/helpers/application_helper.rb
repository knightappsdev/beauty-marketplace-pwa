module ApplicationHelper
  # Generate `{controller}-{action}-page` class for body element
  def body_class
    path = controller_path.tr('/_', '-')
    action_name_map = {
      index: 'index',
      new: 'edit',
      edit: 'edit',
      update: 'edit',
      patch: 'edit',
      create: 'edit',
      destory: 'index'
    }
    mapped_action_name = action_name_map[action_name.to_sym] || action_name
    body_class_page = format('%s-%s-page', path, mapped_action_name)
    body_class_page
  end

  # Admin active for helper
  def admin_active_for(controller_name, navbar_name)
    if controller_name.to_s == admin_root_path
      return controller_name.to_s == navbar_name.to_s ? "active" : ""
    end
    navbar_name.to_s.include?(controller_name.to_s) ? 'active' : ''
  end

  def current_path
    request.env['PATH_INFO']
  end


  # DaisyUI flash message class helper with lighter colors
  def flash_daisy_class(level)
    case level.to_sym
    when :notice, :success
      'bg-green-100 text-green-800 border border-green-200'
    when :info
      'bg-blue-100 text-blue-800 border border-blue-200'
    when :warning
      'bg-yellow-100 text-yellow-800 border border-yellow-200'
    when :alert, :error
      'bg-red-100 text-red-800 border border-red-200'
    else
      'bg-blue-100 text-blue-800 border border-blue-200'
    end
  end

  # Dynamic validation helpers for admin forms
  def field_required?(model, field_name)
    model.class.validators_on(field_name.to_sym).any? { |v| v.is_a?(ActiveModel::Validations::PresenceValidator) }
  end
  
  # Chat helper methods
  def get_avatar_icon(sender_type)
    case sender_type
    when 'customer'
      '👤'
    when 'hairstylist'
      '✂️'
    when 'admin'
      '👨‍💼'
    else
      '💬'
    end
  end
  
  def booking_status_class(status)
    case status.to_s
    when 'pending'
      'badge-warning'
    when 'allocated', 'confirmed'
      'badge-info'
    when 'completed'
      'badge-success'
    when 'cancelled'
      'badge-error'
    else
      'badge-ghost'
    end
  end
  
  # Render star rating display
  def render_stars(rating, max_stars = 5)
    return '' if rating.nil?
    
    rating = rating.to_f.round(1)
    full_stars = rating.floor
    half_star = (rating - full_stars) >= 0.5 ? 1 : 0
    empty_stars = max_stars - full_stars - half_star
    
    html = ''
    
    # Full stars
    full_stars.times do
      html += '<span class="text-yellow-400">★</span>'
    end
    
    # Half star
    if half_star > 0
      html += '<span class="text-yellow-400">☆</span>'
    end
    
    # Empty stars
    empty_stars.times do
      html += '<span class="text-gray-300">☆</span>'
    end
    
    html.html_safe
  end
  
  # Simple star rating for display
  def simple_stars(rating)
    return '' if rating.nil?
    ('★' * rating.to_i + '☆' * (5 - rating.to_i)).html_safe
  end
  
  # Review status badge classes
  def review_status_badge_class(status)
    case status.to_s
    when 'pending'
      'badge-warning'
    when 'approved'
      'badge-success'
    when 'rejected'
      'badge-error'
    else
      'badge-ghost'
    end
  end
  
  # Sentiment badge classes
  def sentiment_badge_class(sentiment)
    case sentiment.to_s
    when 'positive'
      'badge-success'
    when 'negative'
      'badge-error'
    when 'neutral'
      'badge-info'
    else
      'badge-ghost'
    end
  end
end
