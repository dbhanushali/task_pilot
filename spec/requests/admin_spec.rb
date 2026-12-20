RSpec.describe "Admin", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "admin@example.test" }
  let!(:identity) do
    User.create!(name: "Admin Pilot", email: email, password: password, confirmed_at: Time.current)
  end

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    Role.ensure_defaults!
    identity.roles << Role.find_by(name: "admin") unless identity.has_role?("admin")
  end

  def sign_in
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "allows admin users" do
    sign_in
    get "/admin"
    expect(response).to have_http_status(:ok)
  end

  it "denies non-admin users" do
    Role.ensure_defaults!
    other_email = "user@example.test"
    User.create!(name: "User", email: other_email, password: password, confirmed_at: Time.current)
    post "/api/v1/sessions", params: { email: other_email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    get "/admin"
    expect(response).to redirect_to(dashboard_path)
  end
end
