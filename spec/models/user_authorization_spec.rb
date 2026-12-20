RSpec.describe User do
  it "assigns the default user role on creation" do
    user = create(:user)
    expect(user.has_role?("user")).to be(true)
  end

  it "reports admin and super admin roles" do
    user = create(:user)
    Role.ensure_defaults!
    user.roles << Role.find_by(name: "admin") unless user.has_role?("admin")
    expect(user.admin?).to be(true)
    expect(user.super_admin?).to be(false)

    user.roles << Role.find_by(name: "super_admin")
    expect(user.super_admin?).to be(true)
  end

  it "checks permissions" do
    user = create(:user)
    expect(user.has_permission?("dashboard:read")).to be(true)
    expect(user.has_permission?("roles:create")).to be(false)
    expect(user.has_permission?("dashboard:read", scope: create(:organization))).to be(false)
  end

  it "supports scoped roles" do
    user = create(:user)
    organization = create(:organization)
    role = Role.create!(name: "workspace_editor")
    UserRole.create!(user: user, role: role, scope: organization)
    expect(user.has_role?("workspace_editor", scope: organization)).to be(true)
    expect(user.has_role?("workspace_editor")).to be(false)
  end
end
