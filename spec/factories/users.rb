FactoryBot.define do
  factory :user do
    name { Faker::Name.name }
    sequence(:email) { |n| "user-#{n}-#{Faker::Alphanumeric.alphanumeric(number: 8)}@example.test" }

    trait :pending do
      registration_pending { true }
    end

    trait :verified do
      email_verified_at { Time.current }
    end
  end
end
