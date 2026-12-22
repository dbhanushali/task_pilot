RSpec.describe "API authorization audit logging", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "api-auth-audit@example.test" }
  let!(:user) { User.create!(name: "API Auth Audit", email: email, password: password, confirmed_at: Time.current) }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "returns a forbidden JSON response for a denied API request" do
    sign_in

    get "/api/v1/admin"

    expect(response).to have_http_status(:forbidden)
  end
end
