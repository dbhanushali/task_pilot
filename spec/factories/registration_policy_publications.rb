FactoryBot.define do
  factory :registration_policy_publication do
    terms_version { "terms-test-v2" }
    terms_text { "Fixture terms. Never publish. #{Faker::Lorem.sentence(word_count: 12)}" }
    privacy_version { "privacy-test-v3" }
    privacy_text { "Fixture privacy notice. Never publish. #{Faker::Lorem.sentence(word_count: 12)}" }
    approved_at { 1.day.ago }
    current { true }

    trait :previous do
      terms_version { "terms-test-v1" }
      privacy_version { "privacy-test-v2" }
      approved_at { 1.month.ago }
      current { false }
    end
  end
end
