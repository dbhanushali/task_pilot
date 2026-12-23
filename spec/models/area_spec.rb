RSpec.describe Area do
  it "belongs to an organization" do
    area = create(:area)
    expect(area.organization).to be_present
  end

  it "requires a name" do
    expect(build(:area, name: "  ")).not_to be_valid
  end

  it "limits the name to 100 characters" do
    expect(build(:area, name: "a" * 101)).not_to be_valid
  end

  it "requires a positive weight" do
    expect(build(:area, weight: 0)).not_to be_valid
    expect(build(:area, weight: -1)).not_to be_valid
  end

  it "normalizes the name" do
    area = create(:area, name: "  Focus  ")
    expect(area.reload.name).to eq("Focus")
  end
end
