RSpec.describe "Admin users", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in(email)
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  context "as a super admin" do
    let!(:super_admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Super", email: "super-admin-users@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "super_admin")
      user
    end
    let!(:target) { User.create!(name: "Target", email: "target-admin-users@example.test", password: password, confirmed_at: Time.current) }

    before { sign_in(super_admin.email) }

    it "lists users" do
      get "/admin/users"
      expect(response).to have_http_status(:ok)
    end

    it "deactivates a user" do
      post "/admin/users/#{target.id}/deactivate"
      expect(response).to redirect_to("/admin/users")
      expect(target.reload.deactivated?).to be(true)
    end

    it "returns not found when deactivating a missing user" do
      post "/admin/users/999999/deactivate"
      expect(response).to redirect_to("/admin/users")
    end

    it "reactivates a deactivated user" do
      target.deactivate!
      post "/admin/users/#{target.id}/reactivate"
      expect(response).to redirect_to("/admin/users")
      expect(target.reload.deactivated?).to be(false)
    end

    it "rejects reactivation when the user is not deactivated" do
      post "/admin/users/#{target.id}/reactivate"
      expect(response).to redirect_to("/admin/users")
    end

    it "returns not found when reactivating a missing user" do
      post "/admin/users/999999/reactivate"
      expect(response).to redirect_to("/admin/users")
    end

    it "cancels a requested deletion" do
      target.request_deletion!(password: password)
      post "/admin/users/#{target.id}/cancel_deletion"
      expect(response).to redirect_to("/admin/users")
      expect(target.reload.deletion_cancelled_at).to be_present
    end

    it "returns not found when cancelling deletion for a missing user" do
      post "/admin/users/999999/cancel_deletion"
      expect(response).to redirect_to("/admin/users")
    end

    it "suspends a user" do
      post "/admin/users/#{target.id}/suspend", params: { reason: "abuse" }
      expect(response).to redirect_to("/admin/users")
      expect(target.reload.suspended?).to be(true)
    end

    it "returns not found when suspending a missing user" do
      post "/admin/users/999999/suspend"
      expect(response).to redirect_to("/admin/users")
    end

    it "restores a suspended user" do
      target.suspend!(by: super_admin)
      post "/admin/users/#{target.id}/restore"
      expect(response).to redirect_to("/admin/users")
      expect(target.reload.suspended?).to be(false)
    end

    it "returns not found when restoring a missing user" do
      post "/admin/users/999999/restore"
      expect(response).to redirect_to("/admin/users")
    end

    it "purges a confirmed deletion" do
      target.request_deletion!(password: password)
      target.confirm_deletion!(password: password)
      post "/admin/users/#{target.id}/purge"
      expect(response).to redirect_to("/admin/users")
      expect(User.exists?(target.id)).to be(false)
    end

    it "returns not found when purging a missing user" do
      post "/admin/users/999999/purge"
      expect(response).to redirect_to("/admin/users")
    end

    it "rejects cancellation when deletion is not requested" do
      post "/admin/users/#{target.id}/cancel_deletion"
      expect(response).to redirect_to("/admin/users")
    end

    it "rejects restore when the user is not suspended" do
      post "/admin/users/#{target.id}/restore"
      expect(response).to redirect_to("/admin/users")
    end

    it "rejects purge when deletion is not confirmed" do
      post "/admin/users/#{target.id}/purge"
      expect(response).to redirect_to("/admin/users")
    end
  end

  context "as an admin" do
    let!(:admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Admin", email: "admin-admin-users@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "admin")
      user
    end
    let!(:target) { User.create!(name: "Target2", email: "target2-admin-users@example.test", password: password, confirmed_at: Time.current) }

    before { sign_in(admin.email) }

    it "lists users scoped to the admin" do
      get "/admin/users"
      expect(response).to have_http_status(:ok)
    end

    it "rejects suspension for a non-super-admin" do
      post "/admin/users/#{target.id}/suspend"
      expect(response).to redirect_to("/dashboard")
    end

    it "rejects restore for a non-super-admin" do
      post "/admin/users/#{target.id}/restore"
      expect(response).to redirect_to("/dashboard")
    end

    it "rejects purge for a non-super-admin" do
      post "/admin/users/#{target.id}/purge"
      expect(response).to redirect_to("/dashboard")
    end

    it "rejects cancel deletion for a non-super-admin" do
      post "/admin/users/#{target.id}/cancel_deletion"
      expect(response).to redirect_to("/dashboard")
    end

    it "deactivates a user in the same organization" do
      org = create(:organization)
      create(:membership, :owner, user: admin, organization: org)
      same_org_target = User.create!(name: "Same Org Target", email: "same-org-target@example.test", password: password, confirmed_at: Time.current)
      create(:membership, user: same_org_target, organization: org)

      post "/admin/users/#{same_org_target.id}/deactivate"
      expect(response).to redirect_to("/admin/users")
      expect(same_org_target.reload.deactivated?).to be(true)
    end

    it "rejects managing a user in another organization" do
      org = create(:organization)
      other_user = create(:user)
      create(:membership, :owner, user: admin, organization: org)
      admin2 = User.create!(name: "Admin2", email: "admin3-admin-users@example.test", password: password, confirmed_at: Time.current)
      Role.ensure_defaults!
      admin2.roles << Role.find_by(name: "admin")
      other_org = create(:organization)
      create(:membership, :owner, user: admin2, organization: other_org)
      target2 = create(:user)
      create(:membership, user: target2, organization: other_org)

      post "/admin/users/#{target2.id}/deactivate"
      expect(response).to redirect_to("/admin/users")
    end
  end

  context "unauthenticated" do
    it "requires admin" do
      get "/admin/users"
      expect(response).to redirect_to("/dashboard")
    end
  end
end
