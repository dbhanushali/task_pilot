# Bootstrap only a new development catalog. Never replace or reactivate a publication.
if Rails.env.development? && ActiveRecord::Base.connection_pool.internal_metadata[:environment] == "development" &&
    RegistrationPolicyPublication.none?
  RegistrationPolicyPublication.create!(
    terms_version: "development-terms-v1",
    terms_text: "Development only. These sample terms are for local registration testing with synthetic accounts.",
    privacy_version: "development-privacy-v1",
    privacy_text: "Development only. This sample notice is for local testing. Do not enter real personal information.",
    approved_at: Time.current,
    current: true
  )
end
