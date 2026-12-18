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

  def confirm(token)
    Registration::Verification.confirm(token: token)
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
    [ nil, [], "bad", tampered, Registration::Token.for(intent, :other) ].each { |candidate| expect(confirm(candidate)).to eq(:failed) }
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

  it "consumes the token once, requires an active pending credential state and creates one welcome intent" do
    signup
    intent = RegistrationDelivery.sole
    token = Registration::Token.for(intent, :verify)
    expect(confirm(token)).to eq(:verified)
    expect(confirm(token)).to eq(:failed)
    expect(User.sole).not_to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome").sole.user).to eq(User.sole)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "rejects proof when the pending credential state is missing" do
    signup
    delivery = RegistrationDelivery.sole
    token = Registration::Token.for(delivery, :verify)
    delivery.user.update!(password_digest: nil)
    expect(confirm(token)).to eq(:failed)
    expect(delivery.user.reload).to be_registration_pending
    expect(delivery.reload.revoked_at).to be_nil
  end

  it "honors recipient limits after proof validation without consuming the token" do
    signup
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    expect(Registration::Verification.confirm(token: token) { |_| 60 }).to eq(:failed)
    expect(Registration::Verification.confirm(token: token) { |_| :unavailable }).to eq(:unavailable)
    expect(User.sole).to be_registration_pending
    expect(confirm(token)).to eq(:verified)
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
end
