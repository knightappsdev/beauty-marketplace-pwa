FactoryBot.define do
  factory :review do
    user { nil }
    service_provider { nil }
    booking { nil }
    rating { 1 }
    title { "MyString" }
    comment { "MyText" }
    approved { false }
    admin_notes { "MyText" }
    images { "MyText" }
  end
end
