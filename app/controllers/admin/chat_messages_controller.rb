class Admin::ChatMessagesController < Admin::BaseController
  before_action :set_chat_message, only: [:show, :edit, :update, :destroy]

  def index
    @chat_messages = ChatMessage.page(params[:page]).per(10)
  end

  def show
  end

  def new
    @chat_message = ChatMessage.new
  end

  def create
    @chat_message = ChatMessage.new(chat_message_params)

    if @chat_message.save
      redirect_to admin_chat_message_path(@chat_message), notice: 'Chat message was successfully created.'
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @chat_message.update(chat_message_params)
      redirect_to admin_chat_message_path(@chat_message), notice: 'Chat message was successfully updated.'
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @chat_message.destroy
    redirect_to admin_chat_messages_path, notice: 'Chat message was successfully deleted.'
  end

  private

  def set_chat_message
    @chat_message = ChatMessage.find(params[:id])
  end

  def chat_message_params
    params.require(:chat_message).permit(:user_id, :booking_id, :service_provider_id, :message, :sender_type, :read_at, :admin_monitored, :admin_flagged, :admin_notes)
  end
end
