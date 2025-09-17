FactoryBot.define do
  factory :subscription do
    service_provider { nil }
    plan_name { "MyString" }
    price { "9.99" }
    billing_cycle { "MyString" }
    status { "MyString" }
    starts_at { "2025-09-12 22:22:45" }
    expires_at { "2025-09-12 22:22:45" }
    stripe_subscription_id { "MyString" }
    payment_method { "MyString" }
    auto_renew { false }
  end
end
