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
    expect(policy.update?).to be(true)
    expect(policy.destroy?).to be(true)
    expect(policy.archive?).to be(true)
    expect(policy.unarchive?).to be(true)
    expect(policy.restore_archived?).to be(true)
    expect(policy.soft_delete?).to be(true)
    expect(policy.restore_deleted?).to be(true)
    expect(policy.duplicate?).to be(true)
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


  it "allows purge for deleted areas" do
    deleted_area = create(:area, organization: organization, deleted_at: Time.current)
    policy = described_class.new(owner, deleted_area)
    expect(policy.purge?).to be(true)
  end

  it "denies purge for active areas" do
    policy = described_class.new(owner, area)
    expect(policy.purge?).to be(false)
  end

  it "denies lifecycle actions for non-owners" do
    policy = described_class.new(member, area)
    expect(policy.update?).to be(false)
    expect(policy.archive?).to be(false)
    expect(policy.restore_deleted?).to be(false)
    expect(policy.purge?).to be(false)
    expect(policy.duplicate?).to be(false)
  end


  it "handles a missing owner organization" do
    policy = described_class.new(owner, area)
    expect(policy.send(:owner_of_organization?, nil)).to be(false)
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

RSpec.describe AreaPolicy, "organization context" do
  it "scopes admins with a current organization" do
    Role.ensure_defaults!
    organization = create(:organization)
    admin = create(:user)
    admin.roles << Role.find_by(name: "admin")
    create(:membership, :owner, user: admin, organization: organization)
    admin.switch_current_organization!(organization)
    area = create(:area, organization: organization)

    expect(described_class::Scope.new(admin, Area).resolve).to contain_exactly(area)
  end

  it "scopes super admins with a current organization" do
    Role.ensure_defaults!
    organization = create(:organization)
    super_admin = create(:user)
    super_admin.roles << Role.find_by(name: "super_admin")
    super_admin.switch_current_organization!(organization)
    area = create(:area, organization: organization)

    expect(described_class::Scope.new(super_admin, Area).resolve).to contain_exactly(area)
  end

  it "allows admins without a current organization to see all areas" do
    Role.ensure_defaults!
    admin = create(:user)
    admin.roles << Role.find_by(name: "admin")
    area = create(:area)

    expect(described_class::Scope.new(admin, Area).resolve).to include(area)
  end

  it "scopes owners to their current organization" do
    organization = create(:organization)
    owner = create(:user)
    create(:membership, :owner, user: owner, organization: organization)
    area = create(:area, organization: organization)

    expect(described_class::Scope.new(owner, Area).resolve).to contain_exactly(area)
  end

  it "returns no areas for users without a current organization" do
    other = create(:user)

    expect(described_class::Scope.new(other, Area).resolve).to be_empty
  end

  it "allows super admins without a current organization to see all areas" do
    Role.ensure_defaults!
    super_admin = create(:user)
    super_admin.roles << Role.find_by(name: "super_admin")
    area = create(:area)

    expect(described_class::Scope.new(super_admin, Area).resolve).to include(area)
  end

  it "handles a nil user scope" do
    expect(described_class::Scope.new(nil, Area).resolve).to be_empty
  end

  it "uses organization ids when current organization is unavailable" do
    user = instance_double(User, admin?: false, super_admin?: false, current_organization: nil, organization_ids: [ 1 ])
    area = create(:area, organization: create(:organization, id: 1))

    expect(described_class::Scope.new(user, Area).resolve).to contain_exactly(area)
  end
end
