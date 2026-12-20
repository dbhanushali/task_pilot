RSpec.describe TaskPilot::CompromisedPassword do
  it "detects common passwords" do
    expect(described_class.compromised?("password")).to be(true)
    expect(described_class.compromised?("PASSWORD")).to be(true)
  end

  it "does not flag a strong password" do
    expect(described_class.compromised?("synthetic login passphrase")).to be(false)
  end

  it "returns false for non-strings" do
    expect(described_class.compromised?(nil)).to be(false)
  end
end
