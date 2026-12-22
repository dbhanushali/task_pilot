RSpec.describe SecurityMailer, type: :mailer do
  let(:user) do
    User.new(name: "User", email: "user@example.test")
  end

  let(:session_record) do
    Session.new(user: user, user_agent: "Mozilla/5.0", ip_address: "127.0.0.1")
  end

  it "sends password changed notification" do
    mail = described_class.password_changed(user)
    expect(mail.to).to eq([ "user@example.test" ])
    expect(mail.subject).to include("password")
  end

  it "sends sessions revoked notification" do
    mail = described_class.sessions_revoked(user, count: 2)
    expect(mail.to).to eq([ "user@example.test" ])
  end

  it "sends new device login notification" do
    mail = described_class.new_device_login(user, session_record)
    expect(mail.to).to eq([ "user@example.test" ])
  end

  it "sends suspicious login notification" do
    mail = described_class.suspicious_login(user, session_record)
    expect(mail.to).to eq([ "user@example.test" ])
  end

  it "sends account deactivated notification" do
    mail = described_class.account_deactivated(user)
    expect(mail.to).to eq([ "user@example.test" ])
  end

  it "sends account suspended notification" do
    mail = described_class.account_suspended(user)
    expect(mail.to).to eq([ "user@example.test" ])
  end
end
