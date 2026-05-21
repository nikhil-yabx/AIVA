FactoryBot.define do
  factory :conversation do
    association :lms_tenant
    lms_user_id { Faker::Alphanumeric.alphanumeric(number: 12) }
    mode        { "chat" }
    status      { "in_progress" }
    built_json  { {} }

    trait :upload_mode do
      mode { "upload" }
    end

    trait :submitted do
      status { "submitted" }
    end

    trait :with_retention do
      association :lms_tenant, factory: :lms_tenant,
        retention_conversations_days: 30
    end
  end
end
