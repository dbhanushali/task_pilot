require "net/smtp"

RSpec.describe "Registration infrastructure" do
  include ActiveSupport::Testing::TimeHelpers

  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:settings) { Rails.configuration.x.registration }
  let(:smtp) { instance_double(Net::SMTP) }
  let(:options) do
    { address: "smtp.example.test", port: 587, domain: "accounts.example.test", authentication: :plain,
      user_name: "test-sender", password: "synthetic-secret", enable_starttls: true, openssl_verify_mode: "peer",
      open_timeout: 5, read_timeout: 5 }
  end

  before do
    create(:registration_policy_publication)
    allow(Rails).to receive(:cache).and_return(cache)
    allow(Rails.env).to receive(:local?).and_return(false)
    allow(settings).to receive(:origin).and_return("https://accounts.example.test")
    allow(settings).to receive(:from).and_return("sender@example.test")
    allow(RegistrationMailer).to receive(:delivery_method).and_return(:smtp)
    allow(RegistrationMailer).to receive(:smtp_settings).and_return(options)
    allow(Net::SMTP).to receive(:new).and_return(smtp)
    allow(smtp).to receive(:open_timeout=).with(5)
    allow(smtp).to receive(:read_timeout=).with(5)
    allow(smtp).to receive(:start).and_yield(smtp)
    allow(smtp).to receive(:mailfrom).with("sender@example.test")
    allow(smtp).to receive(:rset)
    allow(SolidQueue::RecurringTask).to receive(:exists?).with(key: "dispatch_registration_deliveries").and_return(true)
  end

  it "checks the envelope sender without a recipient or message and closes on sender rejection" do
    RegistrationDeliveryJob.perform_now
    expect(smtp).to have_received(:mailfrom).with("sender@example.test").ordered
    expect(smtp).to have_received(:rset).ordered
    allow(smtp).to receive(:mailfrom).and_raise(Net::SMTPFatalError, "private diagnostic")
    RegistrationDeliveryJob.perform_now
    expect(Registration::Readiness.ready?).to be(false)
  end

  it "does not let one permanently rejected message close signup for every recipient" do
    record = create(:registration_delivery)
    allow(RegistrationMailer).to receive(:deliver_record!).and_raise(Net::SMTPFatalError, "private diagnostic")
    RegistrationDeliveryJob.perform_now
    expect(Registration::Readiness.ready?).to be(true)
    expect(record.reload.delivered_at).to be_nil
    expect(RegistrationDelivery.ready(2.minutes.from_now)).to be_empty
  end

  it "opens only after a worker check and delivers a usable verification link via test mail", type: :request do
    allow(RegistrationMailer).to receive(:delivery_methods).and_return({ smtp: Mail::TestMailer })
    password = "synthetic integration phrase"
    fields = { name: "Test", organization_name: "Workspace", email: "mailbox@example.test",
      password: password, password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
    headers = { "If-Match" => RegistrationPolicyPublication.sole.revision }
    post "/api/v1/registrations", params: fields, as: :json, headers: headers
    expect(response).to have_http_status(:service_unavailable)
    expect(User.count).to eq(0)
    RegistrationDeliveryJob.perform_now
    post "/api/v1/registrations", params: fields, as: :json, headers: headers
    expect(response).to have_http_status(:accepted)
    RegistrationDeliveryJob.perform_now
    message = ActionMailer::Base.deliveries.sole
    expect(message.to).to eq([ fields[:email] ])
    html = Nokogiri::HTML(message.html_part.decoded)
    anchor = html.at_css("a")
    expect(anchor.text).to eq("Click here to verify")
    code = anchor["href"][%r{/register/verify/([a-f0-9]{48}\.[a-f0-9]{64})}, 1]
    expect(code).to be_present
    delivery = RegistrationDelivery.sole
    post "/api/v1/registrations/verification", params: { token: code }, as: :json
    expect(response).to have_http_status(:ok)
    expect(User.sole).not_to be_registration_pending
    expect(delivery.reload.revoked_at).to be_present
    expect(RegistrationDelivery.where(kind: "welcome").count).to eq(1)
  end

  it "requires current policies and a recent successful scheduled transport check for this configuration" do
    freeze_time do
      expect(Registration::Readiness.ready?).to be(false)
      RegistrationDeliveryJob.perform_now
      expect(Net::SMTP).to have_received(:new).with("smtp.example.test", 587, starttls: :always, tls_verify: true)
      expect(smtp).to have_received(:start).with(helo: options[:domain], user: options[:user_name],
        secret: options[:password], authtype: :plain)
      expect(Registration::Readiness.ready?).to be(true)
      options[:password] = "rotated"
      expect(Registration::Readiness.ready?).to be(false)
      RegistrationDeliveryJob.perform_now
      expect(Registration::Readiness.ready?).to be(true)
      travel 3.minutes
      expect(Registration::Readiness.ready?).to be(false)
      RegistrationDeliveryJob.perform_now
      RegistrationPolicyPublication.sole.update!(withdrawn_at: Time.current)
      expect(Registration::Readiness.ready?).to be(false)
    end
  end

  it "refuses an untrusted origin, incomplete SMTP, or a test transport outside local environments" do
    [ "https://other.example.test", "https://accounts.example.test:8443" ].each do |origin|
      allow(settings).to receive(:origin).and_return(origin)
      expect { RegistrationMailer.validate_configuration! }.to raise_error(RegistrationMailer::ConfigurationError, /origin/)
    end
    allow(settings).to receive(:origin).and_return("https://accounts.example.test")
    [ { address: nil }, { user_name: "" }, { password: nil }, { port: 0 }, { enable_starttls: false },
      { openssl_verify_mode: "none" } ].each do |change|
      allow(RegistrationMailer).to receive(:smtp_settings).and_return(options.merge(change))
      expect { RegistrationMailer.validate_configuration! }.to raise_error(RegistrationMailer::ConfigurationError, /SMTP/)
    end
    allow(RegistrationMailer).to receive(:delivery_method).and_return(:test)
    expect { RegistrationMailer.validate_configuration! }.to raise_error(RegistrationMailer::ConfigurationError, /SMTP/)
    expect(Net::SMTP).not_to have_received(:new)
  end

  it "closes on missing schedule, queue failures and cache failures" do
    RegistrationDeliveryJob.perform_now
    allow(SolidQueue::RecurringTask).to receive(:exists?).and_return(false)
    expect(Registration::Readiness.ready?).to be(false)
    allow(SolidQueue::RecurringTask).to receive(:exists?).and_raise(ActiveRecord::ConnectionNotEstablished)
    expect(Registration::Readiness.ready?).to be(false)
    allow(SolidQueue::RecurringTask).to receive(:exists?).and_return(true)
    allow(cache).to receive(:read).and_raise("cache unavailable")
    expect(Registration::Readiness.ready?).to be(false)
  end

  it "invalidates readiness on a failed handshake without disclosing transport messages" do
    RegistrationDeliveryJob.perform_now
    allow(Rails.logger).to receive(:warn).and_call_original
    allow(smtp).to receive(:start).and_raise(Net::ReadTimeout, "private transport detail")
    RegistrationDeliveryJob.perform_now
    expect(Registration::Readiness.ready?).to be(false)
    expect(Rails.logger).to have_received(:warn).with(/Net::ReadTimeout/)
    expect(Rails.logger).not_to have_received(:warn).with(/private transport detail/)
  end

  it "fails closed when the heartbeat cannot be stored or removed" do
    allow(cache).to receive(:write).and_return(false)
    allow(cache).to receive(:delete).and_raise("cache unavailable")
    allow(Rails.logger).to receive(:error).and_call_original
    expect(Registration::Readiness.worker_ready?).to be(false)
    expect(Rails.logger).to have_received(:error).with(/heartbeat invalidation failed/)
  end

  it "does not report success when a specific message is disabled" do
    allow(Rails.env).to receive(:local?).and_return(true)
    allow(RegistrationMailer).to receive(:delivery_method).and_return(:test)
    allow(RegistrationMailer).to receive(:with).and_wrap_original do |method, **args|
      mailer = method.call(**args)
      mail = mailer.registration_message
      mail.message.perform_deliveries = false
      allow(mailer).to receive(:registration_message).and_return(mail)
      mailer
    end
    delivery = create(:registration_delivery)
    expect { RegistrationMailer.deliver_record!(delivery) }.to raise_error(RegistrationMailer::ConfigurationError)
  end

  it "stops the batch after a configuration failure during delivery" do
    records = create_list(:registration_delivery, 2)
    allow(RegistrationMailer).to receive(:deliver_record!).and_raise(RegistrationMailer::ConfigurationError)
    RegistrationDeliveryJob.perform_now
    expect(RegistrationMailer).to have_received(:deliver_record!).once
    expect(Registration::Readiness.ready?).to be(false)
    expect(records.last.reload.delivered_at).to be_nil
  end
end
