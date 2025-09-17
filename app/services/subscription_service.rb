class SubscriptionService < ApplicationService
  attr_reader :service_provider, :subscription, :plan_name, :billing_cycle

  def initialize(service_provider, plan_name: nil, billing_cycle: 'monthly', subscription: nil)
    @service_provider = service_provider
    @plan_name = plan_name
    @billing_cycle = billing_cycle
    @subscription = subscription
  end

  # Create new subscription with Stripe
  def create_subscription
    return { success: false, error: 'Invalid plan' } unless valid_plan?
    
    begin
      # Create Stripe customer if not exists
      stripe_customer = find_or_create_stripe_customer
      
      # Get plan details
      plan_data = Subscription::PLANS[plan_name]
      price_amount = calculate_price_amount(plan_data[:price])
      
      # Create Stripe subscription
      stripe_subscription = Stripe::Subscription.create(
        customer: stripe_customer.id,
        items: [
          {
            price_data: {
              currency: 'usd',
              product_data: {
                name: "#{plan_name.titleize} Plan - #{service_provider.business_name}",
                description: plan_features_description
              },
              unit_amount: (price_amount * 100).to_i, # Convert to cents
              recurring: {
                interval: billing_cycle == 'yearly' ? 'year' : 'month'
              }
            }
          }
        ],
        payment_behavior: 'default_incomplete',
        payment_settings: { save_default_payment_method: 'on_subscription' },
        expand: ['latest_invoice.payment_intent'],
        metadata: {
          service_provider_id: service_provider.id,
          plan_name: plan_name,
          billing_cycle: billing_cycle
        }
      )
      
      # Create local subscription record
      @subscription = service_provider.subscriptions.create!(
        plan_name: plan_name,
        price: price_amount,
        billing_cycle: billing_cycle,
        status: 'pending',
        starts_at: Time.current,
        stripe_subscription_id: stripe_subscription.id,
        auto_renew: true
      )
      
      {
        success: true,
        subscription: @subscription,
        stripe_subscription: stripe_subscription,
        client_secret: stripe_subscription.latest_invoice.payment_intent.client_secret
      }
    rescue Stripe::StripeError => e
      Rails.logger.error "Stripe subscription creation failed: #{e.message}"
      { success: false, error: e.message }
    rescue => e
      Rails.logger.error "Subscription creation failed: #{e.message}"
      { success: false, error: 'Failed to create subscription' }
    end
  end

  # Update existing subscription
  def update_subscription(new_plan_name, new_billing_cycle = nil)
    return { success: false, error: 'No subscription found' } unless subscription
    return { success: false, error: 'Invalid plan' } unless Subscription::PLANS.key?(new_plan_name)
    
    begin
      stripe_subscription = Stripe::Subscription.retrieve(subscription.stripe_subscription_id)
      
      # Calculate new price
      plan_data = Subscription::PLANS[new_plan_name]
      new_billing_cycle ||= subscription.billing_cycle
      new_price = calculate_price_amount(plan_data[:price], new_billing_cycle)
      
      # Update Stripe subscription
      updated_stripe_subscription = Stripe::Subscription.update(
        subscription.stripe_subscription_id,
        items: [
          {
            id: stripe_subscription.items.data[0].id,
            price_data: {
              currency: 'usd',
              product_data: {
                name: "#{new_plan_name.titleize} Plan - #{service_provider.business_name}",
                description: plan_features_description(new_plan_name)
              },
              unit_amount: (new_price * 100).to_i,
              recurring: {
                interval: new_billing_cycle == 'yearly' ? 'year' : 'month'
              }
            }
          }
        ],
        proration_behavior: 'create_prorations',
        metadata: {
          service_provider_id: service_provider.id,
          plan_name: new_plan_name,
          billing_cycle: new_billing_cycle
        }
      )
      
      # Update local subscription
      subscription.update!(
        plan_name: new_plan_name,
        price: new_price,
        billing_cycle: new_billing_cycle
      )
      
      { success: true, subscription: subscription, stripe_subscription: updated_stripe_subscription }
    rescue Stripe::StripeError => e
      Rails.logger.error "Stripe subscription update failed: #{e.message}"
      { success: false, error: e.message }
    rescue => e
      Rails.logger.error "Subscription update failed: #{e.message}"
      { success: false, error: 'Failed to update subscription' }
    end
  end

  # Cancel subscription
  def cancel_subscription(immediate: false)
    return { success: false, error: 'No subscription found' } unless subscription
    
    begin
      if immediate
        # Cancel immediately
        Stripe::Subscription.delete(subscription.stripe_subscription_id)
        subscription.update!(status: 'cancelled', expires_at: Time.current)
      else
        # Cancel at period end
        Stripe::Subscription.update(
          subscription.stripe_subscription_id,
          cancel_at_period_end: true
        )
        subscription.update!(auto_renew: false)
      end
      
      { success: true, subscription: subscription }
    rescue Stripe::StripeError => e
      Rails.logger.error "Stripe subscription cancellation failed: #{e.message}"
      { success: false, error: e.message }
    rescue => e
      Rails.logger.error "Subscription cancellation failed: #{e.message}"
      { success: false, error: 'Failed to cancel subscription' }
    end
  end

  # Reactivate cancelled subscription
  def reactivate_subscription
    return { success: false, error: 'No subscription found' } unless subscription
    
    begin
      # Remove cancel at period end
      Stripe::Subscription.update(
        subscription.stripe_subscription_id,
        cancel_at_period_end: false
      )
      
      subscription.update!(auto_renew: true, status: 'active')
      
      { success: true, subscription: subscription }
    rescue Stripe::StripeError => e
      Rails.logger.error "Stripe subscription reactivation failed: #{e.message}"
      { success: false, error: e.message }
    rescue => e
      Rails.logger.error "Subscription reactivation failed: #{e.message}"
      { success: false, error: 'Failed to reactivate subscription' }
    end
  end

  # Process webhook events from Stripe
  def self.process_webhook_event(event)
    case event['type']
    when 'customer.subscription.created'
      handle_subscription_created(event['data']['object'])
    when 'customer.subscription.updated'
      handle_subscription_updated(event['data']['object'])
    when 'customer.subscription.deleted'
      handle_subscription_deleted(event['data']['object'])
    when 'invoice.payment_succeeded'
      handle_payment_succeeded(event['data']['object'])
    when 'invoice.payment_failed'
      handle_payment_failed(event['data']['object'])
    else
      Rails.logger.info "Unhandled subscription event type: #{event['type']}"
    end
  end

  # Check and enforce subscription limits
  def self.check_feature_access(service_provider, feature)
    subscription = service_provider.current_subscription
    return false unless subscription&.active?
    
    case feature
    when 'unlimited_services'
      subscription.plan_name.in?(['premium', 'enterprise'])
    when 'analytics'
      subscription.plan_name.in?(['premium', 'enterprise'])
    when 'priority_listing'
      subscription.plan_name.in?(['premium', 'enterprise'])
    when 'custom_branding'
      subscription.plan_name == 'enterprise'
    when 'basic_listing'
      true # All active subscriptions have basic listing
    else
      false
    end
  end

  # Get service limits based on subscription
  def self.get_service_limit(service_provider)
    subscription = service_provider.current_subscription
    return 0 unless subscription&.active?
    
    case subscription.plan_name
    when 'basic'
      5
    when 'premium', 'enterprise'
      Float::INFINITY
    else
      0
    end
  end

  private

  def valid_plan?
    plan_name.present? && Subscription::PLANS.key?(plan_name)
  end

  def find_or_create_stripe_customer
    if service_provider.stripe_customer_id.present?
      begin
        return Stripe::Customer.retrieve(service_provider.stripe_customer_id)
      rescue Stripe::InvalidRequestError
        # Customer doesn't exist, create new one
      end
    end
    
    # Create new Stripe customer
    stripe_customer = Stripe::Customer.create(
      email: service_provider.email,
      name: service_provider.business_name,
      metadata: {
        service_provider_id: service_provider.id
      }
    )
    
    service_provider.update!(stripe_customer_id: stripe_customer.id)
    stripe_customer
  end

  def calculate_price_amount(base_price, cycle = nil)
    cycle ||= billing_cycle
    cycle == 'yearly' ? base_price * 10 : base_price # 2 months free for yearly
  end

  def plan_features_description(plan = nil)
    plan ||= plan_name
    features = Subscription::PLANS[plan][:features]
    "Features: #{features.join(', ')}"
  end

  # Webhook handlers
  def self.handle_subscription_created(stripe_subscription)
    service_provider_id = stripe_subscription['metadata']['service_provider_id']
    service_provider = ServiceProvider.find_by(id: service_provider_id)
    return unless service_provider

    subscription = service_provider.subscriptions.find_by(stripe_subscription_id: stripe_subscription['id'])
    return unless subscription

    subscription.update!(status: 'active')
    Rails.logger.info "Subscription activated for service provider #{service_provider_id}"
  end

  def self.handle_subscription_updated(stripe_subscription)
    subscription = Subscription.find_by(stripe_subscription_id: stripe_subscription['id'])
    return unless subscription

    # Update subscription status based on Stripe status
    new_status = case stripe_subscription['status']
                when 'active'
                  'active'
                when 'canceled'
                  'cancelled'
                when 'past_due'
                  'past_due'
                else
                  'inactive'
                end

    subscription.update!(status: new_status)
    Rails.logger.info "Subscription updated for ID #{subscription.id}: #{new_status}"
  end

  def self.handle_subscription_deleted(stripe_subscription)
    subscription = Subscription.find_by(stripe_subscription_id: stripe_subscription['id'])
    return unless subscription

    subscription.update!(status: 'cancelled', expires_at: Time.current)
    Rails.logger.info "Subscription cancelled for ID #{subscription.id}"
  end

  def self.handle_payment_succeeded(invoice)
    subscription_id = invoice['subscription']
    subscription = Subscription.find_by(stripe_subscription_id: subscription_id)
    return unless subscription

    # Update subscription with successful payment
    subscription.update!(
      status: 'active',
      expires_at: subscription.billing_cycle == 'yearly' ? 1.year.from_now : 1.month.from_now
    )
    
    Rails.logger.info "Payment succeeded for subscription #{subscription.id}"
  end

  def self.handle_payment_failed(invoice)
    subscription_id = invoice['subscription']
    subscription = Subscription.find_by(stripe_subscription_id: subscription_id)
    return unless subscription

    subscription.update!(status: 'past_due')
    Rails.logger.warn "Payment failed for subscription #{subscription.id}"
  end
end