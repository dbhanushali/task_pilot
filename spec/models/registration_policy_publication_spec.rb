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
end
