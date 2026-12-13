FactoryBot.define do
  factory :registration_policy_acceptance do
    user
    association :registration_policy_publication, :previous
    kind { "terms" }
    document_version do
      kind == "privacy" ? registration_policy_publication&.privacy_version : registration_policy_publication&.terms_version
    end
    accepted_at { Time.current }

    trait :privacy do
      kind { "privacy" }
    end
  end
end
