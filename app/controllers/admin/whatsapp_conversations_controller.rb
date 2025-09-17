class Admin::WhatsappConversationsController < ApplicationController
  before_action :authenticate_admin!
  before_action :set_conversation, only: [:show, :close, :respond]
  
  def index
    @conversations = WhatsappConversation.includes(:user, :booking, :service_provider)
                                        .order(last_message_at: :desc)
    
    # Filter by status
    if params[:status].present? && params[:status] != 'all'
      @conversations = @conversations.where(status: params[:status])
    end
    
    # Search by phone or customer name
    if params[:search].present?
      search_term = "%#{params[:search].downcase}%"
      @conversations = @conversations.joins(:user)
                                   .where(
                                     "LOWER(whatsapp_conversations.whatsapp_phone) LIKE ? OR LOWER(users.name) LIKE ?",
                                     search_term, search_term
                                   )
    end
    
    @conversations = @conversations.page(params[:page]).per(20)
    
    @conversation_counts = {
      all: WhatsappConversation.count,
      active: WhatsappConversation.where(status: 'active').count,
      paused: WhatsappConversation.where(status: 'paused').count,
      closed: WhatsappConversation.where(status: 'closed').count
    }
  end
  
  def show
    @messages = @conversation.chat_messages
                           .includes(:user)
                           .order(created_at: :asc)
                           .page(params[:page]).per(50)
    
    # Mark conversation as read
    @conversation.mark_as_read! if @conversation.status == 'paused'
  end
  
  def respond
    message_text = params[:message]
    
    if message_text.present?
      # Send message via WhatsApp
      whatsapp_service = WhatsappService.new
      response = whatsapp_service.send_message(@conversation.customer_phone, message_text)
      
      if response.success?
        # Create chat message record
        ChatMessage.create!(
          whatsapp_conversation: @conversation,
          user: current_admin,
          message: message_text,
          sender_type: 'admin',
          message_type: 'text',
          sent_at: Time.current
        )
        
        flash[:notice] = 'Message sent successfully via WhatsApp'
      else
        flash[:alert] = 'Failed to send WhatsApp message'
      end
    else
      flash[:alert] = 'Message cannot be empty'
    end
    
    redirect_to admin_whatsapp_conversation_path(@conversation)
  end
  
  def close
    @conversation.close_conversation!
    flash[:notice] = 'Conversation closed successfully'
    redirect_to admin_whatsapp_conversations_path
  end
  
  def bulk_close
    conversation_ids = params[:conversation_ids] || []
    
    if conversation_ids.any?
      WhatsappConversation.where(id: conversation_ids).update_all(
        status: 'closed',
        closed_at: Time.current
      )
      
      flash[:notice] = "#{conversation_ids.size} conversations closed successfully"
    else
      flash[:alert] = 'No conversations selected'
    end
    
    redirect_to admin_whatsapp_conversations_path
  end
  
  def export
    @conversations = WhatsappConversation.includes(:user, :booking, :chat_messages)
                                        .order(last_message_at: :desc)
    
    respond_to do |format|
      format.csv do
        render csv: @conversations.map(&:to_csv_row),
               filename: "whatsapp_conversations_#{Date.current}.csv"
      end
    end
  end

  private

  def authenticate_admin!
    redirect_to admin_login_path unless current_admin
  end
  
  def current_admin
    # Implement admin authentication logic
    @current_admin ||= Administrator.find_by(id: session[:current_admin_id]) if session[:current_admin_id]
  end

  def set_conversation
    @conversation = WhatsappConversation.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    flash[:alert] = 'Conversation not found'
    redirect_to admin_whatsapp_conversations_path
  end
end