class HomeController < ApplicationController
  def index
    @featured_providers = ServiceProvider.active
                                         .with_active_subscription
                                         .includes(:user, :services, :reviews)
                                         .order(rating: :desc, total_reviews: :desc)
                                         .limit(6)
    
    @service_categories = Service::CATEGORIES.map do |category|
      {
        name: category,
        display_name: category.humanize,
        count: Service.active.where(category: category).count
      }
    end
    
    @recent_reviews = Review.approved
                           .includes(:user, :service_provider)
                           .order(created_at: :desc)
                           .limit(3)
  end
end
