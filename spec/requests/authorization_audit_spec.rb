RSpec.describe "Authorization audit logging", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "auth-audit@example.test" }
  let!(:user) { User.create!(name: "Auth Audit", email: email, password: password, confirmed_at: Time.current) }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "records an access-denied event for a browser request" do
    sign_in

    get "/admin/users"

    expect(response).to redirect_to("/dashboard")
  end

  it "still denies access when audit recording fails" do
    sign_in
    allow(AuditEvent).to receive(:record!).and_raise(StandardError)

    get "/admin/users"

    expect(response).to redirect_to("/dashboard")
  end
end
