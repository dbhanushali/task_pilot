RSpec.describe "Authentication JSON API", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+login@example.test" }
  let(:credentials) { { email: email, password: password } }
  let!(:identity) do
    User.create!(name: "Asha Pilot", email: email, password: password, confirmed_at: Time.current)
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def login(payload = credentials, headers: {})
    body = payload.is_a?(String) ? payload : payload.to_json
    post "/api/v1/sessions", params: body,
      headers: { "CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => "198.51.100.10" }.merge(headers)
  end

  def result
    JSON.parse(response.body)
  end

  it "authenticates through Devise, rotates the session and never exposes credentials" do
    get "/login"
    first_cookie = response.headers["Set-Cookie"]

    login

    expect(response).to have_http_status(:ok)
    expect(result).to eq("status" => "authenticated", "user" => { "name" => "Asha Pilot" })
    expect(response.body).not_to include(email, password, "encrypted_password")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
    expect(response.headers["Content-Security-Policy"]).to include("default-src 'none'")
    expect(response.headers["Set-Cookie"]).to include("_task_pilot_session=")
    expect(response.headers["Set-Cookie"]).not_to eq(first_cookie)

    get "/dashboard"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Welcome, Asha Pilot")
  end

  it "returns one generic response for wrong, unknown, pending and retired identities" do
    pending = User.create!(name: "Pending", email: "pending@example.test", password: password,
      confirmed_at: Time.current, registration_pending: true)
    retired = User.create!(name: "Retired", email: "retired@example.test", password: password,
      confirmed_at: Time.current, registration_retired_at: Time.current)
    expected = { "error" => { "code" => "invalid_credentials", "message" => "Invalid username or password" } }

    [ credentials.merge(password: "incorrect synthetic phrase"), { email: "unknown@example.test", password: password },
      { email: pending.email, password: password }, { email: retired.email, password: password } ].each do |payload|
      login(payload)
      expect(response).to have_http_status(:unauthorized)
      expect(result).to eq(expected)
      expect(response.body).not_to include(payload[:email], payload[:password])
      expect(response.headers["Set-Cookie"]).to be_nil
    end
  end

  it "tells an unconfirmed user to verify their email after a valid password" do
    unconfirmed = User.create!(name: "Unconfirmed", email: "unconfirmed@example.test", password: password)
    expected = { "error" => { "code" => "email_not_verified",
      "message" => "Your email is not verified. Check your inbox and verify your account, then sign in again." } }

    login({ email: unconfirmed.email, password: password })
    expect(response).to have_http_status(:forbidden)
    expect(result).to eq(expected)
    expect(response.body).not_to include(password)
    expect(response.headers["Set-Cookie"]).to be_nil

    login({ email: unconfirmed.email, password: "incorrect synthetic phrase" })
    expect(response).to have_http_status(:unauthorized)
    expect(result.dig("error", "code")).to eq("invalid_credentials")
  end

  it "temporarily locks an account after repeated failed attempts" do
    Authentication::SignIn::MAX_FAILED_ATTEMPTS.times do
      login(credentials.merge(password: "incorrect synthetic phrase"))
      expect(response).to have_http_status(:unauthorized)
    end

    login(credentials)
    expect(response).to have_http_status(:locked)
    expect(result.dig("error", "code")).to eq("account_locked")
    expect(result.dig("error", "message")).to eq("Account temporarily locked. Try again later.")
  end

  it "validates the allowed credential shape without reflecting values" do
    [ {}, credentials.merge(role: "owner"), { email: "\tbad@example.test", password: password },
      { email: email, password: "a" * (Registration::Input::MAX_PASSWORD_LENGTH + 1) } ].each do |payload|
      login(payload)
      expect(response).to have_http_status(:unprocessable_content)
      expect(result.dig("error", "code")).to eq("invalid_input")
      expect(result.dig("error", "fields")).to be_present
      expect(response.body).not_to include(password, "owner", "bad@example.test")
      expect(response.headers["Set-Cookie"]).to be_nil
    end
  end

  it "rejects malformed, duplicate, non-UTF-8, nested and non-object JSON safely" do
    [ "{broken", '{"email":"a","email":"b"}', "{\"email\":\"\xff\"}".b, "[]", "null" ].each do |body|
      login(body)
      expect(response).to have_http_status(:bad_request)
      expect(result.dig("error", "code")).to eq("invalid_json")
      expect(response.body).not_to include("ParserError", "backtrace")
      expect(response.headers["Set-Cookie"]).to be_nil
    end
  end

  it "enforces content type, encoding, query rejection and the 16 KiB body bound" do
    [ "application/x-www-form-urlencoded", "text/plain", "application/vnd.example+json", "" ].each do |type|
      login(credentials, headers: { "CONTENT_TYPE" => type })
      expect(response).to have_http_status(:unsupported_media_type)
      expect(result.dig("error", "code")).to eq("unsupported_media_type")
    end
    login(credentials, headers: { "HTTP_CONTENT_ENCODING" => "gzip" })
    expect(response).to have_http_status(:unsupported_media_type)
    post "/api/v1/sessions?role=admin", params: credentials.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:bad_request)
    expect(result.dig("error", "code")).to eq("query_not_allowed")
    login(" " * (TaskPilot::SessionTransport::MAX_BYTES + 1))
    expect(response).to have_http_status(:content_too_large)
    expect(result.dig("error", "code")).to eq("payload_too_large")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
  end

  it "returns invalid_json when the bounded transport metadata is absent" do
    status, _, body = Api::V1::SessionsController.action(:create).call(
      Rack::MockRequest.env_for("/api/v1/sessions", method: "POST")
    )
    expect(status).to eq(400)
    chunks = []
    body.each { |chunk| chunks << chunk }
    expect(JSON.parse(chunks.join).dig("error", "code")).to eq("invalid_json")
  end

  it "requires a valid CSRF token for browser session requests when protection is enabled" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    get "/login"
    token = Nokogiri::HTML(response.body).at_css('meta[name="csrf-token"]')["content"]

    login
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "code")).to eq("invalid_authenticity_token")
    get "/dashboard"
    expect(response).to redirect_to("/login?redirect_to=%2Fdashboard")

    login(credentials, headers: { "X-CSRF-Token" => "not-the-token" })
    expect(response).to have_http_status(:unprocessable_content)

    login(credentials, headers: { "X-CSRF-Token" => token })
    expect(response).to have_http_status(:ok)
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "limits attempts per source before running authentication" do
    stub_const("Authentication::RateLimit::SOURCE_LIMIT", 1)
    freeze_time do
      allow(Authentication::SignIn).to receive(:call).and_call_original
      login(credentials.merge(password: "wrong synthetic phrase"))
      expect(response).to have_http_status(:unauthorized)
      login(credentials)
      expect(response).to have_http_status(:too_many_requests)
      expect(result.dig("error", "code")).to eq("rate_limited")
      expect(response.headers.fetch("Retry-After").to_i).to be_between(1, Authentication::RateLimit::SOURCE_WINDOW)
      expect(Authentication::SignIn).to have_received(:call).once
    end
  end

  it "limits attempts per canonical account across sources" do
    stub_const("Authentication::RateLimit::ACCOUNT_LIMIT", 1)
    freeze_time do
      login(credentials.merge(password: "wrong synthetic phrase"), headers: { "REMOTE_ADDR" => "198.51.100.21" })
      expect(response).to have_http_status(:unauthorized)
      login(credentials, headers: { "REMOTE_ADDR" => "198.51.100.22" })
      expect(response).to have_http_status(:too_many_requests)
      login({ email: "other@example.test", password: password }, headers: { "REMOTE_ADDR" => "198.51.100.23" })
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it "fails closed when the shared limiter is unavailable" do
    allow(cache).to receive(:increment).and_return(nil)
    login
    expect(response).to have_http_status(:service_unavailable)
    expect(result.dig("error", "code")).to eq("rate_limit_unavailable")

    allow(cache).to receive(:increment).and_raise("private cache detail")
    allow(Rails.logger).to receive(:warn).and_call_original
    login
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include("private cache detail")
    expect(Rails.logger).not_to have_received(:warn).with(/private cache detail/)
  end

  it "returns a generic failure without leaking exceptions" do
    allow(Authentication::SignIn).to receive(:call).and_raise("private authentication detail")
    allow(Rails.logger).to receive(:error).and_call_original
    login
    expect(response).to have_http_status(:internal_server_error)
    expect(result.dig("error", "code")).to eq("internal_error")
    expect(response.body).not_to include("private authentication detail", password, email)
    expect(Rails.logger).not_to have_received(:error).with(/private authentication detail/)

    allow(Authentication::SignIn).to receive(:call)
      .and_return(Authentication::SignIn::Result.new(status: :unexpected, user: nil, errors: {}))
    login
    expect(response).to have_http_status(:internal_server_error)
    expect(result.dig("error", "code")).to eq("internal_error")
  end

  it "accepts a boolean remember_me flag and rejects invalid values" do
    login(credentials.merge(remember_me: true))
    expect(response).to have_http_status(:ok)
    expect(response.headers["Set-Cookie"].to_s).to include("remember_user_token=")

    login(credentials.merge(remember_me: false))
    expect(response).to have_http_status(:ok)

    login(credentials.merge(remember_me: "yes"))
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "code")).to eq("invalid_input")
    expect(result.dig("error", "fields")).to have_key("remember_me")
  end
end
