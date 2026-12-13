RSpec.describe TaskPilot::Identity::EmailAddress do
  describe ".canonical" do
    it "trims surrounding whitespace and lowercases both parts" do
      expect(described_class.canonical("  Ada.Lovelace@Example.COM \n")).to eq("ada.lovelace@example.com")
    end

    it "preserves dots and plus tags instead of folding provider aliases" do
      expect(described_class.canonical("Ada.Lovelace+task@example.com")).to eq("ada.lovelace+task@example.com")
    end

    it "is idempotent" do
      once = described_class.canonical(" Ada@Example.com ")

      expect(described_class.canonical(once)).to eq(once)
    end

    it "treats a missing value as empty" do
      expect(described_class.canonical(nil)).to eq("")
    end
  end
end
