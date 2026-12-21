RSpec.describe "Account management", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in(email)
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "requires authentication" do
    get "/account"
    expect(response).to redirect_to("/login")
  end

  context "as an admin" do
    let!(:admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Admin", email: "admin-account@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "admin")
      user
    end

    before { sign_in(admin.email) }

    it "shows the account" do
      get "/account"
      expect(response).to have_http_status(:ok)
    end

    it "deactivates the account" do
      post "/account/deactivate"
      expect(response).to redirect_to("/account")
      expect(admin.reload.deactivated?).to be(true)
    end

    it "rejects deactivation for a non-admin" do
      Role.ensure_defaults!
      plain = User.create!(name: "Plain", email: "plain-account@example.test", password: password, confirmed_at: Time.current)
      sign_in(plain.email)
      post "/account/deactivate"
      expect(response).to redirect_to("/dashboard")
    end

    it "reactivates a deactivated account" do
      admin.deactivate!
      sign_in(admin.email)
      post "/account/reactivate"
      expect(response).to redirect_to("/account")
      expect(admin.reload.deactivated?).to be(false)
    end

    it "rejects reactivation when the account is not deactivated" do
      post "/account/reactivate"
      expect(response).to redirect_to("/account")
    end

    it "requests deletion with the correct password" do
      post "/account/request_deletion", params: { password: password, reason: "done" }
      expect(response).to redirect_to("/account")
      expect(admin.reload.deletion_requested?).to be(true)
    end

    it "rejects deletion request with the wrong password" do
      post "/account/request_deletion", params: { password: "wrong", reason: "done" }
      expect(response).to redirect_to("/account")
    end

    it "confirms deletion with the correct password" do
      admin.request_deletion!(password: password)
      post "/account/confirm_deletion", params: { password: password }
      expect(response).to redirect_to("/account")
      expect(admin.reload.deletion_confirmed_at).to be_present
    end

    it "rejects deletion confirmation with the wrong password" do
      admin.request_deletion!(password: password)
      post "/account/confirm_deletion", params: { password: "wrong" }
      expect(response).to redirect_to("/account")
    end
  end

  context "as a super admin" do
    let!(:super_admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Super", email: "super-account@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "super_admin")
      user
    end

    before { sign_in(super_admin.email) }

    it "cancels a requested deletion" do
      super_admin.request_deletion!(password: password)
      post "/account/cancel_deletion"
      expect(response).to redirect_to("/account")
      expect(super_admin.reload.deletion_cancelled_at).to be_present
    end

    it "rejects cancellation when deletion is not requested" do
      post "/account/cancel_deletion"
      expect(response).to redirect_to("/account")
    end
  end

  context "cancel deletion authorization" do
    let!(:admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Admin2", email: "admin2-account@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "admin")
      user
    end

    before { sign_in(admin.email) }

    it "rejects cancellation for a non-super-admin" do
      post "/account/cancel_deletion"
      expect(response).to redirect_to("/dashboard")
    end
  end
end
