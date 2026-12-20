RSpec.describe Role do
  it "creates unique roles" do
    role = described_class.create!(name: "editor")
    expect(role).to be_persisted
    expect { described_class.create!(name: "editor") }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it "ensures default roles and permissions" do
    described_class.ensure_defaults!
    expect(described_class.find_by(name: "user")).to be_present
    expect(described_class.find_by(name: "admin")).to be_present
    expect(described_class.find_by(name: "super_admin")).to be_present
    expect(Permission.find_by(name: "dashboard:read")).to be_present
  end

  it "grants and revokes permissions" do
    role = described_class.create!(name: "reader")
    permission = Permission.create!(name: "reports:read", resource: "reports", action: "read")
    role.grant(permission)
    expect(role.permissions).to include(permission)
    role.grant(permission)
    expect(role.role_permissions.count).to eq(1)
    role.revoke(permission)
    expect(role.permissions).not_to include(permission)
  end

  it "checks permissions" do
    role = described_class.create!(name: "checker")
    permission = Permission.create!(name: "checks:run", resource: "checks", action: "run")
    role.grant(permission)
    expect(role.has_permission?("checks:run")).to be(true)
    expect(role.has_permission?("checks:delete")).to be(false)
  end
end
