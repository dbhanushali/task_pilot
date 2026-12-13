FactoryBot.define do
  factory :registration_delivery do
    association :user, :pending
    email { user&.email }
    kind { "verification" }
    nonce { Faker::Number.hexadecimal(digits: 48) }
    available_at { Time.current }
    expires_at { Rails.configuration.x.registration.expiry_seconds.seconds.from_now }

    trait :welcome do
      association :user, :verified
      kind { "welcome" }
      expires_at { 7.days.from_now }
    end
  end
end
