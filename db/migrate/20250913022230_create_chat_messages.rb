class CreateChatMessages < ActiveRecord::Migration[7.2]
  def change
    create_table :chat_messages do |t|
      t.references :user, null: false, foreign_key: true
      t.references :booking, null: false, foreign_key: true
      t.references :service_provider, null: false, foreign_key: true
      t.text :message
      t.string :sender_type
      t.datetime :read_at
      t.boolean :admin_monitored
      t.boolean :admin_flagged
      t.text :admin_notes

      t.timestamps
    end
  end
end
