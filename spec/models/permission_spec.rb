RSpec.describe Permission do
  it "requires unique name and resource/action pair" do
    described_class.create!(name: "tasks:read", resource: "tasks", action: "read")
    expect { described_class.create!(name: "tasks:read", resource: "tasks", action: "read") }.to raise_error(ActiveRecord::RecordInvalid)
    expect { described_class.create!(name: "tasks:create", resource: "tasks", action: "read") }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it "validates required fields" do
    record = described_class.new
    expect(record).not_to be_valid
    expect(record.errors[:name]).to be_present
    expect(record.errors[:resource]).to be_present
    expect(record.errors[:action]).to be_present
  end
end
