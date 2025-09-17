class Api::V1::WhatsappController < ApplicationController
  skip_before_action :verify_authenticity_token
  before_action :verify_webhook_signature, only: [:webhook]

  def verify
    # WhatsApp webhook verification
    mode = params['hub.mode']
    token = params['hub.verify_token']
    challenge = params['hub.challenge']

    whatsapp_service = WhatsappService.new
    verification_result = whatsapp_service.verify_webhook(mode, token, challenge)

    if verification_result
      render plain: verification_result, status: :ok
    else
      render plain: 'Forbidden', status: :forbidden
    end
  end

  def webhook
    begin
      webhook_data = params.except(:controller, :action).to_unsafe_h
      
      Rails.logger.info "WhatsApp webhook received: #{webhook_data.to_json}"
      
      whatsapp_service = WhatsappService.new
      whatsapp_service.process_webhook(webhook_data)
      
      render json: { status: 'success' }, status: :ok
    rescue => e
      Rails.logger.error "WhatsApp webhook error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      
      render json: { error: 'Internal server error' }, status: :internal_server_error
    end
  end

  private

  def verify_webhook_signature
    # Verify the webhook signature from Facebook/WhatsApp
    signature = request.headers['X-Hub-Signature-256']
    
    unless signature
      Rails.logger.error "WhatsApp webhook signature missing"
      render json: { error: 'Signature missing' }, status: :unauthorized
      return
    end

    # Get the raw body for signature verification
    body = request.raw_post
    app_secret = Rails.application.credentials.whatsapp[:app_secret] || ENV['WHATSAPP_APP_SECRET']
    
    unless app_secret
      Rails.logger.error "WhatsApp app secret not configured"
      render json: { error: 'Configuration error' }, status: :internal_server_error
      return
    end

    # Calculate the expected signature
    expected_signature = 'sha256=' + OpenSSL::HMAC.hexdigest('sha256', app_secret, body)
    
    unless Rack::Utils.secure_compare(signature, expected_signature)
      Rails.logger.error "WhatsApp webhook signature verification failed"
      render json: { error: 'Invalid signature' }, status: :unauthorized
      return
    end

    Rails.logger.info "WhatsApp webhook signature verified successfully"
  end
end