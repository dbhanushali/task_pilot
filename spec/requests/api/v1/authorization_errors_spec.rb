RSpec.describe "Authorization JSON API errors", type: :request do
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

  it "requires authentication" do
    get "/api/v1/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "reports an expired session" do
    user = User.create!(name: "User", email: "expired@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)
    user.sessions.update_all(token_digest: "0" * 64)
    get "/api/v1/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "denies permissions without access" do
    user = User.create!(name: "User", email: "perm@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)
    get "/api/v1/permissions"
    expect(response).to have_http_status(:forbidden)
  end

  it "ignores unsupported role assignment scope types" do
    admin = User.create!(name: "Admin", email: "scopescope@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    target = User.create!(name: "Target", email: "scopetarget@example.test", password: password, confirmed_at: Time.current)
    sign_in(admin.email)
    post "/api/v1/role_assignments", params: { role_assignment: { user_id: target.id, role_id: Role.find_by(name: "admin").id, scope_type: "User", scope_id: target.id } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:created)
  end

  it "denies role assignment without permission" do
    user = User.create!(name: "User", email: "ra@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)
    post "/api/v1/role_assignments", params: { role_assignment: { user_id: user.id, role_id: Role.find_by(name: "user").id } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:forbidden)
  end

  it "denies role assignment removal without permission" do
    user = User.create!(name: "User", email: "rad@example.test", password: password, confirmed_at: Time.current)
    target = User.create!(name: "Target", email: "radtarget@example.test", password: password, confirmed_at: Time.current)
    assignment = UserRole.create!(user: target, role: Role.find_by(name: "admin"))
    sign_in(user.email)
    delete "/api/v1/role_assignments/#{assignment.id}"
    expect(response).to have_http_status(:forbidden)
  end

  it "returns not found for missing role" do
    admin = User.create!(name: "Admin", email: "nfrole@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    sign_in(admin.email)
    get "/api/v1/roles/999999"
    expect(response).to have_http_status(:not_found)
  end

  it "returns not found for missing user" do
    admin = User.create!(name: "Admin", email: "nfuser@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    sign_in(admin.email)
    get "/api/v1/users/999999"
    expect(response).to have_http_status(:not_found)
  end

  it "returns not found for missing assignment" do
    admin = User.create!(name: "Admin", email: "nfassign@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    sign_in(admin.email)
    delete "/api/v1/role_assignments/999999"
    expect(response).to have_http_status(:not_found)
  end

  it "rejects invalid role creation" do
    super_admin = User.create!(name: "Super", email: "badrole@example.test", password: password, confirmed_at: Time.current)
    super_admin.roles << Role.find_by(name: "super_admin")
    Permission.find_or_create_by!(name: "roles:create", resource: "roles", action: "create")
    Role.find_by(name: "super_admin").grant(Permission.find_by(name: "roles:create"))
    sign_in(super_admin.email)
    post "/api/v1/roles", params: { role: { name: "" } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "rejects invalid role update" do
    super_admin = User.create!(name: "Super", email: "badroleupd@example.test", password: password, confirmed_at: Time.current)
    super_admin.roles << Role.find_by(name: "super_admin")
    %w[roles:update].each do |name|
      permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
      Role.find_by(name: "super_admin").grant(permission)
    end
    role = Role.create!(name: "updrole")
    sign_in(super_admin.email)
    patch "/api/v1/roles/#{role.id}", params: { role: { name: "" } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "rejects deleting a system role" do
    super_admin = User.create!(name: "Super", email: "sysrole@example.test", password: password, confirmed_at: Time.current)
    super_admin.roles << Role.find_by(name: "super_admin")
    %w[roles:destroy].each do |name|
      permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
      Role.find_by(name: "super_admin").grant(permission)
    end
    sign_in(super_admin.email)
    delete "/api/v1/roles/#{Role.find_by(name: 'user').id}"
    expect(response).to have_http_status(:forbidden)
  end

  it "rejects invalid user update" do
    admin = User.create!(name: "Admin", email: "baduser@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    target = User.create!(name: "Target", email: "badusertarget@example.test", password: password, confirmed_at: Time.current)
    sign_in(admin.email)
    patch "/api/v1/users/#{target.id}", params: { user: { name: "" } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "covers user role assignment branches" do
    admin = User.create!(name: "Admin", email: "branchuser@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    target = User.create!(name: "Target", email: "branchtarget@example.test", password: password, confirmed_at: Time.current)
    sign_in(admin.email)

    patch "/api/v1/users/#{target.id}", params: { user: { role_ids: [ Role.find_by(name: 'admin').id ] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)

    patch "/api/v1/users/#{target.id}", params: { user: { role_names: [ 'user' ] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)

    patch "/api/v1/users/#{target.id}", params: { user: { roles: [ 'user' ] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "rejects role assignment creation invalid" do
    admin = User.create!(name: "Admin", email: "badra@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    sign_in(admin.email)
    post "/api/v1/role_assignments", params: { role_assignment: { user_id: 999999, role_id: Role.find_by(name: "user").id } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "allows admin endpoint to admins" do
    admin = User.create!(name: "Admin", email: "adminok@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    sign_in(admin.email)
    get "/api/v1/admin"
    expect(response).to have_http_status(:ok)
end

  it "updates a role with permissions and empty permissions" do
    super_admin = User.create!(name: "Super", email: "roleperm@example.test", password: password, confirmed_at: Time.current)
    super_admin.roles << Role.find_by(name: "super_admin")
    %w[roles:update].each do |name|
      permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
      Role.find_by(name: "super_admin").grant(permission)
    end
    role = Role.create!(name: "permrole")
    sign_in(super_admin.email)
    patch "/api/v1/roles/#{role.id}", params: { role: { description: "Updated", permissions: [ "dashboard:read" ] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
    patch "/api/v1/roles/#{role.id}", params: { role: { permissions: [] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "updates a role with flat params" do
    super_admin = User.create!(name: "Super", email: "roleflat@example.test", password: password, confirmed_at: Time.current)
    super_admin.roles << Role.find_by(name: "super_admin")
    %w[roles:update].each do |name|
      permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
      Role.find_by(name: "super_admin").grant(permission)
    end
    role = Role.create!(name: "flatrole")
    sign_in(super_admin.email)
    patch "/api/v1/roles/#{role.id}", params: { description: "Flat" }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "updates a user with flat params and empty role ids" do
    admin = User.create!(name: "Admin", email: "userflat@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    target = User.create!(name: "Target", email: "userflattarget@example.test", password: password, confirmed_at: Time.current)
    sign_in(admin.email)
    patch "/api/v1/users/#{target.id}", params: { name: "Flat" }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
    patch "/api/v1/users/#{target.id}", params: { user: { role_ids: [] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "rejects role assignment by a non-admin user" do
    user = User.create!(name: "User", email: "userassign@example.test", password: password, confirmed_at: Time.current)
    target = User.create!(name: "Target", email: "userassigntarget@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)
    patch "/api/v1/users/#{target.id}", params: { user: { role_ids: [ Role.find_by(name: "user").id ] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:forbidden)
  end

  it "creates a role assignment with a scope and flat params" do
    admin = User.create!(name: "Admin", email: "rascope@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    target = User.create!(name: "Target", email: "rascopetarget@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    sign_in(admin.email)
    post "/api/v1/role_assignments", params: { role_assignment: { user_id: target.id, role_id: Role.find_by(name: "user").id, scope_type: "Organization", scope_id: organization.id } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:created)
    post "/api/v1/role_assignments", params: { user_id: target.id, role_id: Role.find_by(name: "admin").id }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:created)
  end

it "rejects self role assignment without permission" do
    user = User.create!(name: "User", email: "selfassign@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)
    patch "/api/v1/users/#{user.id}", params: { user: { role_ids: [ Role.find_by(name: "user").id ] } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:forbidden)
  end
end
