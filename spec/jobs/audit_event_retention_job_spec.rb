RSpec.describe AuditEventRetentionJob, type: :job do
  let(:user) { User.create!(name: "Retention User", email: "retention-user@example.test", password: "synthetic login passphrase", confirmed_at: Time.current) }

  it "deletes expired audit records" do
    expired = AuditEvent.record!(action: "login_failed", target_user: user, occurred_at: 2.days.ago, retention: 1.day)
    active = AuditEvent.record!(action: "login_succeeded", target_user: user)

    described_class.perform_now

    expect(AuditEvent.exists?(expired.id)).to be(false)
    expect(AuditEvent.exists?(active.id)).to be(true)
  end
end
