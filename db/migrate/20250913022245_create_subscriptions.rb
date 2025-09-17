class CreateSubscriptions < ActiveRecord::Migration[7.2]
  def change
    create_table :subscriptions do |t|
      t.references :service_provider, null: false, foreign_key: true
      t.string :plan_name
      t.decimal :price
      t.string :billing_cycle
      t.string :status
      t.datetime :starts_at
      t.datetime :expires_at
      t.string :stripe_subscription_id
      t.string :payment_method
      t.boolean :auto_renew

      t.timestamps
    end
  end
end
