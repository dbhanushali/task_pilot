RSpec.describe UserPolicy do
  it "denies access without a user" do
    user = create(:user)
    expect(described_class.new(nil, user).show?).to be(false)
    expect(described_class.new(nil, user).update?).to be(false)
  end

  it "scopes super admins to all users" do
    Role.ensure_defaults!
    super_admin = create(:user)
    super_admin.roles << Role.find_by(name: "super_admin")
    scope = described_class::Scope.new(super_admin, User).resolve
    expect(scope).to eq(User.all)
  end

  it "compares organizations when both users have memberships" do
    org = create(:organization)
    admin = create(:user)
    target = create(:user)
    create(:membership, :owner, user: admin, organization: org)
    create(:membership, user: target, organization: org)

    Role.ensure_defaults!
    admin.roles << Role.find_by(name: "admin")

    policy = described_class.new(admin, target)
    expect(policy.show?).to be(true)
    expect(policy.same_organization?).to be(true)
  end

  it "scopes admins with organizations to their memberships" do
    org = create(:organization)
    admin = create(:user)
    create(:membership, :owner, user: admin, organization: org)

    Role.ensure_defaults!
    admin.roles << Role.find_by(name: "admin")

    scope = described_class::Scope.new(admin, User).resolve
    expect(scope.to_sql).to include("memberships")
  end
end
