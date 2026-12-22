RSpec.describe Authentication::SignIn do
  let(:email) { "pilot+login@example.test" }
  let(:password) { "synthetic login passphrase" }
  let(:attributes) { { "email" => email, "password" => password } }

  def create_identity(**overrides)
    User.create!(name: "Pilot User", email: email, password: password, confirmed_at: Time.current, **overrides)
  end

  it "authenticates a confirmed active identity using canonical email matching" do
    user = create_identity

    result = described_class.call(attributes.merge("email" => "  PILOT+LOGIN@Example.Test "))

    expect(result.status).to eq(:authenticated)
    expect(result.user).to eq(user)
    expect(result.errors).to be_empty
  end

  it "returns input errors without querying identities" do
    expect(User).not_to receive(:where)
    result = described_class.call(email: email)

    expect(result.status).to eq(:invalid_input)
    expect(result.user).to be_nil
    expect(result.errors).to eq(input: :invalid_keys)
  end

  it "rejects a wrong password for an existing identity" do
    create_identity

    result = described_class.call(attributes.merge("password" => "incorrect synthetic phrase"))

    expect(result).to eq(described_class::INVALID_CREDENTIALS)
  end

  it "performs the dummy password derivation for unknown and passwordless identities" do
    User.create!(name: "Pilot User", email: "passwordless@example.test", confirmed_at: Time.current)
    allow(Registration::PasswordDigest).to receive(:matches?).and_call_original

    [ attributes, attributes.merge("email" => "passwordless@example.test") ].each do |payload|
      expect(described_class.call(payload)).to eq(described_class::INVALID_CREDENTIALS)
    end
    expect(Registration::PasswordDigest).to have_received(:matches?)
      .with(described_class::DUMMY_DIGEST, password).twice
  end

  it "rejects pending and retired identities with valid passwords" do
    pending = create_identity(email: "pending@example.test", registration_pending: true)
    retired = create_identity(email: "retired@example.test", registration_retired_at: Time.current)

    [ pending, retired ].each do |user|
      expect(user.valid_password?(password)).to be(true)
      expect(user.active_for_authentication?).to be(false)
      result = described_class.call(attributes.merge("email" => user.email))
      expect(result).to eq(described_class::INVALID_CREDENTIALS)
    end
  end

  it "rejects deactivated and suspended identities with valid passwords" do
    deactivated = create_identity(email: "deactivated@example.test", deactivated_at: Time.current)
    suspended = create_identity(email: "suspended@example.test", suspended_at: Time.current)

    [ deactivated, suspended ].each do |user|
      expect(user.valid_password?(password)).to be(true)
      expect(user.active_for_authentication?).to be(false)
      result = described_class.call(attributes.merge("email" => user.email))
      expect(result).to eq(described_class::INVALID_CREDENTIALS)
    end
  end

  it "returns an unconfirmed status only after a valid password" do
    unconfirmed = create_identity(email: "unconfirmed@example.test", confirmed_at: nil)

    expect(unconfirmed.valid_password?(password)).to be(true)
    result = described_class.call(attributes.merge("email" => unconfirmed.email))
    expect(result.status).to eq(:unconfirmed)
    expect(result.user).to be_nil
    expect(result.errors).to be_empty

    result = described_class.call(attributes.merge("email" => unconfirmed.email, "password" => "incorrect synthetic phrase"))
    expect(result).to eq(described_class::INVALID_CREDENTIALS)
  end

  it "temporarily locks an account after repeated failed passwords" do
    user = create_identity
    (Authentication::SignIn::MAX_FAILED_ATTEMPTS).times do
      expect(described_class.call(attributes.merge("password" => "incorrect synthetic phrase"))).to eq(described_class::INVALID_CREDENTIALS)
    end

    expect(user.reload.access_locked?).to be(true)
    expect(described_class.call(attributes).status).to eq(:locked)

    user.update!(locked_at: 1.hour.ago, locked_until: 1.second.ago)
    expect(described_class.call(attributes).status).to eq(:authenticated)
    expect(user.reload.access_locked?).to be(false)
    expect(user.failed_attempts).to eq(0)
  end
end
