RSpec.describe User do
  describe "associations" do
    it "belongs to many organizations through memberships" do
      user = create(:user)
      engines = create(:organization)
      wheels = create(:organization)

      create(:membership, :owner, user: user, organization: engines)
      create(:membership, user: user, organization: wheels)

      expect(user.reload.organizations).to contain_exactly(engines, wheels)
    end

    it "refuses to be deleted while memberships exist" do
      user = create(:user)
      create(:membership, :owner, user: user)

      expect { user.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
      expect(described_class.exists?(user.id)).to be(true)
    end
  end

  describe "canonical email policy" do
    it "stores the submitted delivery address trimmed while preserving dots and plus tags" do
      user = create(:user, email: "  Ada.Lovelace+task@Example.com ")

      expect(user.reload.email).to eq("Ada.Lovelace+task@Example.com")
    end

    it "rejects a case and whitespace variant of an existing canonical address" do
      create(:user, email: "ada@example.com")

      expect { create(:user, email: "  ADA@Example.com  ") }
        .to raise_error(ActiveRecord::RecordInvalid, /Email has already been taken/)
      expect(described_class.count).to eq(1)
    end

    it "rejects a duplicate canonical address written directly to the database" do
      create(:user, email: "ada@example.com")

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
      expect(build(:user, name: " ")).not_to be_valid
    end

    it "limits the name to 100 characters" do
      expect(build(:user, name: "a" * 101)).not_to be_valid
    end

    it "requires an email" do
      expect(build(:user, email: "   ")).not_to be_valid
    end

    it "rejects multiple addresses, missing delimiters, and control characters" do
      [ "ada@example.com, grace@example.com", "ada.example.com", "ada@exa\nmple.com" ].each do |email|
        expect(build(:user, email: email)).not_to be_valid, "expected #{email.inspect} to be rejected"
      end
    end

    it "rejects an email longer than 254 characters" do
      expect(build(:user, email: "#{"a" * 250}@example.com")).not_to be_valid
    end

    it "rejects a compromised password" do
      expect(build(:user, password: "password")).not_to be_valid
    end
  end

  it "trims the name and accepts both maximum lengths" do
    user = create(:user, name: " #{"a" * 100} ", email: "#{"a" * 242}@example.com")
    expect(user.reload.name).to eq("a" * 100)
    expect(user.email.length).to eq(254)
  end

  it "supports legacy users without a digest and persists a BCrypt digest" do
    user = create(:user)
    expect(user.password_digest).to be_nil
    password = Faker::Internet.password(min_length: 16, max_length: 24)
    user.update!(password_digest: BCrypt::Password.create(password, cost: BCrypt::Engine::MIN_COST))
    expect(BCrypt::Password.new(user.reload.password_digest)).to be_is_password(password)
  end

  it "keeps privilege on memberships rather than on the global identity" do
    expect(User.column_names).not_to include("role", "admin", "password", "password_confirmation")
  end

  describe "pending registration lifetime" do
    include ActiveSupport::Testing::TimeHelpers

    it "has no deadline before the identity is persisted" do
      user = build(:user, :pending)

      expect(user.registration_pending_deadline).to be_nil
      expect(user.registration_pending_expired?).to be(false)
      expect(user).not_to be_registration_retired
    end

    it "measures the deadline from the committed signup" do
      freeze_time do
        user = create(:user, :pending)
        expect(user.registration_pending_deadline).to eq(Time.current + 7.days)
        expect(user.registration_pending_expired?(user.registration_pending_deadline - 1.second)).to be(false)
        expect(user.registration_pending_expired?(user.registration_pending_deadline)).to be(true)
      end
    end

    it "never treats a verified account as expired" do
      user = create(:user)

      expect(user.registration_pending_expired?(10.years.from_now)).to be(false)
    end
  end
end
RSpec.describe User, "organization context" do
  let(:org_one) { create(:organization) }
  let(:org_two) { create(:organization) }

  it "defaults to the last accessible organization" do
    user = create(:user)
    create(:membership, :owner, user: user, organization: org_one)
    create(:membership, user: user, organization: org_two)

    expect(user.current_organization).to eq(org_two)
    expect(user.current_organization_id).to eq(org_two.id)
    expect(user.default_organization).to eq(org_two)
  end

  it "uses a persisted accessible organization" do
    user = create(:user)
    create(:membership, :owner, user: user, organization: org_one)
    user.update!(current_organization_id: org_one.id)

    expect(user.current_organization).to eq(org_one)
  end

  it "falls back when the persisted organization is inaccessible" do
    user = create(:user)
    create(:membership, :owner, user: user, organization: org_one)
    other = create(:organization)
    user.update_column(:current_organization_id, other.id)

    expect(user.current_organization).to eq(org_one)
  end

  it "falls back when the persisted organization is missing" do
    user = create(:user)
    create(:membership, :owner, user: user, organization: org_one)
    user.update_column(:current_organization_id, 999_999)

    expect(user.current_organization).to eq(org_one)
  end

  it "returns nil for users without organizations" do
    user = create(:user)

    expect(user.current_organization).to be_nil
    expect(user.current_organization_id).to be_nil
    expect(user.default_organization).to be_nil
    expect(user.accessible_organizations).to be_empty
  end

  it "allows super admins to access all organizations" do
    Role.ensure_defaults!
    user = create(:user)
    user.roles << Role.find_by(name: "super_admin")

    expect(user.accessible_organizations).to include(org_one, org_two)
    expect(user.can_access_organization?(org_one)).to be(true)
    expect(user.can_access_organization?(nil)).to be(false)
  end

  it "switches by organization object" do
    user = create(:user)
    create(:membership, :owner, user: user, organization: org_one)

    user.switch_current_organization!(org_one)

    expect(user.reload.current_organization).to eq(org_one)
  end

  it "switches by organization id" do
    user = create(:user)
    create(:membership, :owner, user: user, organization: org_one)

    user.switch_current_organization!(org_one.id)

    expect(user.reload.current_organization).to eq(org_one)
  end

  it "rejects inaccessible organizations" do
    user = create(:user)
    other = create(:organization)

    expect { user.switch_current_organization!(other) }.to raise_error(ArgumentError)
  end
end
