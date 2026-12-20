RSpec.describe "Authorization JSON API", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    Role.ensure_defaults!
  end

  def sign_in(email)
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "returns current user permissions" do
    user = User.create!(name: "User", email: "user@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)
    get "/api/v1/me"
    expect(response).to have_http_status(:ok)
    body = JSON.parse(response.body)
    expect(body["user"]["roles"]).to include("user")
    expect(body["user"]["permissions"]).to include("dashboard:read")
  end

  it "denies admin endpoint to regular users" do
    user = User.create!(name: "User", email: "user2@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)
    get "/api/v1/admin"
    expect(response).to have_http_status(:forbidden)
  end

  it "allows admin endpoint to admins" do
    admin = User.create!(name: "Admin", email: "admin@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin") unless admin.has_role?("admin")
    sign_in(admin.email)
    get "/api/v1/admin"
    expect(response).to have_http_status(:ok)
  end

  it "lists roles for readers" do
    admin = User.create!(name: "Admin", email: "admin3@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin") unless admin.has_role?("admin")
    sign_in(admin.email)
    get "/api/v1/roles"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["roles"]).to be_an(Array)
  end

  it "creates roles for super admins" do
    super_admin = User.create!(name: "Super", email: "super@example.test", password: password, confirmed_at: Time.current)
    Role.ensure_defaults!
    super_admin.roles << Role.find_by(name: "super_admin")
    Permission.find_or_create_by!(name: "roles:create", resource: "roles", action: "create")
    Role.find_by(name: "super_admin").grant(Permission.find_by(name: "roles:create"))
    sign_in(super_admin.email)
    post "/api/v1/roles", params: { role: { name: "editor", description: "Editor", permissions: [] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
  end
end
