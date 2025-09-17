class CreateBookings < ActiveRecord::Migration[7.2]
  def change
    create_table :bookings do |t|
      t.references :user, null: false, foreign_key: true
      t.references :service_provider, null: false, foreign_key: true
      t.references :service, null: false, foreign_key: true
      t.string :status
      t.datetime :scheduled_at
      t.string :whatsapp_phone
      t.text :customer_notes
      t.text :provider_notes
      t.decimal :total_amount
      t.boolean :allocated_by_admin
      t.text :admin_notes
      t.string :created_via
      t.string :booking_reference

      t.timestamps
    end
  end
end
