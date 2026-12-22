RSpec.describe "Password reset audit branches", type: :request do
  it "handles a reset request for an unknown email" do
    post "/users/password", params: { user: { email: "missing-password-reset@example.test" } }

    expect(response).to have_http_status(:ok).or have_http_status(:found).or have_http_status(:unprocessable_content)
  end

  it "handles a password reset with an invalid token" do
    patch "/users/password", params: { user: { reset_password_token: "invalid", password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" } }

    expect(response).to have_http_status(:ok).or have_http_status(:found).or have_http_status(:unprocessable_content)
  end
end
