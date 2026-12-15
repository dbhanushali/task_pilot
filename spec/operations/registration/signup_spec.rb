RSpec.describe "Registration signup" do
  include ActiveSupport::Testing::TimeHelpers

  let!(:publication) { create(:registration_policy_publication) }
  let(:attributes) do
    {
      name: "New Registrant", organization_name: "A Shared Display Name",
      email: "New.Registrant+work@example.test", password: "synthetic registration phrase",
      password_confirmation: "synthetic registration phrase", terms_accepted: true, privacy_acknowledged: true
    }
  end

  def signup(attributes = self.attributes, revision: publication.revision)
    Registration::Signup.call(attributes, revision: revision)
  end

  def row_counts
    [ User.count, Organization.count, Membership.count, RegistrationPolicyAcceptance.count ]
  end

  it "creates one pending identity, a new workspace and its owner, and both policy records" do
    existing_org = Organization.create!(name: attributes[:organization_name])

    freeze_time do
      result = nil
      expect { result = signup }.to change { row_counts }.from([ 0, 1, 0, 0 ]).to([ 1, 2, 1, 2 ])

      user = User.find_by!(email: attributes[:email])
      expect(user).to be_registration_pending
      algorithm, salt, key = user.password_digest.split("$")
      expect(algorithm).to eq("scrypt-v1")
      expect(salt).to match(/\A[0-9a-f]{32}\z/)
      expected = OpenSSL::KDF.scrypt(attributes[:password], salt: [ salt ].pack("H*"), N: 16_384, r: 8, p: 5, length: 32)
      expect(key).to eq(expected.unpack1("H*"))
      expect(user.organizations.sole).to have_attributes(name: existing_org.name)
      expect(user.organizations.sole.id).not_to eq(existing_org.id)
      expect(user.memberships.sole.role).to eq("owner")
      expect(RegistrationPolicyAcceptance.where(user: user).order(:kind).pluck(:kind, :document_version, :accepted_at)).to eq([
        [ "privacy", publication.privacy_version, Time.current ],
        [ "terms", publication.terms_version, Time.current ]
      ])
      expect(result.to_h).to eq(status: :accepted, errors: {})
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  it "rejects caller-supplied identity, organization, role, verification, and privilege fields" do
    %i[user_id organization_id id role admin verified verified_at registration_pending password_digest memberships_attributes].each do |field|
      expect { expect(signup(attributes.merge(field => 1)).to_h).to eq(status: :invalid, errors: { input: :invalid_keys }) }
        .not_to change { row_counts }
    end
  end

  it "checks the current policy revision equally for a duplicate and a new address" do
    User.create!(name: "Established", email: attributes[:email])
    [ attributes, attributes.merge(email: "fresh@example.test") ].each do |submitted|
      expect { expect(signup(submitted, revision: '"old-version"').to_h).to eq(status: :stale_policy, errors: {}) }
        .not_to change { row_counts }
    end
  end

  it "returns a safe unavailable result and writes nothing without approved policies" do
    publication.update!(current: false)
    expect { expect(signup.to_h).to eq(status: :policies_unavailable, errors: {}) }.not_to change { row_counts }
  end

  it "makes a duplicate indistinguishable from acceptance and preserves established account data" do
    original = User.create!(name: "Established", email: attributes[:email].upcase, password_digest: "existing-digest")
    original_membership = Membership.create!(user: original, organization: Organization.create!(name: "Existing"), role: "member")
    original_acceptance = RegistrationPolicyAcceptance.create!(user: original, registration_policy_publication: publication,
      kind: "terms", document_version: publication.terms_version, accepted_at: 1.day.ago)
    original_state = [ original.attributes, original_membership.attributes, original_acceptance.attributes ]

    expect(original).not_to be_registration_pending
    expect { expect(signup.to_h).to eq(status: :accepted, errors: {}) }.not_to change { row_counts }
    expect([ original.reload.attributes, original_membership.reload.attributes, original_acceptance.reload.attributes ]).to eq(original_state)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "handles canonical index conflicts from addresses retained verbatim in legacy data" do
    User.insert!({ name: "Legacy", email: "  #{attributes[:email].upcase}  ", password_digest: "legacy-digest" })

    expect { expect(signup.to_h).to eq(status: :accepted, errors: {}) }.not_to change { row_counts }
    expect(User.sole.password_digest).to eq("legacy-digest")
  end

  it "does not overwrite a pending registration on a repeated valid submission" do
    signup
    original = User.sole.attributes
    changed_password = "another synthetic phrase"
    retried = attributes.merge(name: "Other name", organization_name: "Other organization",
      password: changed_password, password_confirmation: changed_password)

    expect { expect(signup(retried).to_h).to eq(status: :accepted, errors: {}) }.not_to change { row_counts }
    expect(User.sole.attributes).to eq(original)
    expect(Organization.sole.name).to eq(attributes[:organization_name])
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  [ User, Organization, Membership ].each do |record_class|
    it "rolls back after the #{record_class.name} write raises" do
      allow_any_instance_of(record_class).to receive(:save!).and_wrap_original do |operation, *arguments, **keywords|
        operation.call(*arguments, **keywords)
        raise "write failed"
      end

      expect { expect { signup }.to raise_error("write failed") }.not_to change { row_counts }
    end
  end

  %w[terms privacy].each do |kind|
    it "rolls back after the #{kind} evidence write raises" do
      allow(RegistrationPolicyAcceptance).to receive(:create!).and_wrap_original do |operation, record|
        saved = operation.call(record)
        raise "evidence failed" if record.is_a?(Hash) && record.fetch(:kind) == kind

        saved
      end

      expect { expect { signup }.to raise_error("evidence failed") }.not_to change { row_counts }
    end
  end

  it "propagates unrelated validation errors" do
    allow(Organization).to receive(:create!).and_wrap_original { |operation| operation.call(name: "") }
    expect { expect { signup }.to raise_error(ActiveRecord::RecordInvalid) }.not_to change { row_counts }
  end

  it "propagates a different database uniqueness violation and rolls back" do
    allow(Membership).to receive(:create!).and_wrap_original do |operation, **fields|
      operation.call(**fields)
      Membership.insert!({ user_id: fields.fetch(:user).id, organization_id: fields.fetch(:organization).id, role: "owner" })
    end
    expect { expect { signup }.to raise_error(ActiveRecord::RecordNotUnique, /index_memberships_on_user_id_and_organization_id/) }
      .not_to change { row_counts }
  end

  it "propagates an unclassified uniqueness exception" do
    allow_any_instance_of(User).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique, "unclassified constraint")
    expect { expect { signup }.to raise_error(ActiveRecord::RecordNotUnique, "unclassified constraint") }.not_to change { row_counts }
  end

  it "propagates a PostgreSQL uniqueness exception without constraint diagnostics" do
    allow_any_instance_of(User).to receive(:save!) do
      raise ActiveRecord::RecordNotUnique, "missing diagnostics", cause: PG::UniqueViolation.new
    end

    expect { expect { signup }.to raise_error(ActiveRecord::RecordNotUnique, "missing diagnostics") }.not_to change { row_counts }
  end

  it "leaves the caller's transaction usable after a canonical constraint race" do
    User.insert!({ name: "Legacy", email: "  #{attributes[:email]}  " })
    ApplicationRecord.transaction(requires_new: true) do
      expect(signup.to_h).to eq(status: :accepted, errors: {})
      expect(Organization.create!(name: "Later transaction work")).to be_persisted
    end
  end
end
