RSpec.describe "Registration readiness", type: :request do
  let!(:publication) { create(:registration_policy_publication) }
  let(:settings) { Rails.configuration.x.registration }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:email) { "recipient@example.test" }
  let(:password) { "synthetic readiness phrase" }
  let(:fields) do
    { name: "Test Person", organization_name: "Test Workspace", email: email, password: password,
      password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
  end

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    allow(settings).to receive(:origin).and_return("https://accounts.example.test")
    allow(settings).to receive(:from).and_return("registration@example.test")
  end

  def submit
    post "/api/v1/registrations", params: fields, as: :json, headers: { "If-Match" => publication.revision }
  end

  it "reports the same outage even when the recipient has reached the private resend limit" do
    allow(RegistrationMailer).to receive(:perform_deliveries).and_return(false)
    allow(Registration::AbuseLimit).to receive(:resend_recipient).and_return(60)
    post "/api/v1/registrations/resend", params: { email: email }, as: :json
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("delivery_unavailable")
  end

  it "hides the form and rejects native signup and resend when mail is disabled", :aggregate_failures do
    allow(RegistrationMailer).to receive(:perform_deliveries).and_return(false)
    get "/register"
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include("<form")
    post "/register", params: fields.merge(terms_accepted: "1", privacy_acknowledged: "1",
      policy_revision: publication.revision)
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include(password)
    post "/register/resend", params: { email: email }
    expect(response).to have_http_status(:service_unavailable)
    expect(User.count).to eq(0)
  end

  it "refuses direct and HTTP signup before any writes when the origin is missing" do
    allow(settings).to receive(:origin).and_return(nil)
    expect(Registration::Signup.call(fields, revision: publication.revision).status).to eq(:delivery_unavailable)
    submit
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("delivery_unavailable")
    expect([ User, Membership, Organization, RegistrationPolicyAcceptance, RegistrationDelivery ].map(&:count)).to eq([ 0 ] * 5)
  end

  it "rejects missing and invalid senders and disabled delivery without exposing configuration" do
    [ nil, "private invalid sender" ].each do |sender|
      allow(settings).to receive(:from).and_return(sender)
      submit
      expect(response).to have_http_status(:service_unavailable)
      expect(response.body).not_to include("private invalid sender")
    end
    allow(settings).to receive(:from).and_return("registration@example.test")
    allow(RegistrationMailer).to receive(:perform_deliveries).and_return(false)
    submit
    expect(response).to have_http_status(:service_unavailable)
    expect(User.count).to eq(0)
  end

  it "preserves existing codes during an outage and allows mailbox cancellation without a password" do
    submit
    expect(response).to have_http_status(:accepted)
    RegistrationDeliveryJob.perform_now
    message = ActionMailer::Base.deliveries.sole
    expect(message.to).to eq([ email ])
    code = message.body.decoded[%r{https://accounts.example.test/register/verify#cancel=(\S+)}, 1]
    expect(code).to be_present
    original = RegistrationDelivery.sole
    original.update!(created_at: 2.minutes.ago)
    allow(settings).to receive(:origin).and_return("http://accounts.example.test")
    post "/api/v1/registrations/resend", params: { email: email }, as: :json
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("delivery_unavailable")
    expect(RegistrationDelivery.sole.reload.revoked_at).to be_nil
    post "/api/v1/registrations/cancellation", params: { token: code }, as: :json
    expect(response).to have_http_status(:accepted)
    expect(User.sole.password_digest).to be_nil
    expect(original.reload.revoked_at).to be_present
  end

  it "leaves pending work unclaimed until the configuration is repaired" do
    delivery = create(:registration_delivery)
    allow(settings).to receive(:from).and_return(nil)
    allow(Rails.logger).to receive(:error).and_call_original
    expect { RegistrationDeliveryJob.perform_now }.not_to change { delivery.reload.attributes }
    expect(Rails.logger).to have_received(:error).with(/sender/)
    allow(settings).to receive(:from).and_return("registration@example.test")
    RegistrationDeliveryJob.perform_now
    expect(delivery.reload.delivered_at).to be_present
  end
end
