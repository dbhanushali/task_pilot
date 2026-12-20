RSpec.describe "Password reset", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+reset@example.test" }
  let!(:user) do
    User.create!(name: "Asha", email: email, password: password, confirmed_at: Time.current)
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  it "renders the forgot password page with private response headers" do
    get "/password/new"

    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(response.headers["X-Robots-Tag"]).to eq("noindex, nofollow")
    expect(response.body).to include("Forgot your password?")
  end

  it "sends reset instructions and redirects to login" do
    ActionMailer::Base.deliveries.clear

    post "/users/password", params: { user: { email: email } }

    expect(response).to have_http_status(:found)
    expect(response).to redirect_to("/login")
    expect(ActionMailer::Base.deliveries.size).to eq(1)
  end

  it "renders the reset password page for a valid token" do
    ActionMailer::Base.deliveries.clear
    post "/users/password", params: { user: { email: email } }
    token = ActionMailer::Base.deliveries.last.body.encoded[/reset_password_token=([^"\s]+)/, 1]

    get "/users/password/edit", params: { reset_password_token: token }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Reset your password")
  end

  it "updates the password and redirects to the dashboard" do
    ActionMailer::Base.deliveries.clear
    post "/users/password", params: { user: { email: email } }
    token = ActionMailer::Base.deliveries.last.body.encoded[/reset_password_token=([^"\s]+)/, 1]
    new_password = "new synthetic passphrase"

    put "/users/password", params: { user: { reset_password_token: token, password: new_password, password_confirmation: new_password } }

    expect(response).to have_http_status(:found)
    expect(response).to redirect_to("/dashboard")
  end
end
