RSpec.describe AreaPolicy do
  let(:organization) { create(:organization) }
  let(:owner) do
    user = create(:user)
    create(:membership, :owner, user: user, organization: organization)
    user
  end
  let(:member) do
    user = create(:user)
    create(:membership, user: user, organization: organization)
    user
  end
  let(:area) { create(:area, organization: organization) }

  it "denies nil users" do
    policy = described_class.new(nil, Area.new(organization: organization))
    expect(policy.index?).to be(false)
    expect(policy.show?).to be(false)
    expect(policy.create?).to be(false)
  end

  it "allows admins to index, show and create" do
    Role.ensure_defaults!
    admin = create(:user)
    admin.roles << Role.find_by(name: "admin")
    policy = described_class.new(admin, area)
    expect(policy.index?).to be(true)
    expect(policy.show?).to be(true)
    expect(policy.create?).to be(true)
  end

  it "allows super admins to index, show and create" do
    Role.ensure_defaults!
    super_admin = create(:user)
    super_admin.roles << Role.find_by(name: "super_admin")
    policy = described_class.new(super_admin, area)
    expect(policy.index?).to be(true)
    expect(policy.show?).to be(true)
    expect(policy.create?).to be(true)
  end

  it "allows owners to access their organization areas" do
    policy = described_class.new(owner, area)
    expect(policy.index?).to be(true)
    expect(policy.show?).to be(true)
    expect(policy.create?).to be(true)
  end

  it "allows members to index and show but not create" do
    policy = described_class.new(member, area)
    expect(policy.index?).to be(true)
    expect(policy.show?).to be(true)
    expect(policy.create?).to be(false)
  end

  it "denies non-members" do
    other = create(:user)
    policy = described_class.new(other, area)
    expect(policy.index?).to be(false)
    expect(policy.show?).to be(false)
    expect(policy.create?).to be(false)
  end

  it "denies creation without an organization" do
    policy = described_class.new(owner, Area.new)
    expect(policy.create?).to be(false)
  end

  it "denies creation for non-owner memberships" do
    policy = described_class.new(member, Area.new(organization: organization))
    expect(policy.create?).to be(false)
  end

  it "scopes areas by organization" do
    other_org = create(:organization)
    other_area = create(:area, organization: other_org)
    scope = described_class::Scope.new(owner, Area).resolve
    expect(scope).to include(area)
    expect(scope).not_to include(other_area)
  end

  it "scopes all areas for admins" do
    Role.ensure_defaults!
    admin = create(:user)
    admin.roles << Role.find_by(name: "admin")
    other_org = create(:organization)
    other_area = create(:area, organization: other_org)
    scope = described_class::Scope.new(admin, Area).resolve
    expect(scope).to include(area, other_area)
  end

  it "scopes no areas for nil users" do
    scope = described_class::Scope.new(nil, Area).resolve
    expect(scope).to be_empty
  end
end
