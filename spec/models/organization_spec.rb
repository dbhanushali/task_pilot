RSpec.describe Organization do
  it "is shared by many users through memberships" do
    organization = Organization.create!(name: "Analytical Engines")
    ada = User.create!(name: "Ada", email: "ada@example.com")
    grace = User.create!(name: "Grace", email: "grace@example.com")

    organization.memberships.create!(user: ada, role: "owner")
    organization.memberships.create!(user: grace, role: "member")

    expect(organization.reload.users).to contain_exactly(ada, grace)
  end

  it "allows unrelated organizations to share a display name" do
    Organization.create!(name: "Engineering")
    second = Organization.create!(name: "Engineering")

    expect(second).to be_persisted
  end

  it "refuses to be deleted while memberships exist" do
    organization = Organization.create!(name: "Analytical Engines")
    organization.memberships.create!(user: User.create!(name: "Ada", email: "ada@example.com"), role: "owner")

    expect { organization.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect(described_class.exists?(organization.id)).to be(true)
  end

  it "requires a name" do
    expect(Organization.new(name: "  ")).not_to be_valid
  end

  it "limits the name to 100 characters" do
    expect(Organization.new(name: "a" * 101)).not_to be_valid
  end
end
