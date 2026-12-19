RSpec.describe "Registration delivery" do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) do
    User.create!(name: "Mailbox Tester", email: "mailbox+signup@example.test",
      password_digest: BCrypt::Password.create("synthetic delivery phrase"), registration_pending: true)
  end
  let(:settings) { Rails.configuration.x.registration }

  around do |example|
    origin, sender = settings.origin, settings.from
    settings.origin = "https://accounts.example.test"
    settings.from = "registration@example.test"
    ActionMailer::Base.deliveries.clear
    example.run
  ensure
    settings.origin = origin
    settings.from = sender
    ActionMailer::Base.deliveries.clear
  end

  it "sends only through the test transport with a one-click anchor and no cancellation or sensitive notification" do
    delivery = RegistrationDelivery.issue!(user: user, kind: "verification")
    token = Registration::Token.for(delivery, :verify)
    observed = []
    subscriber = ->(*args) { observed << args.last }
    ActiveSupport::Notifications.subscribed(subscriber, "deliver.action_mailer") do
      RegistrationDeliveryJob.perform_now
      RegistrationDeliveryJob.perform_now
    end

    message = ActionMailer::Base.deliveries.sole
    expect(message.to).to eq([ user.email ])
    expect(message.text_part.decoded).to include("https://accounts.example.test/register/verify/#{token}")
    html = Nokogiri::HTML(message.html_part.decoded)
    anchor = html.at_css("a")
    expect(anchor.text).to eq("Click here to verify")
    expect(anchor["href"]).to eq("https://accounts.example.test/register/verify/#{token}")
    expect([ message.text_part.decoded, message.html_part.decoded ].join).not_to include(
      "?token=", "#token=", "#cancel=", "cancellation", "original password")
    expect(observed).to be_empty
    expect(delivery.reload.delivered_at).to be_present
  end

  it "recovers from a transport error without logging its message or changing the message identifier" do
    freeze_time do
      delivery = RegistrationDelivery.issue!(user: user, kind: "verification")
      observed_ids = []
      allow(RegistrationMailer).to receive(:deliver_record!).and_wrap_original do |operation, record|
        observed_ids << RegistrationMailer.with(delivery: record).registration_message.message.message_id
        raise "transport exposes credential" if observed_ids.one?
        operation.call(record)
      end
      allow(Rails.logger).to receive(:warn).and_call_original
      RegistrationDeliveryJob.perform_now
      expect(delivery.reload.delivered_at).to be_nil
      expect(delivery.available_at).to eq(1.minute.from_now)
      expect(Rails.logger).not_to have_received(:warn).with(/transport exposes credential/)
      RegistrationDeliveryJob.perform_now
      expect(observed_ids.size).to eq(1)

      travel 1.minute
      RegistrationDeliveryJob.perform_now
      expect(ActionMailer::Base.deliveries.sole.message_id).to eq(observed_ids.first)
      expect(observed_ids.uniq.size).to eq(1)
      expect(delivery.reload.delivered_at).to be_present
    end
  end

  it "skips expired, revoked, and mismatched or ineligible delayed records" do
    old = RegistrationDelivery.issue!(user: user, kind: "verification")
    old.update!(expires_at: 1.second.ago)
    RegistrationDeliveryJob.perform_now
    expect(ActionMailer::Base.deliveries).to be_empty
    old.update!(revoked_at: Time.current)
    revoked = RegistrationDelivery.issue!(user: user, kind: "verification")
    revoked.update!(revoked_at: Time.current)
    mismatched = RegistrationDelivery.issue!(user: user, kind: "verification")
    user.update!(email: "changed@example.test")
    pending_welcome = RegistrationDelivery.issue!(user: user, kind: "welcome")

    RegistrationDeliveryJob.perform_now
    expect(ActionMailer::Base.deliveries).to be_empty
    expect(mismatched.reload.revoked_at).to be_present
    expect(pending_welcome.reload.revoked_at).to be_present
  end

  it "delivers a welcome for a confirmed address without a verification link" do
    user.update!(registration_pending: false, email_verified_at: Time.current)
    event = RegistrationDelivery.issue!(user: user, kind: "welcome")
    RegistrationDeliveryJob.perform_now
    expect(ActionMailer::Base.deliveries.sole.body.decoded).not_to include("/register/verify/")
    expect(ActionMailer::Base.deliveries.sole.body.decoded).not_to include("sign in")
    expect(event.reload.delivered_at).to be_present
  end

  it "leaves an already claimed delivery for the active worker" do
    record = RegistrationDelivery.issue!(user: user, kind: "verification")
    record.update!(available_at: 1.minute.from_now)
    job = RegistrationDeliveryJob.new

    expect(RegistrationMailer).not_to receive(:deliver_record!)
    job.send(:dispatch, record.id)
    expect(record.reload.delivered_at).to be_nil
  end

  it "does not mark disabled mail delivery as successful" do
    record = RegistrationDelivery.issue!(user: user, kind: "verification")
    allow(RegistrationMailer).to receive(:perform_deliveries).and_return(false)

    RegistrationDeliveryJob.perform_now
    expect(ActionMailer::Base.deliveries).to be_empty
    expect(record.reload.delivered_at).to be_nil
  end

  it "fails closed for missing, malformed, or untrusted origin and sender settings" do
    record = RegistrationDelivery.issue!(user: user, kind: "verification")
    [ nil, "not a url", "http://accounts.example.test", "https://user@accounts.example.test", "https://accounts.example.test/path",
     "https://accounts.example.test?x=y", "https://accounts.example.test/#bad" ].each do |origin|
      settings.origin = origin
      expect { RegistrationMailer.deliver_record!(record) }.to raise_error(RegistrationMailer::ConfigurationError)
    end
    settings.origin = "https://accounts.example.test/"
    settings.from = "spoof@example.test,second@example.test"
    expect { RegistrationMailer.deliver_record!(record) }.to raise_error(RegistrationMailer::ConfigurationError)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "restricts loopback HTTP links and the preview transport to development" do
    settings.origin = "http://127.0.0.1:3000"
    allow(RegistrationMailer).to receive(:delivery_method).and_return(:letter_opener)
    expect { RegistrationMailer.validate_configuration! }.to raise_error(RegistrationMailer::ConfigurationError)
    allow(Rails.env).to receive(:development?).and_return(true)
    expect(RegistrationMailer.validate_configuration!.host).to eq("127.0.0.1")
    %w[http://localhost.attacker.test http://localhost:3000/path http://user@localhost http://localhost:0].each do |origin|
      settings.origin = origin
      expect { RegistrationMailer.validate_configuration! }.to raise_error(RegistrationMailer::ConfigurationError)
    end
  end
end
