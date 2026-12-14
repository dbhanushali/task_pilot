RSpec.describe RegistrationDelivery do
  include ActiveSupport::Testing::TimeHelpers

  around { |example| freeze_time { example.run } }

  it "issues an immediately available verification for the configured lifetime" do
    user = create(:user, :pending)
    allow(Rails.configuration.x.registration).to receive(:expiry_seconds).and_return(7200)
    delivery = described_class.issue!(user: user, kind: "verification")

    expect(delivery.reload).to have_attributes(user: user, email: user.email, kind: "verification",
      available_at: Time.current, created_at: Time.current, expires_at: 2.hours.from_now)
    expect(delivery.nonce).to match(/\A[0-9a-f]{48}\z/)
  end

  it "issues a welcome message for seven days" do
    user = create(:user, :verified)
    delivery = described_class.issue!(user: user, kind: "welcome")
    expect(delivery.reload).to have_attributes(user: user, email: user.email, expires_at: 7.days.from_now)
  end

  it "selects only outstanding deliveries from availability up to but excluding expiry" do
    ready = create(:registration_delivery, available_at: Time.current)
    create(:registration_delivery, available_at: 1.second.from_now)
    create(:registration_delivery, expires_at: Time.current)
    create(:registration_delivery, revoked_at: Time.current)
    create(:registration_delivery, delivered_at: Time.current)

    expect(described_class.ready(Time.current)).to contain_exactly(ready)
  end

  it "requires an unchanged delivery address, an unexpired event and no revocation" do
    delivery = build(:registration_delivery)
    user = delivery.user
    expect(delivery.current_for?(user, Time.current)).to be(true)
    expect(delivery.current_for?(user, delivery.expires_at)).to be(false)
    user.email = delivery.email.swapcase
    expect(delivery.current_for?(user, Time.current)).to be(false)
    user.email = delivery.email
    delivery.revoked_at = Time.current
    expect(delivery.current_for?(user, Time.current)).to be(false)
  end

  it "switches from verification to welcome when registration completes" do
    verification = build(:registration_delivery)
    user = verification.user
    welcome = build(:registration_delivery, :welcome, user: user)
    expect(welcome.current_for?(user, Time.current)).to be(false)
    user.registration_pending = false
    user.email_verified_at = Time.current
    expect(verification.current_for?(user, Time.current)).to be(false)
    expect(welcome.current_for?(user, Time.current)).to be(true)
  end

  it "does not treat a non-pending unverified identity as welcome-eligible" do
    user = create(:user, registration_pending: false, email_verified_at: nil)
    welcome = build(:registration_delivery, :welcome, user: user, email: user.email)

    expect(welcome.current_for?(user, Time.current)).to be(false)

    user.update!(email_verified_at: Time.current)
    expect(welcome.current_for?(user, Time.current)).to be(true)
  end

  it "requires a recipient" do
    expect(build(:registration_delivery, user: nil, email: "test@example.test")).not_to be_valid
  end

  it "requires a persisted recipient even for direct inserts" do
    attributes = build(:registration_delivery).attributes.except("id", "created_at", "updated_at")
    expect { described_class.insert_all!([ attributes.merge("user_id" => -1) ]) }
      .to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "allows a replacement verification only after revocation" do
    first = create(:registration_delivery)
    expect do
      described_class.transaction(requires_new: true) { create(:registration_delivery, user: first.user) }
    end.to raise_error(ActiveRecord::RecordNotUnique, /live_verification/)
    first.update!(revoked_at: Time.current)
    expect(create(:registration_delivery, user: first.user)).to be_persisted
  end

  it "prevents duplicate welcome messages even after delivery" do
    first = create(:registration_delivery, :welcome, delivered_at: Time.current)
    expect { create(:registration_delivery, :welcome, user: first.user) }
      .to raise_error(ActiveRecord::RecordNotUnique, /one_welcome/)
  end

  it "rejects reuse of a nonce across recipients" do
    first = create(:registration_delivery)
    expect { create(:registration_delivery, nonce: first.nonce) }
      .to raise_error(ActiveRecord::RecordNotUnique, /index_registration_deliveries_on_nonce/)
  end

  it "rejects unsupported message kinds in PostgreSQL" do
    expect { create(:registration_delivery, kind: "other") }
      .to raise_error(ActiveRecord::StatementInvalid, /registration_deliveries_kind_known/)
  end
end
