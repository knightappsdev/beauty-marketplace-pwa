FactoryBot.define do
  factory :service do
    service_provider { nil }
    name { "MyString" }
    description { "MyText" }
    category { "MyString" }
    duration { 1 }
    price { "9.99" }
    active { false }
    image { "MyString" }
  end
end
