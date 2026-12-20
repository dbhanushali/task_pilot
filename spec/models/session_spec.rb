RSpec.describe Session do
  include ActiveSupport::Testing::TimeHelpers
  let(:user) { create(:user) }
  let(:request) do
    instance_double(ActionDispatch::Request, user_agent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120.0 Safari/537.36", remote_ip: "198.51.100.10")
  end

  it "creates a session with a digest and metadata" do
    record, raw = described_class.create_for(user, request)
    expect(record.user).to eq(user)
    expect(record.token_digest).to eq(described_class.digest(raw))
    expect(record.user_agent).to include("Chrome")
    expect(record.ip_address).to eq("198.51.100.10")
    expect(record).to be_active
  end

  it "finds an active session by id and token" do
    record, raw = described_class.create_for(user, request)
    found = described_class.find_active(record.id, raw)
    expect(found).to eq(record)
  end

  it "does not find a revoked session" do
    record, raw = described_class.create_for(user, request)
    record.revoke!
    expect(described_class.find_active(record.id, raw)).to be_nil
  end

  it "does not find an expired session" do
    record, raw = described_class.create_for(user, request)
    record.update!(expires_at: 1.second.ago)
    expect(described_class.find_active(record.id, raw)).to be_nil
  end

  it "does not find an inactive session" do
    record, raw = described_class.create_for(user, request)
    record.update!(last_activity_at: 1.hour.ago)
    expect(described_class.find_active(record.id, raw)).to be_nil
  end

  it "does not find a missing session" do
    expect(described_class.find_active(999_999, "token")).to be_nil
  end

  it "does not find a session with the wrong token" do
    record, _raw = described_class.create_for(user, request)
    expect(described_class.find_active(record.id, "wrong")).to be_nil
  end

  it "reports expired? for absolute or inactivity expiry" do
    record, _raw = described_class.create_for(user, request)
    record.update!(expires_at: 1.second.ago)
    expect(record.expired?).to be(true)
    record.update!(expires_at: 1.hour.from_now, last_activity_at: 1.hour.ago)
    expect(record.expired?).to be(true)
  end

  it "revokes only once" do
    record, _raw = described_class.create_for(user, request)
    record.revoke!
    revoked_at = record.revoked_at
    record.revoke!
    expect(record.reload.revoked_at).to eq(revoked_at)
  end

  it "touches activity only after the throttle interval" do
    record, _raw = described_class.create_for(user, request)
    original = record.last_activity_at
    travel_to(original + 30.seconds) do
      record.touch!
      expect(record.reload.last_activity_at).to eq(original)
    end
    travel_to(original + 2.minutes) do
      record.touch!
      expect(record.reload.last_activity_at).to be > original
    end
  end

  it "parses device information from the user agent" do
    record, _raw = described_class.create_for(user, request)
    expect(record.device_browser).to eq("Chrome")
    expect(record.device_os).to eq("Macintosh")
    expect(record.device_name).to eq("Chrome on Macintosh")
  end

  it "returns unknown device information for a blank user agent" do
    blank_request = instance_double(ActionDispatch::Request, user_agent: nil, remote_ip: "198.51.100.10")
    record, _raw = described_class.create_for(user, blank_request)
    expect(record.device_browser).to eq("Unknown browser")
    expect(record.device_os).to eq("Unknown operating system")
  end

  it "returns only active sessions in the active scope" do
    active, _raw = described_class.create_for(user, request)
    revoked, _raw2 = described_class.create_for(user, request)
    revoked.revoke!
    expired, _raw3 = described_class.create_for(user, request)
    expired.update!(expires_at: 1.second.ago)

    expect(described_class.active).to contain_exactly(active)
  end
end
