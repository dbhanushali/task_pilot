RSpec.describe RegistrationPolicyAcceptance do
  let(:acceptance) { create(:registration_policy_acceptance) }

  it "records separate terms and privacy events for a user and publication" do
    publication = acceptance.registration_policy_publication
    privacy = create(:registration_policy_acceptance, :privacy, user: acceptance.user,
      registration_policy_publication: publication)
    expect(acceptance.reload).to have_attributes(kind: "terms", document_version: publication.terms_version)
    expect(privacy.reload).to have_attributes(kind: "privacy", document_version: publication.privacy_version)
    expect { create(:registration_policy_acceptance, user: acceptance.user, registration_policy_publication: publication) }
      .to raise_error(ActiveRecord::RecordNotUnique, /registration_policy_acceptances_event/)
  end

  it "permits another user or another publication for the same kind" do
    create(:registration_policy_acceptance, registration_policy_publication: acceptance.registration_policy_publication)
    create(:registration_policy_acceptance, user: acceptance.user)
    expect(described_class.where(kind: "terms").count).to eq(3)
  end

  { user: nil, registration_policy_publication: nil, kind: "other", document_version: " ", accepted_at: nil }.each do |field, value|
    it "rejects invalid #{field}" do
      record = build(:registration_policy_acceptance, field => value)
      expect(record).not_to be_valid
      expect(record.errors[field]).to be_present
    end
  end

  %i[user_id registration_policy_publication_id kind document_version accepted_at].each do |field|
    it "makes #{field} read-only after insertion" do
      expect { acceptance.public_send("#{field}=", nil) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    end
  end

  it "enforces both references and the event kind even for direct inserts" do
    row = acceptance.attributes.except("id")
    %w[user_id registration_policy_publication_id].each do |key|
      expect do
        described_class.transaction(requires_new: true) { described_class.insert_all!([ row.merge(key => -1) ]) }
      end.to raise_error(ActiveRecord::InvalidForeignKey)
    end
    expect { described_class.insert_all!([ row.merge("kind" => "other") ]) }
      .to raise_error(ActiveRecord::StatementInvalid, /registration_policy_acceptances_kind_known/)
  end
end
