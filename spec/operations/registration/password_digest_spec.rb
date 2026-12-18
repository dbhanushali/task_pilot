RSpec.describe Registration::PasswordDigest do
  let(:password) { "synthetic digest phrase" }

  it "rejects invalid password inputs without hashing" do
    digest = described_class.create(password)
    [ nil, 123, "", "short\0value", "a" * (Registration::Input::MAX_PASSWORD_LENGTH + 1),
      password.encode(Encoding::UTF_16LE) ].each do |candidate|
      expect(described_class.matches?(digest, candidate)).to be(false)
    end
  end

  it "verifies legacy bcrypt digests within the hasher byte limit" do
    original = "a" * 72
    digest = BCrypt::Password.create(original).to_s
    expect(described_class.matches?(digest, original)).to be(true)
    expect(described_class.matches?(digest, "#{original}x")).to be(false)
  end

  it "returns false for a corrupt digest" do
    expect(described_class.matches?("not a digest", password)).to be(false)
  end
end
