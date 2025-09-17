class AddStripeCustomerIdToServiceProviders < ActiveRecord::Migration[7.2]
  def change
    add_column :service_providers, :stripe_customer_id, :string
  end
end
