class CreateServiceProviders < ActiveRecord::Migration[7.2]
  def change
    create_table :service_providers do |t|
      t.references :user, null: false, foreign_key: true
      t.string :business_name
      t.text :description
      t.string :phone
      t.text :address
      t.string :city
      t.string :state
      t.string :postal_code
      t.string :country
      t.decimal :latitude
      t.decimal :longitude
      t.boolean :active
      t.string :subscription_type
      t.datetime :subscription_expires_at
      t.decimal :minimum_charge
      t.decimal :rating
      t.integer :total_reviews
      t.string :profile_image
      t.text :business_hours
      t.text :specialties

      t.timestamps
    end
  end
end
