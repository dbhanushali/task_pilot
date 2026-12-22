RSpec.describe "Admin audit logs", type: :request do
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
      user = User.create!(name: "Super", email: "super-audit@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "super_admin")
      user
    end

    before { sign_in(super_admin.email) }

    it "renders audit logs" do
      AuditEvent.record!(action: "access_denied", category: "authorization", result: "denied", target_user: super_admin)

      get "/admin/audit_logs"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Audit logs")
      expect(response.body).to include("Audit log retention")
    end

    it "purges expired audit records" do
      AuditEvent.record!(action: "expired", target_user: super_admin, occurred_at: 2.days.ago, retention: 1.day)

      post "/admin/audit_logs/purge_expired"

      expect(response).to redirect_to("/admin/audit_logs")
    end
  end

  context "as an admin scoped to an organization" do
    let!(:organization) { create(:organization) }
    let!(:admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Admin", email: "admin-audit@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "admin")
      create(:membership, :owner, user: user, organization: organization)
      user
    end
    let!(:other_user) { User.create!(name: "Other", email: "other-audit@example.test", password: password, confirmed_at: Time.current) }

    before { sign_in(admin.email) }

    it "renders only scoped audit logs" do
      AuditEvent.record!(action: "in_scope", target_user: admin)
      AuditEvent.record!(action: "out_of_scope", target_user: other_user)

      get "/admin/audit_logs"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("in_scope")
      expect(response.body).not_to include("out_of_scope")
    end

    it "denies expired audit purge to a non-super admin" do
      post "/admin/audit_logs/purge_expired"

      expect(response).to redirect_to("/dashboard")
    end
  end

  context "as a non-admin user" do
    let!(:regular) { User.create!(name: "Regular", email: "regular-audit@example.test", password: password, confirmed_at: Time.current) }

    before { sign_in(regular.email) }

    it "denies access to audit logs" do
      get "/admin/audit_logs"
      expect(response).to redirect_to("/dashboard")
    end

    it "denies expired audit purge" do
      post "/admin/audit_logs/purge_expired"
      expect(response).to redirect_to("/dashboard")
    end
  end

  context "unauthenticated" do
    it "requires admin" do
      get "/admin/audit_logs"
      expect(response).to redirect_to("/login")
    end
  end
end
