RSpec.describe UserRole do
  let(:user) { create(:user) }
  let(:role) { Role.create!(name: "assistant") }

  it "assigns a role to a user" do
    user_role = described_class.create!(user: user, role: role)
    expect(user_role).to be_persisted
    expect(user.roles).to include(role)
  end

  it "prevents duplicate assignments" do
    described_class.create!(user: user, role: role)
    expect { described_class.create!(user: user, role: role) }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it "supports scoped assignments" do
    organization = create(:organization)
    scoped = described_class.create!(user: user, role: role, scope: organization)
    expect(scoped.scope).to eq(organization)
  end
end
