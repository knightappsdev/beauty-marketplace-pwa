class Hairstylist::SubscriptionsController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_hairstylist
  before_action :set_service_provider
  before_action :set_subscription, only: [:show, :update, :cancel, :reactivate]
  
  def index
    @subscriptions = @service_provider.subscriptions.order(created_at: :desc)
    @current_subscription = @service_provider.current_subscription
    @available_plans = Subscription.available_plans
  end
  
  def show
    @subscription_service = SubscriptionService.new(@service_provider, subscription: @subscription)
  end
  
  def new
    @plan_name = params[:plan]
    redirect_to hairstylist_subscriptions_path unless Subscription.plan_names.include?(@plan_name)
    
    @plan_data = Subscription::PLANS[@plan_name]
    @billing_cycle = params[:billing_cycle] || 'monthly'
  end
  
  def create
    @plan_name = subscription_params[:plan_name]
    @billing_cycle = subscription_params[:billing_cycle] || 'monthly'
    
    unless Subscription.plan_names.include?(@plan_name)
      flash[:error] = 'Invalid subscription plan selected.'
      redirect_to hairstylist_subscriptions_path and return
    end
    
    # Check if already has active subscription
    if @service_provider.current_subscription&.active?
      flash[:error] = 'You already have an active subscription. Please cancel it first or upgrade instead.'
      redirect_to hairstylist_subscriptions_path and return
    end
    
    subscription_service = SubscriptionService.new(@service_provider, plan_name: @plan_name, billing_cycle: @billing_cycle)
    result = subscription_service.create_subscription
    
    if result[:success]
      @subscription = result[:subscription]
      @stripe_subscription = result[:stripe_subscription]
      @client_secret = result[:client_secret]
      
      render :payment_confirmation
    else
      flash[:error] = "Failed to create subscription: #{result[:error]}"
      redirect_to hairstylist_subscriptions_path
    end
  end
  
  def update
    @plan_name = subscription_params[:plan_name]
    @billing_cycle = subscription_params[:billing_cycle] || @subscription.billing_cycle
    
    unless Subscription.plan_names.include?(@plan_name)
      flash[:error] = 'Invalid subscription plan selected.'
      redirect_to hairstylist_subscription_path(@subscription) and return
    end
    
    subscription_service = SubscriptionService.new(@service_provider, subscription: @subscription)
    result = subscription_service.update_subscription(@plan_name, @billing_cycle)
    
    if result[:success]
      flash[:success] = 'Subscription updated successfully!'
      redirect_to hairstylist_subscription_path(@subscription)
    else
      flash[:error] = "Failed to update subscription: #{result[:error]}"
      redirect_to hairstylist_subscription_path(@subscription)
    end
  end
  
  def cancel
    immediate = params[:immediate] == 'true'
    
    subscription_service = SubscriptionService.new(@service_provider, subscription: @subscription)
    result = subscription_service.cancel_subscription(immediate: immediate)
    
    if result[:success]
      message = immediate ? 'Subscription cancelled immediately.' : 'Subscription will be cancelled at the end of your billing period.'
      flash[:success] = message
    else
      flash[:error] = "Failed to cancel subscription: #{result[:error]}"
    end
    
    redirect_to hairstylist_subscriptions_path
  end
  
  def reactivate
    return unless @subscription.cancel_at_period_end?
    
    subscription_service = SubscriptionService.new(@service_provider, subscription: @subscription)
    result = subscription_service.reactivate_subscription
    
    if result[:success]
      flash[:success] = 'Subscription reactivated successfully!'
    else
      flash[:error] = "Failed to reactivate subscription: #{result[:error]}"
    end
    
    redirect_to hairstylist_subscriptions_path
  end
  
  def upgrade
    @current_subscription = @service_provider.current_subscription
    return redirect_to hairstylist_subscriptions_path unless @current_subscription&.active?
    
    @available_upgrades = available_upgrade_plans(@current_subscription.plan_name)\n    @plan_data = Subscription::PLANS\n  end\n  \n  def billing_portal\n    return unless @service_provider.stripe_customer_id.present?\n    \n    begin\n      session = Stripe::BillingPortal::Session.create(\n        customer: @service_provider.stripe_customer_id,\n        return_url: hairstylist_subscriptions_url\n      )\n      \n      redirect_to session.url, allow_other_host: true\n    rescue Stripe::StripeError => e\n      flash[:error] = \"Unable to access billing portal: #{e.message}\"\n      redirect_to hairstylist_subscriptions_path\n    end\n  end\n  \n  private\n  \n  def ensure_hairstylist\n    redirect_to root_path unless current_user.service_provider.present?\n  end\n  \n  def set_service_provider\n    @service_provider = current_user.service_provider\n  end\n  \n  def set_subscription\n    @subscription = @service_provider.subscriptions.find(params[:id])\n  end\n  \n  def subscription_params\n    params.require(:subscription).permit(:plan_name, :billing_cycle)\n  end\n  \n  def available_upgrade_plans(current_plan)\n    case current_plan\n    when 'basic'\n      ['premium', 'enterprise']\n    when 'premium'\n      ['enterprise']\n    else\n      []\n    end\n  end\nend"