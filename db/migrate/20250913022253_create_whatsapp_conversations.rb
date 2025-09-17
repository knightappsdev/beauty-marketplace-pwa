class CreateWhatsappConversations < ActiveRecord::Migration[7.2]
  def change
    create_table :whatsapp_conversations do |t|
      t.references :booking, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :service_provider, null: false, foreign_key: true
      t.string :whatsapp_phone
      t.string :conversation_id
      t.string :status
      t.datetime :last_message_at
      t.text :webhook_data

      t.timestamps
    end
  end
end
