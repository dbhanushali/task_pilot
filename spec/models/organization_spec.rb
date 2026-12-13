RSpec.describe Organization do
  it "is shared by many users through memberships" do
    organization = create(:organization)
    owner, member = create_list(:user, 2)

    create(:membership, :owner, user: owner, organization: organization)
    create(:membership, user: member, organization: organization)

    expect(organization.reload.users).to contain_exactly(owner, member)
  end

  it "allows unrelated organizations to share a display name" do
    first = create(:organization)
    second = create(:organization, name: first.name)

    expect(second).to be_persisted
  end

  it "refuses to be deleted while memberships exist" do
    organization = create(:organization)
    create(:membership, :owner, organization: organization)

    expect { organization.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect(described_class.exists?(organization.id)).to be(true)
  end

  it "requires a name" do
    expect(build(:organization, name: "  ")).not_to be_valid
  end

  it "limits the name to 100 characters" do
    expect(create(:organization, name: " #{"a" * 100} ").reload.name).to eq("a" * 100)
    expect(build(:organization, name: "a" * 101)).not_to be_valid
  end
end
