RSpec.describe User do
  def create_user(email: "ada@example.com", name: "Ada Lovelace")
    User.create!(name: name, email: email)
  end

  describe "associations" do
    it "belongs to many organizations through memberships" do
      user = create_user
      engines = Organization.create!(name: "Analytical Engines")
      wheels = Organization.create!(name: "Difference Engines")

      user.memberships.create!(organization: engines, role: "owner")
      user.memberships.create!(organization: wheels, role: "member")

      expect(user.reload.organizations).to contain_exactly(engines, wheels)
    end

    it "refuses to be deleted while memberships exist" do
      user = create_user
      user.memberships.create!(organization: Organization.create!(name: "Analytical Engines"), role: "owner")

      expect { user.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
      expect(described_class.exists?(user.id)).to be(true)
    end
  end

  describe "canonical email policy" do
    it "stores the submitted delivery address trimmed while preserving dots and plus tags" do
      user = create_user(email: "  Ada.Lovelace+task@Example.com ")

      expect(user.reload.email).to eq("Ada.Lovelace+task@Example.com")
    end

    it "rejects a case and whitespace variant of an existing canonical address" do
      create_user(email: "ada@example.com")

      expect { create_user(email: "  ADA@Example.com  ") }
        .to raise_error(ActiveRecord::RecordInvalid, /Email has already been taken/)
      expect(described_class.count).to eq(1)
    end

    it "rejects a duplicate canonical address written directly to the database" do
      create_user(email: "ada@example.com")

      expect do
        described_class.connection.execute(<<~SQL)
          INSERT INTO users (name, email, created_at, updated_at)
          VALUES ('Impostor', ' ADA@Example.COM ', now(), now())
        SQL
      end.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "validations" do
    it "requires a name" do
      expect(User.new(name: " ", email: "ada@example.com")).not_to be_valid
    end

    it "limits the name to 100 characters" do
      expect(User.new(name: "a" * 101, email: "ada@example.com")).not_to be_valid
    end

    it "requires an email" do
      expect(User.new(name: "Ada", email: "   ")).not_to be_valid
    end

    it "rejects multiple addresses, missing delimiters, and control characters" do
      [ "ada@example.com, grace@example.com", "ada.example.com", "ada@exa\nmple.com" ].each do |email|
        expect(User.new(name: "Ada", email: email)).not_to be_valid, "expected #{email.inspect} to be rejected"
      end
    end

    it "rejects an email longer than 254 characters" do
      expect(User.new(name: "Ada", email: "#{"a" * 250}@example.com")).not_to be_valid
    end
  end

  it "keeps privilege on memberships rather than on the global identity" do
    expect(User.column_names).not_to include("role", "admin", "password", "password_confirmation")
  end
end
