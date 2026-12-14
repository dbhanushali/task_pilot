RSpec.describe "Rails registration verification pages", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let!(:publication) { create(:registration_policy_publication) }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic browser passphrase" }
  let(:email) { "asha+verify@example.test" }
  let(:attributes) do
    { name: "Asha Pilot", organization_name: "Pilot Workspace", email: email,
      password: password, password_confirmation: password, terms_accepted: "1", privacy_acknowledged: "1",
      policy_revision: publication.revision }
  end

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

  def signup(values = attributes)
    post "/register", params: values
    expect(response).to have_http_status(:see_other)
    User.find_by!(email: values.fetch(:email))
  end

  def verification_delivery
    RegistrationDelivery.where(kind: "verification").sole
  end

  def verification_token
    Registration::Token.for(verification_delivery, :verify)
  end

  def submit_verification(token, secret = password)
    post "/register/verify", params: { token: token, password: secret }
  end

  def failure_message
    Nokogiri::HTML(response.body).at_css("#verification-errors").to_s
  end

  it "links directly to manual entry from check-email without carrying an address" do
    get "/register/check-email", headers: { "Sec-Purpose" => "prefetch" }
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("a[href='/register/verify']")&.text).to eq("Enter a code from your email")
    expect(page.text).to include("Wait at least one minute")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(RegistrationDelivery.count).to eq(0)
  end

  it "lets the recipient correct an invalid resend address without losing the form" do
    post "/register/resend", params: { email: "private invalid address" }
    expect(response).to have_http_status(:unprocessable_content)
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("[role=alert]")&.text).to include("Enter a valid email address")
    field = page.at_css("form[action='/register/resend'][method=post] input[name=email]")
    expect(field["aria-invalid"]).to eq("true")
    expect(page.at_css("##{field['aria-describedby']}").text).to include("Enter a valid email address")
    expect(response.body).not_to include("private invalid address")
    expect(response.headers["Referrer-Policy"]).to eq("same-origin")
  end

  it "offers fresh cancellation proof after expiry and lets a mailbox owner start over without the original password" do
    freeze_time do
      original = signup
      original_organization = original.organizations.sole
      delivery = verification_delivery
      RegistrationDeliveryJob.perform_now
      old_code = ActionMailer::Base.deliveries.sole.body.decoded[/#cancel=(\S+)/, 1]
      travel_to(delivery.expires_at)
      post "/register/cancel", params: { token: old_code }
      expect(original.reload.email).to eq(email)
      expect(response.body).to include("If the code expired")
      expect(Nokogiri::HTML(response.body).at_css("a[href='/register/check-email']")).to be_present

      post "/register/resend", params: { email: email }
      expect(response).to redirect_to(registration_check_email_path)
      RegistrationDeliveryJob.perform_now
      replacement = ActionMailer::Base.deliveries.last.body.decoded
      code = replacement[/enter this cancellation code on the same page:\s*(\S+)/, 1]
      expect(code).to be_present
      expect(code).not_to eq(old_code)
      post "/register/cancel", params: { token: code }
      expect(original.reload.password_digest).to be_nil
      expect(original).to be_registration_pending
      expect(request.session.to_hash.except("session_id", "_csrf_token")).to be_empty

      fresh = signup(attributes.merge(password: "fresh private passphrase", password_confirmation: "fresh private passphrase"))
      expect(fresh).not_to eq(original)
      expect(fresh.organizations.sole).not_to eq(original_organization)
      submit_verification(replacement[/#token=(\S+)/, 1])
      expect(response).to have_http_status(:unprocessable_content)
      expect(fresh.reload).to be_registration_pending
      expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
    end
  end

  it "requires the original password and limits email proof attempts across the browser and API" do
    freeze_time do
      user = signup
      token = verification_token
      post "/register/verify", params: { token: token }
      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload).to be_registration_pending
      4.times do
        submit_verification(token, "wrong password")
        expect(response).to have_http_status(:unprocessable_content)
      end
      expect(user.reload.registration_verification_failures).to eq(5)
      post "/api/v1/registrations/verification", params: { token: token, password: password }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      submit_verification(token)
      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload).to be_registration_pending
      expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
      travel 15.minutes
      submit_verification(token)
      expect(response).to have_http_status(:ok)
      expect(user.reload).not_to be_registration_pending
      expect(RegistrationDelivery.where(kind: "welcome").sole.user).to eq(user)
    end
  end

  it "rejects oversized confirmation, resend, and cancellation forms before parsing" do
    expect(Registration::VerificationSubmission).not_to receive(:confirm)
    expect { post "/register/verify", params: "token=#{'a' * (16 * 1024)}" }.not_to change(User, :count)
    expect(response).to have_http_status(:content_too_large)

    expect(Registration::VerificationSubmission).not_to receive(:resend)
    expect { post "/register/resend", params: "email=#{'a' * (16 * 1024)}" }.not_to change(RegistrationDelivery, :count)
    expect(response).to have_http_status(:content_too_large)

    expect(Registration::Verification).not_to receive(:cancel)
    expect { post "/register/cancel", params: "token=#{'a' * (16 * 1024)}" }.not_to change(User, :count)
    expect(response).to have_http_status(:content_too_large)
    expect(response.media_type).to eq("text/plain")
    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  it "renders a harmless landing with manual entry and private response headers" do
    user = signup
    token = verification_token

    get "/register/verify"
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("same-origin")
    expect(response.headers["X-Robots-Tag"]).to include("noindex")
    expect(response.headers["Content-Security-Policy"]).to include("default-src 'self'")
    expect(response.body).to include("Verification code", "Your registration password", "Cancellation code")
    expect(response.body).not_to include(token)
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.revoked_at).to be_nil

    get "/register/verify", params: { token: token, password: password }
    expect(response).to have_http_status(:bad_request)
    expect(response.body).not_to include(token, password)
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.revoked_at).to be_nil

    head "/register/verify", headers: { "Sec-Purpose" => "prefetch" }
    expect(response).to have_http_status(:ok)
    expect(response.body).to be_empty
    expect(user.reload).to be_registration_pending
  end

  it "confirms without JavaScript, rejects replay, and creates no session" do
    previous = ActionController::Base.allow_forgery_protection
    user = signup
    RegistrationDeliveryJob.perform_now
    email_body = ActionMailer::Base.deliveries.sole.body.decoded
    token = email_body[/enter this verification code:\s*(\S+)/, 1]
    expect(token).to eq(verification_token)
    ActionController::Base.allow_forgery_protection = true
    get "/register/verify"
    form = Nokogiri::HTML(response.body).at_css("form[action='/register/verify']")
    csrf = form.at_css("[name=authenticity_token]")["value"]
    headers = { "HTTP_ORIGIN" => "http://www.example.com" }
    parameters = { token: token, password: password, authenticity_token: csrf }

    post "/register/verify", params: parameters, headers: { "HTTP_ORIGIN" => "https://other.example.test" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(user.reload).to be_registration_pending

    post "/register/verify", params: parameters, headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Your email is verified", "does not sign you in")
    expect(response.body).not_to include(token, password)
    expect(request.session.to_hash.except("session_id", "_csrf_token")).to be_empty
    expect(user.reload).not_to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome").count).to eq(1)

    post "/register/verify", params: parameters, headers: headers
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Verification could not be completed.")
    expect(response.body).not_to include(password)
    expect(response.body).not_to include(token)
    expect(response.headers["Location"]).to be_nil
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "returns one generic failure for wrong, missing, expired, wrong-purpose and cancelled credentials" do
    freeze_time do
      user = signup
      delivery = verification_delivery
      token = verification_token
      cancellation = Registration::Token.for(delivery, :cancel)

      submit_verification(token, "wrong synthetic password")
      expect(response).to have_http_status(:unprocessable_content)
      failure = failure_message
      expect(failure).to include("Verification could not be completed.")
      expect(response.body).not_to include(password, "wrong synthetic password")

      submit_verification(nil)
      expect(failure_message).to eq(failure)
      submit_verification(cancellation)
      expect(failure_message).to eq(failure)
      submit_verification("#{token[0...-1]}z")
      expect(failure_message).to eq(failure)
      travel_to(delivery.expires_at)
      submit_verification(token)
      expect(failure_message).to eq(failure)
      expect(user.reload).to be_registration_pending
      expect(delivery.reload.revoked_at).to be_nil
    end
  end

  it "keeps browser CSRF protection on confirmation and cancellation" do
    user = signup
    token = verification_token
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    submit_verification(token)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.body).not_to include(token, password)
    expect(user.reload).to be_registration_pending

    post "/register/cancel", params: { token: Registration::Token.for(verification_delivery, :cancel) }
    expect(response).to have_http_status(:unprocessable_content)
    expect(user.reload.email).to eq(email)

    post "/register/resend", params: { email: email }
    expect(response).to have_http_status(:unprocessable_content)
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "rejects body requests with query-string credentials before Rails or account work" do
    user = signup
    token = verification_token
    %w[verify resend cancel].each do |path|
      post "/register/#{path}?token=#{token}", params: { token: token, password: password, email: email }
      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Cache-Control"]).to eq("no-store")
      expect(response.body).not_to include(token, password)
    end
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.reload.revoked_at).to be_nil
  end

  it "recovers from an expired emailed code with a replacement and protects request telemetry" do
    freeze_time do
      user = signup
      delivery = verification_delivery
      RegistrationDeliveryJob.perform_now
      expired = ActionMailer::Base.deliveries.sole.body.decoded[/#token=(\S+)/, 1]
      travel_to(delivery.expires_at)
      submit_verification(expired)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).not_to include(expired, password)
      expect(user.reload).to be_registration_pending

      get Nokogiri::HTML(response.body).at_css("a[href='/register/check-email']")["href"]
      post "/register/resend", params: { email: email }
      expect(response).to redirect_to(registration_check_email_path)
      expect(delivery.reload.revoked_at).to be_present
      RegistrationDeliveryJob.perform_now
      replacement = ActionMailer::Base.deliveries.last.body.decoded[/#token=(\S+)/, 1]
      expect(replacement).not_to eq(expired)
      submit_verification(expired)
      expect(response).to have_http_status(:unprocessable_content)

      events = []
      capture = ->(event) { events << event.payload.fetch(:params) }
      ActiveSupport::Notifications.subscribed(capture, "process_action.action_controller") do
        submit_verification(replacement)
      end
      expect(response).to have_http_status(:ok)
      expect(events.sole).to include("password" => "[FILTERED]", "token" => "[FILTERED]")
      expect(response.body).not_to include(replacement, expired, password)
      expect(user.reload).not_to be_registration_pending
      expect(RegistrationDelivery.where(kind: "welcome").sole.user).to eq(user)
    end
  end

  it "offers a usable route back to the resend form after a failed confirmation" do
    signup
    submit_verification("invalid")
    expect(response).to have_http_status(:unprocessable_content)
    expect(Nokogiri::HTML(response.body).at_css("a[href='/register/check-email']").text).to include("new email")
  end

  it "uses a sanitized error and leaves the pending record intact when welcome creation fails" do
    user = signup
    token = verification_token
    allow(RegistrationDelivery).to receive(:issue!).and_raise("private #{token} #{password}")

    submit_verification(token)
    expect(response).to have_http_status(:internal_server_error)
    expect(response.body).not_to include(token, password, "private")
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.revoked_at).to be_nil
  end

  it "acknowledges resend requests uniformly and never redirects with a code" do
    pending_user = signup
    established = User.create!(name: "Established", email: "established@example.test",
      password_digest: BCrypt::Password.create(password))

    [ email.upcase, " unknown@example.test ", established.email ].each do |address|
      post "/register/resend", params: { email: address }
      expect(response).to have_http_status(:see_other)
      expect(response.location).to end_with("/register/check-email")
    end
    expect { follow_redirect! }.not_to change(User, :count)
    expect(response.body).to include("Check your email", "If eligible, check your email for next steps.")
    expect(response.body).to include("Send a new email")
    expect(response.body).not_to include("If eligible, the pending registration was cancelled.")
    expect(pending_user.reload).to be_registration_pending
    expect(RegistrationDelivery.where(kind: "verification").count).to eq(1)
  end

  it "holds the resend cooldown and rejects a malformed address without disclosure" do
    freeze_time do
      signup
      post "/register/resend", params: { email: email }
      expect(response).to have_http_status(:see_other)
      expect(RegistrationDelivery.where(kind: "verification").count).to eq(1)

      post "/register/resend", params: { email: "not-an-address" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Enter a valid email address")
      expect(response.body).not_to include(email)
      expect(RegistrationDelivery.where(kind: "verification").count).to eq(1)

      travel 60.seconds
      expect do
        post "/register/resend", params: { email: email }
        expect(response).to have_http_status(:see_other)
      end.to change(RegistrationDelivery, :count).by(1)
      expect do
        post "/register/resend", params: { email: email }
        expect(response).to have_http_status(:see_other)
      end.not_to change(RegistrationDelivery, :count)
    end
  end

  it "cancels from the separate code and keeps the response generic" do
    freeze_time do
      user = signup
      delivery = verification_delivery
      cancellation = Registration::Token.for(delivery, :cancel)
      verify_token = verification_token

      post "/register/cancel", params: { token: cancellation }
      expect(response).to have_http_status(:ok)
      cancelled = Nokogiri::HTML(response.body).at_css("main").text
      expect(cancelled).to include("Cancellation request received", "If eligible, the pending registration was cancelled.")
      expect(response.headers["Set-Cookie"]).to be_nil
      expect(response.body).not_to include(cancellation, verify_token)
      expect(user.reload.email).to end_with("@registration-retired.invalid")
      expect(user.password_digest).to be_nil
      expect(user).to be_registration_pending
      expect(delivery.reload.revoked_at).to be_present

      post "/register/cancel", params: { token: "invalid" }
      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML(response.body).at_css("main").text).to eq(cancelled)

      submit_verification(verify_token)
      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload).to be_registration_pending
      expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
    end
  end

  it "shares the registration source budget with the JSON API and fails closed" do
    stub_const("Registration::AbuseLimit::SOURCE_LIMIT", 1)
    freeze_time do
      signup
      post "/register/resend", params: { email: email }
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers.fetch("Retry-After").to_i).to be_positive

      post "/register/verify", params: { token: "invalid", password: password }
      expect(response).to have_http_status(:too_many_requests)
      post "/api/v1/registrations/resend", params: { email: email }, as: :json
      expect(response).to have_http_status(:too_many_requests)
    end

    allow(cache).to receive(:increment).and_return(nil)
    post "/register/resend", params: { email: "other@example.test" }
    expect(response).to have_http_status(:service_unavailable)
  end

  it "fails closed on a recipient limiter outage even while public limits are working" do
    user = signup
    token = verification_token
    allow(cache).to receive(:increment).and_wrap_original do |operation, key, *arguments, **options|
      key.include?("/recipient:") ? nil : operation.call(key, *arguments, **options)
    end

    expect do
      post "/register/resend", params: { email: email }
      expect(response).to have_http_status(:service_unavailable)
      submit_verification(token)
      expect(response).to have_http_status(:service_unavailable)
    end.not_to change(RegistrationDelivery, :count)
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.reload.revoked_at).to be_nil
  end
end
