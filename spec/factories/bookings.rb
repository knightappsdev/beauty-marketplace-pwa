FactoryBot.define do
  factory :booking do
    user { nil }
    service_provider { nil }
    service { nil }
    status { "MyString" }
    scheduled_at { "2025-09-12 22:22:13" }
    whatsapp_phone { "MyString" }
    customer_notes { "MyText" }
    provider_notes { "MyText" }
    total_amount { "9.99" }
    allocated_by_admin { false }
    admin_notes { "MyText" }
    created_via { "MyString" }
    booking_reference { "MyString" }
  end
end
