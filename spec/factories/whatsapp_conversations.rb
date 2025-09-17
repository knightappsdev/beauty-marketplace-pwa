FactoryBot.define do
  factory :whatsapp_conversation do
    booking { nil }
    user { nil }
    service_provider { nil }
    whatsapp_phone { "MyString" }
    conversation_id { "MyString" }
    status { "MyString" }
    last_message_at { "2025-09-12 22:22:53" }
    webhook_data { "MyText" }
  end
end
