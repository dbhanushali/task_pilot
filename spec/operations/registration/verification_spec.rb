RSpec.describe "Registration verification" do
  include ActiveSupport::Testing::TimeHelpers

  let(:password) { "synthetic verification phrase" }
  let(:email) { "verifier+signup@example.test" }
  let(:attributes) do
    { name: "Verification Tester", organization_name: "Verification Lab", email: email,
      password: password, password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
  end
  let!(:publication) { create(:registration_policy_publication) }

  def signup
    Registration::Signup.call(attributes, revision: publication.revision)
  end

  def confirm(token, password: self.password)
    Registration::Verification.confirm(token: token, password: password)
  end

  it "creates exactly one transactional verification intent and never queues credentials" do
    expect { signup }.to change { RegistrationDelivery.count }.by(1)
    expect { signup }.not_to change { RegistrationDelivery.count }
    intent = RegistrationDelivery.sole
    expect(intent).to have_attributes(kind: "verification", user: User.sole, email: email)
    expect(intent.expires_at - intent.created_at).to be_within(0.1).of(24.hours)
    expect(intent.attributes.values).not_to include(Registration::Token.for(intent, :verify), password)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "rolls back signup if the verification outbox write fails" do
    allow(RegistrationDelivery).to receive(:issue!).and_wrap_original do |operation, **attributes|
      operation.call(**attributes)
      raise "intent failed"
    end

    expect { expect { signup }.to raise_error("intent failed") }.not_to change { [ User.count, Organization.count, RegistrationDelivery.count ] }
  end

  it "allows a resend at 60 seconds and invalidates the original token" do
    freeze_time do
      signup
      original = RegistrationDelivery.sole
      original_token = Registration::Token.for(original, :verify)
      travel 59.seconds
      expect { expect(Registration::Verification.resend(email.upcase)).to eq(:accepted) }.not_to change { RegistrationDelivery.count }
      travel 1.second
      expect { expect(Registration::Verification.resend(email.upcase)).to eq(:accepted) }.to change { RegistrationDelivery.count }.by(1)
      expect(original.reload.revoked_at).to be_present
      expect(confirm(original_token)).to eq(:failed)
      expect(confirm(Registration::Token.for(RegistrationDelivery.last, :verify))).to eq(:verified)
    end
  end

  it "returns the same resend result for missing, malformed, unknown and established addresses" do
    User.create!(name: "Established", email: email)
    expect do
      [ nil, {}, "unexpected", "unknown@example.test", email ].each do |address|
        expect(Registration::Verification.resend(address)).to eq(:accepted)
      end
    end.not_to change { RegistrationDelivery.count }
  end

  it "issues a first delivery for a pending signup created before the outbox existed" do
    user = User.create!(name: "Legacy pending user", email: email,
      password_digest: BCrypt::Password.create(password), registration_pending: true)
    expect(Registration::Verification.resend(email)).to eq(:accepted)
    expect(RegistrationDelivery.sole.user).to eq(user)
  end

  it "restores the old token when replacement creation fails inside a caller transaction" do
    freeze_time do
      signup
      original = RegistrationDelivery.sole
      travel 60.seconds
      allow(RegistrationDelivery).to receive(:issue!).and_raise("replacement failed")

      User.transaction(requires_new: true) do
        expect { Registration::Verification.resend(email) }.to raise_error("replacement failed")
        expect(original.reload.revoked_at).to be_nil
      end
    end
  end

  it "binds tokens to their purpose and the exact address and rejects tampering" do
    signup
    intent = RegistrationDelivery.sole
    token = Registration::Token.for(intent, :verify)
    tampered = token.sub(/.$/) { |last| last == "0" ? "1" : "0" }
    [ nil, [], "bad", tampered, Registration::Token.for(intent, :cancel) ].each { |candidate| expect(confirm(candidate)).to eq(:failed) }
    intent.user.update!(email: email.upcase)
    expect(confirm(token)).to eq(:failed)
    expect(intent.user.reload).to be_registration_pending
    expect(RegistrationDelivery.count).to eq(1)
  end

  [ -1, 0, 1 ].each do |offset|
    it "enforces the expiration boundary at offset #{offset} seconds" do
      freeze_time do
        signup
        delivery = RegistrationDelivery.sole
        travel_to(delivery.expires_at + offset.seconds)
        expect(confirm(Registration::Token.for(delivery, :verify))).to eq(offset.negative? ? :verified : :failed)
        expect(User.sole.registration_pending?).to eq(!offset.negative?)
      end
    end
  end

  it "requires the exact password, consumes the token once and creates one welcome intent" do
    signup
    intent = RegistrationDelivery.sole
    token = Registration::Token.for(intent, :verify)
    expect(confirm(token, password: nil)).to eq(:failed)
    expect(confirm(token, password: password + " ")).to eq(:failed)
    expect(confirm(token)).to eq(:verified)
    expect(confirm(token)).to eq(:failed)
    expect(User.sole).not_to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome").sole.user).to eq(User.sole)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "checks every byte of a long password at confirmation" do
    original = "🌿" * 127 + "🌲"
    Registration::Signup.call(attributes.merge(password: original, password_confirmation: original), revision: publication.revision)
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    expect(confirm(token, password: "🌿" * 128)).to eq(:failed)
    expect(confirm(token, password: original + "x")).to eq(:failed)
    expect(confirm(token, password: original)).to eq(:verified)
  end

  it "keeps the bcrypt cap for pending registrations predating screening" do
    signup
    original = "a" * 72
    User.sole.update!(password_digest: BCrypt::Password.create(original))
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    expect(confirm(token, password: original + "x")).to eq(:failed)
    expect(confirm(token, password: original)).to eq(:verified)
  end

  it "rejects unsupported password encodings and corrupt digests without raising" do
    signup
    delivery = RegistrationDelivery.sole
    token = Registration::Token.for(delivery, :verify)
    expect(confirm(token, password: password.encode(Encoding::UTF_16LE))).to eq(:failed)
    delivery.user.update!(password_digest: "invalid digest")
    expect(confirm(token)).to eq(:failed)
    expect(confirm("#{'f' * 48}.#{'0' * 64}")).to eq(:failed)
    expect(User.sole).to be_registration_pending
  end

  it "limits password guesses across resends and releases the limit at the window boundary" do
    freeze_time do
      signup
      token = Registration::Token.for(RegistrationDelivery.sole, :verify)
      5.times { expect(confirm(token, password: "incorrect")).to eq(:failed) }
      travel 60.seconds
      Registration::Verification.resend(email)
      token = Registration::Token.for(RegistrationDelivery.last, :verify)
      expect(confirm(token)).to eq(:failed)
      travel 14.minutes
      expect(confirm(token)).to eq(:verified)
    end
  end

  it "rolls back verification and token consumption when the welcome intent cannot be written" do
    signup
    delivery = RegistrationDelivery.sole
    token = Registration::Token.for(delivery, :verify)
    allow(RegistrationDelivery).to receive(:issue!).with(user: User.sole, kind: "welcome").and_raise("welcome failed")
    User.transaction(requires_new: true) do
      expect { confirm(token) }.to raise_error("welcome failed")
      expect(User.sole).to be_registration_pending
      expect(delivery.reload.revoked_at).to be_nil
      expect(RegistrationDelivery.count).to eq(1)
    end
  end

  it "lets a mailbox recipient invalidate an unrequested signup without activating it" do
    signup
    delivery = RegistrationDelivery.sole
    token = Registration::Token.for(delivery, :cancel)
    expect(Registration::Verification.cancel(token: Registration::Token.for(delivery, :verify))).to eq(:accepted)
    expect(User.sole.password_digest).to be_present
    expect(Registration::Verification.cancel(token: token)).to eq(:accepted)
    expect(Registration::Verification.cancel(token: token)).to eq(:accepted)
    expect(User.sole).to be_registration_pending
    expect(User.sole.password_digest).to be_nil
    expect(confirm(Registration::Token.for(delivery, :verify))).to eq(:failed)
    expect { Registration::Verification.resend(email) }.not_to change { RegistrationDelivery.count }
  end
end
