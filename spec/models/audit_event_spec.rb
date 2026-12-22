RSpec.describe AuditEvent, type: :model do
  let(:user) { User.create!(name: "Audit User", email: "audit-user@example.test", password: "synthetic login passphrase", confirmed_at: Time.current) }

  it "records an event with the default retention period" do
    event = AuditEvent.record!(action: "login_succeeded", target_user: user)

    expect(event).to be_persisted
    expect(event.category).to eq("security")
    expect(event.result).to eq("success")
    expect(event.expires_at).to be > event.occurred_at
  end

  it "reports expired records" do
    event = AuditEvent.record!(action: "login_failed", target_user: user, occurred_at: 2.days.ago, retention: 1.day)

    expect(event.expired?).to be(true)
    expect(AuditEvent.expired).to include(event)
  end

  it "reports active records" do
    event = AuditEvent.record!(action: "login_succeeded", target_user: user)

    expect(event.expired?).to be(false)
    expect(AuditEvent.active).to include(event)
  end

  it "purges expired records" do
    expired = AuditEvent.record!(action: "login_failed", target_user: user, occurred_at: 2.days.ago, retention: 1.day)
    active = AuditEvent.record!(action: "login_succeeded", target_user: user)

    AuditEvent.expired.delete_all

    expect(AuditEvent.exists?(expired.id)).to be(false)
    expect(AuditEvent.exists?(active.id)).to be(true)
  end

  it "purges expired records through the instance helper" do
    expired = AuditEvent.record!(action: "login_failed", target_user: user, occurred_at: 2.days.ago, retention: 1.day)

    expired.purge_expired!

    expect(AuditEvent.exists?(expired.id)).to be(false)
  end

  it "does not purge active records through the instance helper" do
    active = AuditEvent.record!(action: "login_succeeded", target_user: user)

    expect { active.purge_expired! }.not_to change(AuditEvent, :count)
    expect(AuditEvent.exists?(active.id)).to be(true)
  end
end
