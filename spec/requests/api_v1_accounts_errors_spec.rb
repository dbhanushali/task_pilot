RSpec.describe "Account management API errors", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in(email)
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  context "as a plain user" do
    let!(:plain) do
      User.create!(name: "Plain", email: "plain-api-accounts@example.test", password: password, confirmed_at: Time.current)
    end

    before { sign_in(plain.email) }

    it "forbids deactivation" do
      post "/api/v1/account/deactivate", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:forbidden)
    end

    it "forbids cancellation" do
      post "/api/v1/account/cancel_deletion", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:forbidden)
    end
  end

  context "as an admin" do
    let!(:admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Admin", email: "admin-api-errors@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "admin")
      user
    end

    before { sign_in(admin.email) }

    it "rejects reactivation when not deactivated" do
      post "/api/v1/account/reactivate", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects deletion request with the wrong password" do
      post "/api/v1/account/request_deletion", params: { password: "wrong" }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "reads deletion params from the account key" do
      post "/api/v1/account/request_deletion", params: { account: { password: password, reason: "done" } }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:ok)
    end

    it "rejects confirmation with the wrong password" do
      admin.request_deletion!(password: password)
      post "/api/v1/account/confirm_deletion", params: { password: "wrong" }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  context "as a super admin" do
    let!(:super_admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Super", email: "super-api-errors@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "super_admin")
      user
    end

    before { sign_in(super_admin.email) }

    it "rejects cancellation when deletion is not requested" do
      post "/api/v1/account/cancel_deletion", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
