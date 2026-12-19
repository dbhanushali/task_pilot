RSpec.describe "Registration verification JSON API", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include ActiveJob::TestHelper

  let(:publication) { create(:registration_policy_publication) }
  let(:prefix) { "/api/v1/registrations" }
  let(:headers) { { "CONTENT_TYPE" => "application/json" } }
  let(:email) { "verify+http@example.test" }
  let(:password) { "synthetic HTTP verification phrase" }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  around do |example|
    settings = Rails.configuration.x.registration
    previous = [ settings.origin, settings.from ]
    settings.origin = "https://accounts.example.test"
    settings.from = "registration@example.test"
    ActionMailer::Base.deliveries.clear
    example.run
  ensure
    settings.origin, settings.from = previous
    ActionMailer::Base.deliveries.clear
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def submit(action, attributes, **extra)
    post "#{prefix}/#{action}", params: attributes.to_json, headers: headers.merge(extra)
  end

  def result
    JSON.parse(response.body)
  end

  def signup
    attributes = { name: "HTTP Tester", organization_name: "HTTP Verification", email: email, password: password,
      password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
    post prefix, params: attributes.to_json, headers: headers.merge("HTTP_IF_MATCH" => publication.revision)
    expect(response).to have_http_status(:accepted)
    User.find_by!(email: email)
  end

  def mailed_code(message = ActionMailer::Base.deliveries.last)
    message.text_part.decoded[%r{/register/verify/([a-f0-9]{48}\.[a-f0-9]{64})}, 1]
  end

  it "previews committed development mail and accepts its link token without a password", :committed_db do
    require "launchy"
    allow(Launchy).to receive(:open)
    allow(Rails.env).to receive(:development?).and_return(true)
    allow(RegistrationMailer).to receive(:delivery_method).and_return(:letter_opener)
    Rails.configuration.x.registration.origin = "http://localhost:3100"
    publication

    Dir.mktmpdir do |folder|
      allow(RegistrationMailer).to receive(:letter_opener_settings).and_return(location: folder)
      perform_enqueued_jobs do
        User.transaction do
          signup
          expect(Launchy).not_to have_received(:open)
          raise ActiveRecord::Rollback
        end
        expect(Launchy).not_to have_received(:open)
        user = signup
        expect(Launchy).to have_received(:open).once
        preview = Nokogiri::HTML(File.read(Dir[File.join(folder, "*", "rich.html")].sole))
        body = Nokogiri::HTML.fragment(preview.at_css("iframe")["srcdoc"])
        token = Registration::Token.for(RegistrationDelivery.sole, :verify)
        anchor = body.css("a").find { |link| link.text == "Click here to verify" }
        expect(anchor).to be_present
        expect(anchor["href"]).to eq("http://localhost:3100/register/verify/#{token}")
        expect(response.body).not_to include(token)
        expect(user).to be_registration_pending
        submit("verification", { token: token })
        expect(result).to eq("status" => "verified")
        expect(user.reload).to be_confirmed
        expect(Launchy).to have_received(:open).twice
      end
    end
  end

  it "runs signup, test mail, resend, superseded rejection, confirmation and one welcome" do
    freeze_time do
      user = signup
      RegistrationDeliveryJob.perform_now
      first = mailed_code
      expect(first).to be_present

      get "#{prefix}/verification"
      expect(response).to have_http_status(:ok)
      expect(response.headers["cache-control"]).to eq("no-store")
      expect(response.headers["referrer-policy"]).to eq("no-referrer")
      expect(result.fetch("message")).to include("verification link")
      expect(result.fetch("message")).not_to include("password", "cancellation")
      expect(user.reload).to be_registration_pending

      travel 60.seconds
      submit("resend", { email: email.upcase })
      expect(response).to have_http_status(:accepted)
      RegistrationDeliveryJob.perform_now
      second = mailed_code
      expect(second).not_to eq(first)

      submit("verification", { token: first })
      expect(response).to have_http_status(:unprocessable_content)
      failure = response.body
      submit("verification", { token: second, password: password })
      expect(response).to have_http_status(:unprocessable_content)

      submit("verification", { token: second }, "HTTP_COOKIE" => "old=opaque")
      expect(response).to have_http_status(:ok)
      expect(result).to eq("status" => "verified")
      expect(response.headers["Set-Cookie"]).to be_nil
      expect(user.reload).not_to be_registration_pending
      submit("verification", { token: second })
      expect(response.body).to eq(failure)
      expect(RegistrationDelivery.where(user: user, kind: "welcome").count).to eq(1)
      RegistrationDeliveryJob.perform_now
      RegistrationDeliveryJob.perform_now
      expect(ActionMailer::Base.deliveries.count { |message| message.subject == "Welcome to Task Pilot" }).to eq(1)
    end
  end

  it "rejects a query-string token before routing or mutating the landing" do
    user = signup
    original = RegistrationDelivery.sole
    token = Registration::Token.for(original, :verify)
    get "#{prefix}/verification", params: { token: token }

    expect(response).to have_http_status(:bad_request)
    expect(response.body).not_to include(token)
    expect(response.headers["referrer-policy"]).to eq("no-referrer")
    expect(user.reload).to be_registration_pending
    expect(original.reload.revoked_at).to be_nil
    head "#{prefix}/verification"
    expect(response.body).to be_empty
    expect(response.headers["cache-control"]).to eq("no-store")
  end

  it "returns the same generic failure for unknown, tampered, expired and changed-email tokens" do
    freeze_time do
      user = signup
      delivery = RegistrationDelivery.sole
      token = Registration::Token.for(delivery, :verify)
      body = nil
      [ "invalid", "#{token[0...-1]}z" ].each do |invalid|
        submit("verification", { token: invalid })
        expect(response).to have_http_status(:unprocessable_content)
        expect(result.dig("error", "code")).to eq("verification_failed")
        body = response.body
      end
      user.update!(email: "change@example.test")
      submit("verification", { token: token })
      expect(response.body).to eq(body)
      user.update!(email: email)
      travel_to(delivery.expires_at)
      submit("verification", { token: token })
      expect(response.body).to eq(body)
      expect(user.reload).to be_registration_pending
    end
  end

  it "returns uniform resend responses for unknown, verified and recipient-limited addresses without Retry-After" do
    stub_const("Registration::AbuseLimit::RESEND_RECIPIENT_LIMIT", 1)
    freeze_time do
      signup
      User.create!(name: "Established", email: "established@example.test")
      travel 61.seconds
      submit("resend", { email: email }, "REMOTE_ADDR" => "198.51.100.11")
      expect(response).to have_http_status(:accepted)
      normal = response.body
      travel 61.seconds
      [ " #{email.upcase} ", "established@example.test", "unknown@example.test" ].each_with_index do |address, index|
        expect { submit("resend", { email: address }, "REMOTE_ADDR" => "198.51.100.#{index + 12}") }
          .not_to change(RegistrationDelivery, :count)
        expect(response).to have_http_status(:accepted)
        expect(response.body).to eq(normal)
        expect(response.headers["Retry-After"]).to be_nil
        expect(response.headers["Cache-Control"]).to eq("no-store")
      end
    end
  end

  it "does not expose whether a recipient is in the per-account cooldown" do
    signup
    [ email, "unknown@example.test" ].each do |address|
      expect { submit("resend", { email: address }) }.not_to change(RegistrationDelivery, :count)
      expect(response).to have_http_status(:accepted)
      expect(result).to eq("status" => "accepted", "message" => "If eligible, check your email for next steps.")
      expect(response.headers["Retry-After"]).to be_nil
    end
  end

  it "shares public source limits across both endpoints and trusts only configured proxy peers" do
    settings = Rails.configuration.x.registration
    previous = settings.trusted_proxies
    settings.trusted_proxies = [ IPAddr.new("10.20.30.40/32") ]
    stub_const("Registration::AbuseLimit::SOURCE_LIMIT", 1)
    freeze_time do
      submit("resend", { email: email }, "REMOTE_ADDR" => "10.20.30.40", "HTTP_X_FORWARDED_FOR" => "198.51.100.7")
      expect(response).to have_http_status(:accepted)

      submit("verification", { token: "invalid" }, "REMOTE_ADDR" => "10.20.30.40", "HTTP_X_FORWARDED_FOR" => "198.51.100.7")
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers.fetch("Retry-After").to_i).to be_between(1, 600)

      submit("resend", { email: email }, "REMOTE_ADDR" => "198.51.100.8", "HTTP_X_FORWARDED_FOR" => "198.51.100.7")
      expect(response).to have_http_status(:accepted)
      submit("resend", { email: email }, "REMOTE_ADDR" => "198.51.100.8", "HTTP_X_FORWARDED_FOR" => "198.51.100.9")
      expect(response).to have_http_status(:too_many_requests)
    end
  ensure
    settings.trusted_proxies = previous
  end

  it "shares confirmation recipient limits across sources and never exposes a recipient retry time" do
    stub_const("Registration::AbuseLimit::CONFIRM_RECIPIENT_LIMIT", 1)
    freeze_time do
      user = signup
      token = Registration::Token.for(RegistrationDelivery.sole, :verify)
      Registration::AbuseLimit.confirm_recipient(email)
      submit("verification", { token: token }, "REMOTE_ADDR" => "198.51.100.31")
      expect(response).to have_http_status(:unprocessable_content)
      failure = response.body

      submit("verification", { token: token }, "REMOTE_ADDR" => "198.51.100.32")
      expect(response.body).to eq(failure)
      expect(response.headers["Retry-After"]).to be_nil
      expect(user.reload).to be_registration_pending

      travel 15.minutes
      submit("verification", { token: token }, "REMOTE_ADDR" => "198.51.100.32")
      expect(response).to have_http_status(:ok)
    end
  end

  it "keeps recipient fingerprints and credentials out of public errors and accepted headers" do
    allow(Rails.logger).to receive(:error).and_call_original
    user = signup
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    allow(RegistrationDelivery).to receive(:issue!).and_raise("private #{token} #{password}")
    expect { submit("verification", { token: token }) }.not_to change(RegistrationDelivery, :count)
    expect(response).to have_http_status(:internal_server_error)
    expect(response.body).not_to include(token, password, email)
    expect(response.headers.to_h.values.join).not_to include(token, password, email)
    expect(Rails.logger).not_to have_received(:error).with(/private #{Regexp.escape(token)}/)
    expect(user.reload).to be_registration_pending
    expect(RegistrationDelivery.sole.revoked_at).to be_nil
  end

  it "fails closed on recipient-store failures without doing account work" do
    signup
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    allow(cache).to receive(:increment).and_wrap_original do |operation, key, *arguments, **options|
      key.include?("/recipient:") ? nil : operation.call(key, *arguments, **options)
    end

    submit("resend", { email: email })
    expect(response).to have_http_status(:service_unavailable)
    submit("verification", { token: token })
    expect(response).to have_http_status(:service_unavailable)
    expect(User.sole).to be_registration_pending
  end

  it "rejects extra fields and malformed request types before mutation" do
    signup
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    [
      [ "verification", { token: token, password: password, verified: true } ],
      [ "verification", { token: token, password: password } ],
      [ "resend", { email: email, user_id: User.sole.id } ],
      [ "resend", { email: [ email ] } ]
    ].each do |action, body|
      submit(action, body)
      expect(response).to have_http_status(:unprocessable_content)
    end
    post "#{prefix}/verification", params: "token=#{token}", headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded" }
    expect(response).to have_http_status(:unsupported_media_type)
    expect(User.sole).to be_registration_pending
  end

  it "rejects public signup addresses in the internal retirement domain" do
    attributes = { name: "HTTP Tester", organization_name: "HTTP Verification",
      email: "public@REGISTRATION-RETIRED.INVALID", password: password, password_confirmation: password,
      terms_accepted: true, privacy_acknowledged: true }

    expect do
      post prefix, params: attributes.to_json, headers: headers.merge("HTTP_IF_MATCH" => publication.revision)
    end.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "fields", "email")).to eq("invalid_format")
  end

  it "retries test transport failures without creating a second welcome intent" do
    freeze_time do
      user = signup
      token = Registration::Token.for(RegistrationDelivery.sole, :verify)
      submit("verification", { token: token })
      expect(response).to have_http_status(:ok)
      allow(RegistrationMailer).to receive(:deliver_record!).and_raise("transport unavailable")
      RegistrationDeliveryJob.perform_now
      expect(RegistrationDelivery.where(user: user, kind: "welcome").sole.delivered_at).to be_nil

      allow(RegistrationMailer).to receive(:deliver_record!).and_call_original
      travel 1.minute
      RegistrationDeliveryJob.perform_now
      expect(ActionMailer::Base.deliveries.sole.subject).to eq("Welcome to Task Pilot")
      expect(RegistrationDelivery.where(user: user, kind: "welcome").count).to eq(1)
    end
  end

  it "keeps the original verification intent usable when the resend outbox write fails" do
    freeze_time do
      user = signup
      original = RegistrationDelivery.sole
      token = Registration::Token.for(original, :verify)
      travel 60.seconds
      allow(RegistrationDelivery).to receive(:issue!).with(user: user, kind: "verification").and_raise("outbox unavailable")

      expect { submit("resend", { email: email }) }.not_to change(RegistrationDelivery, :count)
      expect(response).to have_http_status(:internal_server_error)
      expect(response.body).not_to include("outbox unavailable", email, token)
      expect(original.reload.revoked_at).to be_nil
      allow(RegistrationDelivery).to receive(:issue!).and_call_original
      submit("verification", { token: token })
      expect(response).to have_http_status(:ok)
    end
  end
end
