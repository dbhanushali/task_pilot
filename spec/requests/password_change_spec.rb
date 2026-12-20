RSpec.describe "Password change", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+change@example.test" }
  let!(:user) do
    User.create!(name: "Asha", email: email, password: password, confirmed_at: Time.current)
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "requires authentication" do
    get "/account/password/edit"
    expect(response).to redirect_to("/login")
  end

  it "renders the change password form" do
    sign_in
    get "/account/password/edit"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Change your password")
  end

  it "changes the password with the correct current password" do
    sign_in
    patch "/account/password", params: { user: { current_password: password, password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" } }
    expect(response).to redirect_to("/dashboard")
    expect(user.reload.valid_password?("new synthetic passphrase")).to be(true)
  end

  it "rejects an incorrect current password" do
    sign_in
    patch "/account/password", params: { user: { current_password: "wrong", password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Current password is incorrect")
  end

  it "rejects a compromised password" do
    sign_in
    patch "/account/password", params: { user: { current_password: password, password: "password", password_confirmation: "password" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("too common or compromised")
  end

  it "rejects a mismatched confirmation" do
    sign_in
    patch "/account/password", params: { user: { current_password: password, password: "new synthetic passphrase", password_confirmation: "different" } }
    expect(response).to have_http_status(:unprocessable_content)
  end
end
