RSpec.describe "Registration policy evidence" do
  include ActiveSupport::Testing::TimeHelpers
  fixtures :registration_policy_publications

  let(:current) { registration_policy_publications(:current) }
  let(:user) { User.create!(name: "Nina Fox", email: "nina+policies@example.test") }
  let(:attributes) do
    {
      name: "Nina Fox", organization_name: "Team Stage Four", email: user.email,
      password: "phrase long enough", password_confirmation: "phrase long enough",
      terms_accepted: true, privacy_acknowledged: true
    }
  end
  let(:input) { Registration::Input.new(attributes) }

  def record(input: self.input, revision: current.revision)
    Registration::PolicyEvidence.record!(user: user, input: input, revision: revision)
  end

  it "records separate acknowledgements with trusted versions and one server time" do
    freeze_time do
      expect { record }.to change(RegistrationPolicyAcceptance, :count).by(2)

      rows = RegistrationPolicyAcceptance.where(user: user).order(:kind)
      expect(rows.pluck(:kind, :document_version, :accepted_at)).to eq([
        [ "privacy", "privacy-test-v3", Time.current ],
        [ "terms", "terms-test-v2", Time.current ]
      ])
      expect(rows.pluck(:registration_policy_publication_id).uniq).to eq([ current.id ])
    end
  end

  it "rejects stale revisions, client-supplied versions or timestamps and invalid input before writing" do
    [ registration_policy_publications(:previous).revision, nil, 1, "*" ].each do |stale|
      expect { record(revision: stale) }.to raise_error(Registration::PolicyEvidence::StalePublication)
    end
    [ { accepted_at: Time.zone.parse("2000-01-01") }, { terms_version: "self-approved" }, { privacy_acknowledged: "true" } ].each do |extra|
      expect { record(input: Registration::Input.new(attributes.merge(extra))) }.to raise_error(ArgumentError, "Registration input is invalid")
    end
    expect(RegistrationPolicyAcceptance.count).to eq(0)
  end

  it "fails closed with no current publication or an approved document that is unavailable" do
    current.update_columns(current: false)
    expect { RegistrationPolicyPublication.current! }.to raise_error(RegistrationPolicyPublication::Unavailable)
    expect { record }.to raise_error(RegistrationPolicyPublication::Unavailable)

    RegistrationPolicyPublication.where(id: current.id).update_all(current: true, privacy_text: " ")
    expect { RegistrationPolicyPublication.current! }.to raise_error(RegistrationPolicyPublication::Unavailable)
    expect { record }.to raise_error(RegistrationPolicyPublication::Unavailable)
    expect(RegistrationPolicyAcceptance.count).to eq(0)
  end

  it "uses the publication current at the moment evidence is recorded" do
    next_publication = registration_policy_publications(:previous)
    old_revision = current.revision
    current.update!(current: false)
    next_publication.update!(current: true)

    expect { record(revision: old_revision) }.to raise_error(Registration::PolicyEvidence::StalePublication)
    expect { record(revision: next_publication.revision) }.to change(RegistrationPolicyAcceptance, :count).by(2)
  end

  it "binds evidence to the persisted user matching the registration email" do
    expect { record(input: Registration::Input.new(attributes.merge(email: "another@example.test"))) }
      .to raise_error(ArgumentError, "Registration user does not match the input")
    expect do
      Registration::PolicyEvidence.record!(user: User.new(email: user.email), input: input, revision: current.revision)
    end.to raise_error(ArgumentError, "Registration user does not match the input")
    expect(RegistrationPolicyAcceptance.count).to eq(0)
  end

  it "rejects a matching email that was only changed on an in-memory user" do
    unrelated = User.create!(name: "Different account", email: "different@example.test")
    unrelated.email = user.email

    expect do
      Registration::PolicyEvidence.record!(user: unrelated, input: input, revision: current.revision)
    end.to raise_error(ArgumentError, "Registration user does not match the input")
    expect(RegistrationPolicyAcceptance.count).to eq(0)
  end

  it "rolls back the first acknowledgement when the second insert conflicts" do
    RegistrationPolicyAcceptance.create!(user: user, registration_policy_publication: current,
      kind: "privacy", document_version: current.privacy_version, accepted_at: Time.current)

    expect { record }.to raise_error(ActiveRecord::RecordNotUnique)
    expect(RegistrationPolicyAcceptance.where(user: user).pluck(:kind)).to eq([ "privacy" ])
  end

  it "prevents concurrent active publications and enforces evidence references and kinds in the database" do
    expect do
      RegistrationPolicyPublication.transaction(requires_new: true) { registration_policy_publications(:previous).update_columns(current: true) }
    end.to raise_error(ActiveRecord::RecordNotUnique)

    row = { user_id: user.id, registration_policy_publication_id: current.id, kind: "terms",
      document_version: current.terms_version, accepted_at: Time.current }
    [ row.merge(user_id: -1), row.merge(registration_policy_publication_id: -1) ].each do |invalid|
      expect do
        RegistrationPolicyAcceptance.transaction(requires_new: true) { RegistrationPolicyAcceptance.insert_all!([ invalid ]) }
      end.to raise_error(ActiveRecord::InvalidForeignKey)
    end
    expect do
      RegistrationPolicyAcceptance.transaction(requires_new: true) { RegistrationPolicyAcceptance.insert_all!([ row.merge(kind: "other") ]) }
    end.to raise_error(ActiveRecord::StatementInvalid, /registration_policy_acceptances_kind_known/)
  end

  it "stores an optional digest on User without changing legacy records or adding a plaintext column" do
    expect(user.password_digest).to be_nil
    user.update!(password_digest: input.password_digest)
    expect(BCrypt::Password.new(user.reload.password_digest)).to be_is_password(attributes[:password])
    expect(User.column_names).not_to include("password", "password_confirmation")
  end
end
