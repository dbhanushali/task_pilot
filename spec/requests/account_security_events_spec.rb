RSpec.describe "Account security events", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "security-events@example.test" }
  let!(:user) { User.create!(name: "Security User", email: email, password: password, confirmed_at: Time.current) }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "requires authentication" do
    get "/account/security"
    expect(response).to redirect_to("/login")
  end

  it "renders the signed-in user's security events" do
    sign_in
    AuditEvent.record!(action: "login_succeeded", target_user: user)

    get "/account/security"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Security events")
    expect(response.body).to include("Login history")
    expect(response.body).to include("Security event history")
  end
end
