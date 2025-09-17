FactoryBot.define do
  factory :chat_message do
    user { nil }
    booking { nil }
    service_provider { nil }
    message { "MyText" }
    sender_type { "MyString" }
    read_at { "2025-09-12 22:22:30" }
    admin_monitored { false }
    admin_flagged { false }
    admin_notes { "MyText" }
  end
end
