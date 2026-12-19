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

  def submit_verification(token)
    get "/register/verify/#{token}"
  end

  def mailed_token(message = ActionMailer::Base.deliveries.last)
    message.text_part.decoded[%r{/register/verify/([a-f0-9]{48}\.[a-f0-9]{64})}, 1]
  end

  def failure_message
    Nokogiri::HTML(response.body).at_css("#verification-errors").to_s
  end

  it "confirms the verification email was sent without manual-entry or back links" do
    get "/register/check-email", headers: { "Sec-Purpose" => "prefetch" }
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("main h1")&.text).to eq("Verification email sent")
    expect(page.text).to include("verification confirmation email has been sent to your registered email address")
    expect(page.at_css("main a")).to be_nil
    expect(page.at_css("form[action='/register/resend']")).to be_present
    expect(page.text).to include("Didn’t get the email?", "Wait at least one minute")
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

  it "ignores non-string resend values without account work" do
    expect(Registration::VerificationSubmission).to receive(:resend).with(nil).and_call_original
    post "/register/resend", params: { email: { "address" => email } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Enter a valid email address")
    expect(response.body).not_to include(email)
  end

  it "rejects oversized confirmation and resend forms before parsing" do
    expect(Registration::VerificationSubmission).not_to receive(:confirm)
    expect { post "/register/verify", params: "token=#{'a' * (16 * 1024)}" }.not_to change(User, :count)
    expect(response).to have_http_status(:content_too_large)

    expect(Registration::VerificationSubmission).not_to receive(:resend)
    expect { post "/register/resend", params: "email=#{'a' * (16 * 1024)}" }.not_to change(RegistrationDelivery, :count)
    expect(response).to have_http_status(:content_too_large)
    expect(response.media_type).to eq("text/plain")
    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  it "renders a harmless landing without credential fields or cancellation" do
    user = signup
    token = verification_token

    get "/register/verify"
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("same-origin")
    expect(response.headers["X-Robots-Tag"]).to include("noindex")
    expect(response.headers["Content-Security-Policy"]).to include("default-src 'self'")
    page = Nokogiri::HTML(response.body)
    expect(page.text).to include("Verify your email", "Request a new email")
    expect(page.text).not_to include("Verification code", "password", "Cancellation", "Confirm email")
    expect(page.css("input[type=password], input[type=text], input[type=submit]")).to be_empty
    expect(response.body).not_to include(token)
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.revoked_at).to be_nil

    get "/register/verify", params: { token: token }
    expect(response).to have_http_status(:bad_request)
    expect(response.body).not_to include(token)
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.revoked_at).to be_nil

    head "/register/verify", headers: { "Sec-Purpose" => "prefetch" }
    expect(response).to have_http_status(:ok)
    expect(response.body).to be_empty
    expect(user.reload).to be_registration_pending
  end

  it "does not consume the token on HEAD or prefetch token links" do
    user = signup
    token = verification_token

    head "/register/verify/#{token}"
    expect(response).to have_http_status(:ok)
    expect(user.reload).to be_registration_pending

    get "/register/verify/#{token}", headers: { "Sec-Purpose" => "prefetch" }
    expect(response).to have_http_status(:ok)
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.reload.revoked_at).to be_nil

    submit_verification(token)
    expect(response).to have_http_status(:ok)
    expect(user.reload).not_to be_registration_pending
  end

  it "confirms through a direct Rails GET link, rejects replay, and creates no session" do
    user = signup
    RegistrationDeliveryJob.perform_now
    message = ActionMailer::Base.deliveries.sole
    token = mailed_token(message)
    expect(token).to eq(verification_token)
    html = Nokogiri::HTML(message.html_part.decoded)
    anchor = html.at_css("a")
    expect(anchor.text).to eq("Click here to verify")
    expect(anchor["href"]).to eq("https://accounts.example.test/register/verify/#{token}")
    expect(message.text_part.decoded).to include("https://accounts.example.test/register/verify/#{token}")
    expect([ message.text_part.decoded, message.html_part.decoded ].join).not_to include(
      "?token=", "#token=", "#cancel=", "cancellation", "original password")
    get "/register/verify"
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("form[action='/register/verify']")).to be_nil
    expect(page.at_css("#verification-form")).to be_nil

    submit_verification(token)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Your email is verified", "does not sign you in")
    expect(response.body).not_to include(token, password)
    expect(request.session.to_hash.except("session_id", "_csrf_token")).to be_empty
    expect(user.reload).not_to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome").count).to eq(1)

    submit_verification(token)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Verification could not be completed.")
    expect(response.body).not_to include(password, token)
    expect(response.headers["Location"]).to be_nil
  end

  it "returns one generic failure for tampered, wrong-purpose and expired tokens" do
    freeze_time do
      user = signup
      delivery = verification_delivery
      token = verification_token

      get "/register/verify"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Verify your email")
      expect(response.body).to include("Request a new email")
      expect(response.body).not_to include(token)

      submit_verification(Registration::Token.for(delivery, :other))
      expect(response).to have_http_status(:unprocessable_content)
      failure = failure_message
      expect(failure).to include("Verification could not be completed.")
      expect(response.body).not_to include(token)
      submit_verification("#{token[0...-1]}z")
      expect(failure_message).to eq(failure)
      travel_to(delivery.expires_at)
      submit_verification(token)
      expect(failure_message).to eq(failure)
      expect(user.reload).to be_registration_pending
      expect(delivery.reload.revoked_at).to be_nil
    end
  end

  it "verifies via GET without a CSRF token and keeps browser CSRF protection on resend" do
    user = signup
    token = verification_token
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    submit_verification(token)
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.body).not_to include(token, password)
    expect(user.reload).not_to be_registration_pending

    post "/register/resend", params: { email: email }
    expect(response).to have_http_status(:unprocessable_content)
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "rejects body requests with query-string credentials before Rails or account work" do
    user = signup
    token = verification_token
    %w[verify resend].each do |path|
      post "/register/#{path}?token=#{token}", params: { token: token, email: email }
      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Cache-Control"]).to eq("no-store")
      expect(response.body).not_to include(token)
    end
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.reload.revoked_at).to be_nil
  end

  it "recovers from an expired emailed link with a replacement and protects request telemetry" do
    freeze_time do
      user = signup
      delivery = verification_delivery
      RegistrationDeliveryJob.perform_now
      expired = mailed_token(ActionMailer::Base.deliveries.sole)
      travel_to(delivery.expires_at)
      submit_verification(expired)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).not_to include(expired)
      expect(user.reload).to be_registration_pending

      get Nokogiri::HTML(response.body).at_css("a[href='/register/check-email']")["href"]
      post "/register/resend", params: { email: email }
      expect(response).to redirect_to(registration_check_email_path)
      expect(delivery.reload.revoked_at).to be_present
      RegistrationDeliveryJob.perform_now
      replacement = mailed_token(ActionMailer::Base.deliveries.last)
      expect(replacement).not_to eq(expired)
      submit_verification(expired)
      expect(response).to have_http_status(:unprocessable_content)

      events = []
      capture = ->(event) { events << event.payload.fetch(:params) }
      ActiveSupport::Notifications.subscribed(capture, "process_action.action_controller") do
        submit_verification(replacement)
      end
      expect(response).to have_http_status(:ok)
      expect(events.sole).to include("token" => "[FILTERED]")
      expect(response.body).not_to include(replacement, expired, password)
      expect(user.reload).not_to be_registration_pending
      expect(RegistrationDelivery.where(kind: "welcome").sole.user).to eq(user)
    end
  end

  it "keeps the token usable when the recipient rate limit rejects confirmation" do
    user = signup
    token = verification_token
    allow(Registration::AbuseLimit).to receive(:confirm_recipient).and_return(60)

    submit_verification(token)
    expect(response).to have_http_status(:unprocessable_content)
    expect(user.reload).to be_registration_pending
    expect(verification_delivery.reload.revoked_at).to be_nil

    allow(Registration::AbuseLimit).to receive(:confirm_recipient).and_call_original
    submit_verification(token)
    expect(response).to have_http_status(:ok)
    expect(user.reload).not_to be_registration_pending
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
    expect(response.body).to include("Verification email sent", "verification confirmation email has been sent to your registered email address")
    expect(response.body).to include("Didn’t get the email?", "Send a new email")
    expect(response.body).not_to include("If eligible, check your email for next steps.")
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

  it "shares the registration source budget with the JSON API and fails closed" do
    stub_const("Registration::AbuseLimit::SOURCE_LIMIT", 1)
    freeze_time do
      signup
      post "/register/resend", params: { email: email }
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers.fetch("Retry-After").to_i).to be_positive

      get "/register/verify/invalid"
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
