namespace :whatsapp do
  desc "Send booking reminders via WhatsApp"
  task send_reminders: :environment do
    puts "Starting WhatsApp booking reminder task..."
    
    # Find bookings that need reminders (24 hours before scheduled time)
    reminder_time = 24.hours.from_now
    
    bookings_for_reminder = Booking.includes(:user, :service, :service_provider)
                                  .where(status: ['allocated', 'confirmed'])
                                  .where(scheduled_at: (reminder_time - 1.hour)..(reminder_time + 1.hour))
                                  .where('whatsapp_phone IS NOT NULL')
    
    puts "Found #{bookings_for_reminder.count} bookings for reminder..."
    
    bookings_for_reminder.find_each do |booking|
      begin
        # Check if reminder already sent
        unless booking.reminder_sent?
          WhatsappNotificationJob.perform_later(booking.id, 'booking_reminder')
          
          # Mark reminder as sent (you'd add this field to bookings table)
          # booking.update_column(:reminder_sent, true)
          
          puts "Queued reminder for booking ##{booking.booking_reference}"
        else
          puts "Reminder already sent for booking ##{booking.booking_reference}"
        end
      rescue => e
        puts "Error queuing reminder for booking ##{booking.id}: #{e.message}"
      end
    end
    
    puts "WhatsApp reminder task completed."
  end

  desc "Send welcome messages to new WhatsApp users"
  task send_welcome_messages: :environment do
    puts "Starting WhatsApp welcome message task..."
    
    # Find users created in the last hour via WhatsApp
    new_whatsapp_users = User.where(
      created_at: 1.hour.ago..Time.current,
      phone: User.where.not(phone: nil)
    ).where("email LIKE '%@beautymarketplace.temp'")
    
    puts "Found #{new_whatsapp_users.count} new WhatsApp users..."
    
    new_whatsapp_users.find_each do |user|
      begin
        WhatsappNotificationJob.perform_later(nil, 'welcome_message', user.phone, user.name)
        puts "Queued welcome message for user #{user.name} (#{user.phone})"
      rescue => e
        puts "Error queuing welcome message for user #{user.id}: #{e.message}"
      end
    end
    
    puts "WhatsApp welcome message task completed."
  end

  desc "Process pending WhatsApp webhooks"
  task process_webhooks: :environment do
    puts "Starting WhatsApp webhook processing task..."
    
    # This would process any queued webhook data that failed to process initially
    # For now, it's a placeholder for webhook retry logic
    
    puts "WhatsApp webhook processing completed."
  end

  desc "Clean up old WhatsApp conversations"
  task cleanup_conversations: :environment do
    puts "Starting WhatsApp conversation cleanup..."
    
    # Close conversations that have been inactive for more than 7 days
    inactive_conversations = WhatsappConversation.where(
      status: 'active',
      last_message_at: ...7.days.ago
    )
    
    puts "Found #{inactive_conversations.count} inactive conversations to close..."
    
    inactive_conversations.update_all(
      status: 'closed',
      closed_at: Time.current
    )
    
    puts "Closed #{inactive_conversations.count} inactive conversations."
    
    # Delete very old closed conversations (optional - for data retention)
    old_conversations = WhatsappConversation.where(
      status: 'closed',
      closed_at: ...90.days.ago
    )
    
    puts "Found #{old_conversations.count} old conversations to archive..."
    
    # Instead of deleting, you might want to archive to a separate table
    # old_conversations.destroy_all
    
    puts "WhatsApp conversation cleanup completed."
  end

  desc "Send test WhatsApp message"
  task :test_message, [:phone, :message] => :environment do |t, args|
    phone = args[:phone]
    message = args[:message] || "Test message from Beauty Marketplace"
    
    if phone.blank?
      puts "Usage: rake whatsapp:test_message[+1234567890,'Your test message']"
      exit 1
    end
    
    puts "Sending test message to #{phone}..."
    
    begin
      whatsapp_service = WhatsappService.new
      response = whatsapp_service.send_message(phone, message)
      
      if response.success?
        puts "✅ Test message sent successfully!"
        puts "Response: #{response.body}"
      else
        puts "❌ Failed to send test message"
        puts "Error: #{response.body}"
      end
    rescue => e
      puts "❌ Error sending test message: #{e.message}"
      puts e.backtrace.join("\n")
    end
  end

  desc "Verify WhatsApp webhook configuration"
  task verify_webhook: :environment do
    puts "Verifying WhatsApp webhook configuration..."
    
    whatsapp_service = WhatsappService.new
    
    # Check if required environment variables are set
    required_vars = [
      'WHATSAPP_PHONE_NUMBER_ID',
      'WHATSAPP_ACCESS_TOKEN',
      'WHATSAPP_APP_SECRET',
      'WHATSAPP_WEBHOOK_VERIFY_TOKEN'
    ]
    
    missing_vars = required_vars.select { |var| ENV[var].blank? }
    
    if missing_vars.any?
      puts "❌ Missing required environment variables:"
      missing_vars.each { |var| puts "  - #{var}" }
      exit 1
    end
    
    puts "✅ All required environment variables are set"
    
    # Test webhook verification
    test_token = ENV['WHATSAPP_WEBHOOK_VERIFY_TOKEN']
    verification = whatsapp_service.verify_webhook('subscribe', test_token, 'test_challenge')
    
    if verification == 'test_challenge'
      puts "✅ Webhook verification working correctly"
    else
      puts "❌ Webhook verification failed"
    end
    
    puts "WhatsApp webhook verification completed."
  end

  desc "Show WhatsApp integration status"
  task status: :environment do
    puts "\n" + "=" * 50
    puts "WhatsApp Integration Status"
    puts "=" * 50
    
    # Configuration status
    puts "\n📋 Configuration:"
    puts "  Phone Number ID: #{ENV['WHATSAPP_PHONE_NUMBER_ID'].present? ? '✅ Set' : '❌ Missing'}"
    puts "  Access Token: #{ENV['WHATSAPP_ACCESS_TOKEN'].present? ? '✅ Set' : '❌ Missing'}"
    puts "  App Secret: #{ENV['WHATSAPP_APP_SECRET'].present? ? '✅ Set' : '❌ Missing'}"
    puts "  Webhook Token: #{ENV['WHATSAPP_WEBHOOK_VERIFY_TOKEN'].present? ? '✅ Set' : '❌ Missing'}"
    puts "  Business Phone: #{ENV['WHATSAPP_BUSINESS_PHONE'] || 'Not set'}"
    
    # Database statistics
    puts "\n📊 Statistics:"
    puts "  Total Conversations: #{WhatsappConversation.count}"
    puts "  Active Conversations: #{WhatsappConversation.where(status: 'active').count}"
    puts "  Total WhatsApp Bookings: #{Booking.where(created_via: 'whatsapp').count}"
    puts "  Chat Messages: #{ChatMessage.count}"
    
    # Recent activity
    puts "\n🕐 Recent Activity:"
    recent_conversations = WhatsappConversation.where(created_at: 24.hours.ago..Time.current).count
    recent_bookings = Booking.where(created_via: 'whatsapp', created_at: 24.hours.ago..Time.current).count
    
    puts "  New conversations (24h): #{recent_conversations}"
    puts "  New WhatsApp bookings (24h): #{recent_bookings}"
    
    puts "\n" + "=" * 50 + "\n"
  end
end

# Schedule these tasks with cron or a job scheduler
# Example crontab entries:
# 
# # Send booking reminders every hour
# 0 * * * * cd /path/to/app && bundle exec rake whatsapp:send_reminders
# 
# # Send welcome messages every 30 minutes
# */30 * * * * cd /path/to/app && bundle exec rake whatsapp:send_welcome_messages
# 
# # Clean up old conversations daily at 2 AM
# 0 2 * * * cd /path/to/app && bundle exec rake whatsapp:cleanup_conversations