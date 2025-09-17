class Webhooks::StripeController < ApplicationController
  skip_before_action :verify_authenticity_token
  before_action :verify_stripe_signature
  
  def create
    begin
      event = JSON.parse(request.body.read)
      
      # Log the event for debugging
      Rails.logger.info "Received Stripe webhook: #{event['type']}"
      
      # Process the webhook event
      SubscriptionService.process_webhook_event(event)
      
      render json: { status: 'success' }, status: 200
    rescue JSON::ParserError => e
      Rails.logger.error "Invalid JSON in Stripe webhook: #{e.message}"
      render json: { error: 'Invalid JSON' }, status: 400
    rescue => e
      Rails.logger.error "Stripe webhook processing failed: #{e.message}"
      render json: { error: 'Webhook processing failed' }, status: 500
    end
  end
  
  private
  
  def verify_stripe_signature
    payload = request.body.read
    sig_header = request.env['HTTP_STRIPE_SIGNATURE']
    endpoint_secret = Rails.application.credentials.dig(:stripe, :webhook_secret) || 
                     ENV['STRIPE_WEBHOOK_SECRET']
    
    return unless endpoint_secret.present?
    
    begin
      Stripe::Webhook.construct_event(payload, sig_header, endpoint_secret)
    rescue Stripe::SignatureVerificationError => e
      Rails.logger.error "Stripe webhook signature verification failed: #{e.message}"
      render json: { error: 'Invalid signature' }, status: 400
      return false
    end
    
    # Reset the request body for further processing
    request.body.rewind
    true
  end
end