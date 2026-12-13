RSpec.describe Membership do
  let(:user) { create(:user) }
  let(:organization) { create(:organization) }

  def insert_membership(user_id:, organization_id:, role: "member")
    described_class.connection.execute(<<~SQL)
      INSERT INTO memberships (user_id, organization_id, role, created_at, updated_at)
      VALUES (#{user_id}, #{organization_id}, #{described_class.connection.quote(role)}, now(), now())
    SQL
  end

  describe "validations" do
    it "requires both ends of the membership" do
      membership = build(:membership, :owner, user: nil, organization: nil)

      expect(membership).not_to be_valid
      expect(membership.errors[:user]).to be_present
      expect(membership.errors[:organization]).to be_present
    end

    it "accepts the known roles" do
      expect(described_class::ROLES).to contain_exactly("member", "owner")
      described_class::ROLES.each do |role|
        expect(build(:membership, user: user, organization: organization, role: role)).to be_valid
      end
    end

    it "rejects an unknown role" do
      expect(build(:membership, user: user, organization: organization, role: "superuser")).not_to be_valid
    end

    it "rejects a duplicate membership pair for the same organizations" do
      create(:membership, :owner, user: user, organization: organization)
      duplicate = build(:membership, user: user, organization: organization, role: "member")

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:organization_id]).to be_present
    end
  end

  describe "database constraints" do
    it "rejects a duplicate pair written directly to the database" do
      create(:membership, :owner, user: user, organization: organization)

      expect { insert_membership(user_id: user.id, organization_id: organization.id) }
        .to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "rejects a reference to a user that does not exist" do
      expect { insert_membership(user_id: 2_147_483_647, organization_id: organization.id) }
        .to raise_error(ActiveRecord::InvalidForeignKey)
    end

    it "rejects a reference to an organization that does not exist" do
      expect { insert_membership(user_id: user.id, organization_id: 2_147_483_647) }
        .to raise_error(ActiveRecord::InvalidForeignKey)
    end

    it "rejects an unknown role written directly to the database" do
      expect { insert_membership(user_id: user.id, organization_id: organization.id, role: "superuser") }
        .to raise_error(ActiveRecord::StatementInvalid, /memberships_role_known/)
    end
  end
end
