RSpec.describe ApplicationPolicy do
  let(:user) { create(:user) }

  it "returns defaults" do
    policy = described_class.new(user, user)
    expect(policy.index?).to be(false)
    expect(policy.show?).to be(false)
    expect(policy.create?).to be(false)
    expect(policy.update?).to be(false)
    expect(policy.destroy?).to be(false)
    expect(described_class::Scope.new(user, User).resolve).to be_empty
  end
end

RSpec.describe UserPolicy do
  let(:user) { create(:user) }
  let(:admin) do
    Role.ensure_defaults!
    u = create(:user)
    u.roles << Role.find_by(name: "admin")
    u
  end

  it "covers destroy and scope branches" do
    policy = described_class.new(user, user)
    expect(policy.destroy?).to be(false)
    policy = described_class.new(admin, user)
    expect(policy.destroy?).to be(false) # admin not super admin

    Role.ensure_defaults!
    super_admin = create(:user)
    super_admin.roles << Role.find_by(name: "super_admin")
    policy = described_class.new(super_admin, user)
    expect(policy.destroy?).to be(true)

    expect(described_class::Scope.new(nil, User).resolve).to be_empty
  end
end

RSpec.describe RolePolicy do
  let(:user) { create(:user) }
  let(:record) { Role.create!(name: "custom") }

  it "covers all methods" do
    policy = described_class.new(user, record)
    expect(policy.index?).to be(false)
    expect(policy.show?).to be(false)
    expect(policy.create?).to be(false)
    expect(policy.update?).to be(false)
    expect(policy.destroy?).to be(false)

    Role.ensure_defaults!
    admin = create(:user)
    admin.roles << Role.find_by(name: "admin")
    # grant roles:read
    permission = Permission.find_or_create_by!(name: "roles:read", resource: "roles", action: "read")
    Role.find_by(name: "admin").grant(permission)
    policy = described_class.new(admin, record)
    expect(policy.index?).to be(true)
    expect(policy.show?).to be(true)

    super_admin = create(:user)
    super_admin.roles << Role.find_by(name: "super_admin")
    Role.ensure_defaults!
    %w[roles:create roles:update roles:destroy].each do |name|
      permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
      Role.find_by(name: "super_admin").grant(permission)
    end
    expect(described_class.new(super_admin, Role.new).create?).to be(true)
    expect(described_class.new(super_admin, record).update?).to be(true)
    expect(described_class.new(super_admin, record).destroy?).to be(true)

    system_role = Role.create!(name: "system_role", system: true)
    expect(described_class.new(super_admin, system_role).destroy?).to be(false)

    expect(described_class::Scope.new(user, Role).resolve).to eq(Role.all)
  end
end

RSpec.describe SessionPolicy do
  let(:user) { create(:user) }
  let(:session) { Session.create_for(user, instance_double(ActionDispatch::Request, user_agent: "UA", remote_ip: "1.1.1.1")).first }

  it "covers scope branches" do
    admin = create(:user)
    Role.ensure_defaults!
    admin.roles << Role.find_by(name: "admin")
    expect(described_class::Scope.new(admin, Session).resolve).to include(session)
    expect(described_class::Scope.new(nil, Session).resolve).to be_empty
    regular = create(:user)
    expect(described_class::Scope.new(regular, Session).resolve).to be_empty
  end
end
