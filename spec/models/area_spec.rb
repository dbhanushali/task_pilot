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

  it "generates a unique area code" do
    organization = create(:organization)
    first = create(:area, organization: organization, name: "First")
    second = create(:area, organization: organization, name: "Second")
    expect(first.code).to eq("A001")
    expect(second.code).to eq("A002")
  end

  it "ignores malformed existing codes when generating the next code" do
    organization = create(:organization)
    first = create(:area, organization: organization, name: "First")
    first.update_column(:code, "invalid")
    second = create(:area, organization: organization, name: "Second")
    expect(second.code).to eq("A001")
  end

  it "preserves an explicitly provided area code" do
    area = build(:area, code: "A999")
    expect(area).to be_valid
    area.save!
    expect(area.code).to eq("A999")
  end

  it "requires a positive weight" do
    expect(build(:area, weight: 0)).not_to be_valid
    expect(build(:area, weight: -1)).not_to be_valid
    expect(build(:area, weight: nil)).not_to be_valid
    expect(build(:area, weight: 11)).not_to be_valid
  end

  it "normalizes the name" do
    area = create(:area, name: "  Focus  ")
    expect(area.reload.name).to eq("Focus")
  end

  it "reports active status" do
    area = create(:area)
    expect(area.active?).to be(true)
  end

  it "archives and unarchives" do
    area = create(:area)
    area.archive!
    expect(area.reload).to be_archived
    area.archive!
    expect(area.reload).to be_archived
    area.unarchive!
    expect(area.reload).not_to be_archived
    area.unarchive!
    expect(area.reload).not_to be_archived
  end

  it "raises when restoring a non-archived area" do
    area = create(:area)
    expect { area.restore_archived! }.to raise_error(ArgumentError)
  end

  it "soft deletes and restores" do
    area = create(:area)
    area.soft_delete!
    expect(area.reload).to be_deleted
    area.soft_delete!
    expect(area.reload).to be_deleted
    area.restore_deleted!
    expect(area.reload).not_to be_deleted
  end

  it "raises when restoring a non-deleted area" do
    area = create(:area)
    expect { area.restore_deleted! }.to raise_error(ArgumentError)
  end

  it "raises when restoring an expired area" do
    area = create(:area, deleted_at: 31.days.ago)
    expect { area.restore_deleted! }.to raise_error(ArgumentError)
  end

  it "purges deleted areas" do
    area = create(:area, deleted_at: Time.current)
    expect { area.purge! }.to change(Area.with_deleted, :count).by(-1)
  end

  it "raises when purging a non-deleted area" do
    area = create(:area)
    expect { area.purge! }.to raise_error(ArgumentError)
  end

  it "duplicates an area" do
    area = create(:area, name: "Original", weight: 2)
    copy = area.duplicate
    expect(copy.name).to eq("Copy of Original")
    expect(copy.weight.to_f).to eq(2.0)
  end

  it "merges areas and skips the target" do
    organization = create(:organization)
    target = create(:area, organization: organization, name: "Target")
    source = create(:area, organization: organization, name: "Source")
    Area.merge!(target: target, sources: [ target, source ])
    source.reload
    expect(source.deleted_at).to be_present
    expect(source.merged_into_id).to eq(target.id)
    target.reload
    expect(target.deleted_at).to be_nil
  end

  it "requires a merge target" do
    area = create(:area)
    expect { Area.merge!(target: nil, sources: [ area ]) }.to raise_error(ArgumentError)
  end

  it "requires merge sources" do
    target = create(:area)
    expect { Area.merge!(target: target, sources: []) }.to raise_error(ArgumentError)
  end
end
