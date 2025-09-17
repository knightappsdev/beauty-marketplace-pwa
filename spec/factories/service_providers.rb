FactoryBot.define do
  factory :service_provider do
    user { nil }
    business_name { "MyString" }
    description { "MyText" }
    phone { "MyString" }
    address { "MyText" }
    city { "MyString" }
    state { "MyString" }
    postal_code { "MyString" }
    country { "MyString" }
    latitude { "9.99" }
    longitude { "9.99" }
    active { false }
    subscription_type { "MyString" }
    subscription_expires_at { "2025-09-12 22:21:58" }
    minimum_charge { "9.99" }
    rating { "9.99" }
    total_reviews { 1 }
    profile_image { "MyString" }
    business_hours { "MyText" }
    specialties { "MyText" }
  end
end
