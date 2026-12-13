RSpec.describe "Registration policy evidence at verification", type: :request do
  fixtures :registration_policy_publications

  let(:publication) { registration_policy_publications(:current) }
  let(:email) { "policy-activation@example.test" }
  let(:password) { "synthetic activation phrase" }
  let(:headers) { { "CONTENT_TYPE" => "application/json" } }

  before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

  def signup
    attributes = { name: "Activation Test", organization_name: "Policy Lab", email: email,
      password: password, password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
    post "/api/v1/registrations", params: attributes.to_json, headers: headers.merge("HTTP_IF_MATCH" => publication.revision)
    expect(response).to have_http_status(:accepted)
    RegistrationDelivery.sole
  end

  def confirm(delivery)
    post "/api/v1/registrations/verification",
      params: { token: Registration::Token.for(delivery, :verify), password: password }.to_json, headers: headers
  end

  it "blocks activation after the accepted policy is withdrawn" do
    delivery = signup
    publication.update!(withdrawn_at: Time.current, current: false)
    registration_policy_publications(:previous).update!(current: true)

    expect { confirm(delivery) }.not_to change(RegistrationDelivery, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(JSON.parse(response.body).dig("error", "code")).to eq("verification_failed")
    expect(delivery.user.reload).to be_registration_pending
    expect(delivery.reload.revoked_at).to be_nil
  end

  it "keeps valid evidence when a new set is published and the old set remains approved" do
    delivery = signup
    publication.update!(current: false)
    registration_policy_publications(:previous).update!(current: true)

    confirm(delivery)
    expect(response).to have_http_status(:ok)
    expect(delivery.user.reload).not_to be_registration_pending
  end

  it "rejects a pending user without both pieces of trustworthy evidence" do
    user = User.create!(name: "Incomplete user", email: email, registration_pending: true,
      password_digest: BCrypt::Password.create(password))
    RegistrationPolicyAcceptance.create!(user: user, kind: "terms", registration_policy_publication: publication,
      document_version: publication.terms_version, accepted_at: Time.current)
    delivery = RegistrationDelivery.issue!(user: user, kind: "verification")

    expect { confirm(delivery) }.not_to change(RegistrationDelivery, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(user.reload).to be_registration_pending
  end

  it "rejects mismatched evidence versions even if both kinds were recorded" do
    delivery = signup
    RegistrationPolicyAcceptance.where(user: delivery.user, kind: "privacy").update_all(document_version: "other-version")

    confirm(delivery)
    expect(response).to have_http_status(:unprocessable_content)
    expect(delivery.user.reload).to be_registration_pending
  end
end
