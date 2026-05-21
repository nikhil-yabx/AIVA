FactoryBot.define do
  factory :message do
    association :conversation
    role    { "user" }
    content { Faker::Lorem.sentence }

    trait :assistant do
      role { "assistant" }
    end

    trait :system do
      role { "system" }
    end
  end
end
