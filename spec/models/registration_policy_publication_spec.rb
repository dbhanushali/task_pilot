RSpec.describe RegistrationPolicyPublication do
  [ [], [ :previous ] ].each do |traits|
    it "varies the #{traits.first || :current} policy text while preserving its versions" do
      first, second = build_list(:registration_policy_publication, 2, *traits)

      expect(first.terms_text).not_to eq(second.terms_text)
      expect(first.privacy_text).not_to eq(second.privacy_text)
      expect(first).to have_attributes(terms_version: second.terms_version,
        privacy_version: second.privacy_version, current: traits.empty?)
    end
  end

  %i[terms_version terms_text privacy_version privacy_text approved_at].each do |field|
    it "requires #{field} and protects it after publication" do
      record = build(:registration_policy_publication, field => nil)
      expect(record).not_to be_valid
      expect(record.errors[field]).to be_present

      publication = create(:registration_policy_publication)
      expect { publication.public_send("#{field}=", nil) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    end
  end

  it "includes the approval instant and excludes withdrawn and future documents" do
    now = Time.current.change(usec: 0)
    approved = create(:registration_policy_publication, approved_at: now)
    create(:registration_policy_publication, :previous, withdrawn_at: now)
    create(:registration_policy_publication, :previous, approved_at: now + 1.second)
    expect(described_class.approved(now)).to contain_exactly(approved)
    expect(described_class.current!).to eq(approved)
    expect(approved.revision).to eq(%("registration-policies-#{approved.id}"))
  end

  it "rejects missing, inactive, future, withdrawn and invalid current documents" do
    expect { described_class.current! }.to raise_error(described_class::Unavailable)
    publication = create(:registration_policy_publication, :previous)
    expect { described_class.current! }.to raise_error(described_class::Unavailable)
    row = described_class.where(id: publication.id)
    row.update_all(current: true, approved_at: 1.day.from_now)
    expect { described_class.current! }.to raise_error(described_class::Unavailable)
    row.update_all(approved_at: 1.day.ago, withdrawn_at: Time.current)
    expect { described_class.current! }.to raise_error(described_class::Unavailable)
    row.update_all(withdrawn_at: nil, privacy_text: " ")
    expect { described_class.current! }.to raise_error(described_class::Unavailable)
  end

  it "prevents two current publications in PostgreSQL" do
    create(:registration_policy_publication)
    other = create(:registration_policy_publication, :previous)
    expect { other.update_columns(current: true) }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
