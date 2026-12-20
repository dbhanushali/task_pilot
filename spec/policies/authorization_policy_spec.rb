RSpec.describe UserPolicy do
  let(:user) { create(:user) }
  let(:other) { create(:user) }
  let(:record) { user }

  it "allows a user to read and update themselves" do
    policy = described_class.new(user, record)
    expect(policy.show?).to be(true)
    expect(policy.update?).to be(true)
  end

  it "prevents another user from reading" do
    policy = described_class.new(other, record)
    expect(policy.show?).to be(false)
  end

  it "allows admin to read another user" do
    Role.ensure_defaults!
    other.roles << Role.find_by(name: "admin")
    policy = described_class.new(other, record)
    expect(policy.show?).to be(true)
  end

  it "scopes records to the current user" do
    scope = described_class::Scope.new(user, User).resolve
    expect(scope).to include(user)
    expect(scope).not_to include(other)
  end

  it "allows admins to see all users" do
    Role.ensure_defaults!
    admin = create(:user)
    admin.roles << Role.find_by(name: "admin")
    scope = described_class::Scope.new(admin, User).resolve
    expect(scope).to include(user, other, admin)
  end
end

RSpec.describe RolePolicy do
  let(:user) { create(:user) }

  it "denies access without permission" do
    policy = described_class.new(user, Role.new)
    expect(policy.index?).to be(false)
    expect(policy.create?).to be(false)
  end

  it "allows super admin with permission" do
    Role.ensure_defaults!
    user.roles << Role.find_by(name: "super_admin")
    # grant permission manually
    permission = Permission.find_or_create_by!(name: "roles:create", resource: "roles", action: "create")
    Role.find_by(name: "super_admin").grant(permission)
    record = Role.new
    policy = described_class.new(user, record)
    expect(policy.create?).to be(true)
  end
end

RSpec.describe SessionPolicy do
  let(:user) { create(:user) }
  let(:session) { Session.create_for(user, instance_double(ActionDispatch::Request, user_agent: "UA", remote_ip: "1.1.1.1")).first }

  it "allows owner access" do
    policy = described_class.new(user, session)
    expect(policy.index?).to be(true)
    expect(policy.destroy?).to be(true)
  end

  it "denies another user" do
    other = create(:user)
    policy = described_class.new(other, session)
    expect(policy.destroy?).to be(false)
  end
end
