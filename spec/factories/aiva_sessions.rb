FactoryBot.define do
  factory :aiva_session do
    association :lms_tenant
    lms_user_id   { Faker::Alphanumeric.alphanumeric(number: 12) }
    lms_token     { Faker::Alphanumeric.alphanumeric(number: 40) }
    user_metadata { { "sub" => lms_user_id, "email" => Faker::Internet.email } }
    is_admin      { false }
    expires_at    { 8.hours.from_now }

    trait :admin do
      is_admin { true }
    end

    trait :expired do
      expires_at { 1.hour.ago }
    end
  end
end
