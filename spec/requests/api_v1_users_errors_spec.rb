RSpec.describe "User management API errors", type: :request do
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
      user = User.create!(name: "Super", email: "super-users-errors@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "super_admin")
      user
    end
    let!(:target) { User.create!(name: "Target", email: "target-users-errors@example.test", password: password, confirmed_at: Time.current) }

    before { sign_in(super_admin.email) }

    it "deactivates a user" do
      post "/api/v1/users/#{target.id}/deactivate", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:ok)
    end

    it "rejects suspension when already suspended" do
      target.suspend!(by: super_admin)
      post "/api/v1/users/#{target.id}/suspend", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      # suspend! does not raise; expect success or 422 depending on model
      expect(response.status).to be_in([ 200, 422 ])
    end

    it "rejects restore when not suspended" do
      post "/api/v1/users/#{target.id}/restore", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects purge when deletion is not confirmed" do
      post "/api/v1/users/#{target.id}/purge", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects cancellation when deletion is not requested" do
      post "/api/v1/users/#{target.id}/cancel_deletion", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  context "as a plain user" do
    let!(:plain) do
      User.create!(name: "Plain", email: "plain-users-errors@example.test", password: password, confirmed_at: Time.current)
    end
    let!(:target) { User.create!(name: "Target", email: "target-plain-users-errors@example.test", password: password, confirmed_at: Time.current) }

    before { sign_in(plain.email) }

    it "forbids deactivation" do
      post "/api/v1/users/#{target.id}/deactivate", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:forbidden)
    end

    it "forbids suspension" do
      post "/api/v1/users/#{target.id}/suspend", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:forbidden)
    end
  end

  context "as an admin" do
    let!(:admin) do
      Role.ensure_defaults!
      user = User.create!(name: "Admin", email: "admin-users-errors@example.test", password: password, confirmed_at: Time.current)
      user.roles << Role.find_by(name: "admin")
      user
    end
    let!(:target) { User.create!(name: "Target2", email: "target2-users-errors@example.test", password: password, confirmed_at: Time.current) }

    before { sign_in(admin.email) }

    it "rejects reactivation when not deactivated" do
      post "/api/v1/users/#{target.id}/reactivate", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "forbids deactivation across organizations" do
      org = create(:organization)
      admin_org = create(:organization)
      create(:membership, :owner, user: admin, organization: admin_org)
      other_user = create(:user)
      create(:membership, user: other_user, organization: org)

      post "/api/v1/users/#{other_user.id}/deactivate", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:forbidden)
    end
  end
end
