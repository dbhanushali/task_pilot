RSpec.describe "Password reset JSON API", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+reset@example.test" }
  let!(:user) do
    User.create!(name: "Asha Pilot", email: email, password: password, confirmed_at: Time.current)
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def request_reset(payload = { email: email }, headers: {})
    body = payload.is_a?(String) ? payload : payload.to_json
    post "/api/v1/passwords", params: body,
      headers: { "CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => "198.51.100.10" }.merge(headers)
  end

  def reset_password(payload, headers: {})
    body = payload.is_a?(String) ? payload : payload.to_json
    put "/api/v1/passwords", params: body,
      headers: { "CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => "198.51.100.10" }.merge(headers)
  end

  def result
    JSON.parse(response.body)
  end

  it "sends reset instructions for a known address" do
    request_reset
    expect(response).to have_http_status(:accepted)
    expect(result).to eq("status" => "accepted", "message" => "If eligible, check your email for next steps.")
  end

  it "returns the same acknowledgement for an unknown address" do
    request_reset({ email: "unknown@example.test" })
    expect(response).to have_http_status(:accepted)
    expect(result.dig("status")).to eq("accepted")
  end

  it "rejects an invalid email" do
    request_reset({ email: "not-an-email" })
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "code")).to eq("invalid_input")
    expect(result.dig("error", "fields")).to have_key("email")
  end

  it "limits reset requests per source" do
    stub_const("Authentication::RateLimit::SOURCE_LIMIT", 1)
    freeze_time do
      request_reset
      expect(response).to have_http_status(:accepted)
      request_reset
      expect(response).to have_http_status(:too_many_requests)
      expect(result.dig("error", "code")).to eq("rate_limited")
    end
  end

  it "fails closed when the limiter is unavailable" do
    allow(cache).to receive(:increment).and_return(nil)
    request_reset
    expect(response).to have_http_status(:service_unavailable)
    expect(result.dig("error", "code")).to eq("rate_limit_unavailable")

    allow(cache).to receive(:increment).and_raise("private cache detail")
    request_reset
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include("private cache detail")
  end

  it "rejects malformed, duplicate and non-object JSON" do
    [ "{broken", '{\"email\":\"a\",\"email\":\"b\"}', "[]", "null" ].each do |body|
      request_reset(body)
      expect(response).to have_http_status(:bad_request)
      expect(result.dig("error", "code")).to eq("invalid_json")
    end
  end

  it "rejects invalid UTF-8 JSON" do
    request_reset("{\"email\":\"\xff\"}".b)
    expect(response).to have_http_status(:bad_request)
    expect(result.dig("error", "code")).to eq("invalid_json")
  end

  it "rejects missing transport metadata" do
    status, _, body = Api::V1::PasswordsController.action(:create).call(
      Rack::MockRequest.env_for("/api/v1/passwords", method: "POST")
    )
    expect(status).to eq(400)
    chunks = []
    body.each { |chunk| chunks << chunk }
    expect(JSON.parse(chunks.join).dig("error", "code")).to eq("invalid_json")
  end

  it "enforces content type, query rejection and body bounds" do
    [ "text/plain", "" ].each do |type|
      request_reset({ email: email }, headers: { "CONTENT_TYPE" => type })
      expect(response).to have_http_status(:unsupported_media_type)
    end
    post "/api/v1/passwords?extra=1", params: { email: email }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:bad_request)
    expect(result.dig("error", "code")).to eq("query_not_allowed")
    request_reset(" " * (TaskPilot::PasswordTransport::MAX_BYTES + 1))
    expect(response).to have_http_status(:content_too_large)
  end

  it "rejects an oversized body reported with a small content length" do
    env = Rack::MockRequest.env_for("/api/v1/passwords", method: "POST",
      "CONTENT_TYPE" => "application/json", "CONTENT_LENGTH" => "10")
    env["rack.input"] = StringIO.new("x" * (TaskPilot::PasswordTransport::MAX_BYTES + 1))
    status, _, body = TaskPilot::PasswordTransport.new(->(_e) { [ 200, {}, [ "ok" ] ] }).call(env)
    expect(status).to eq(413)
    chunks = []
    body.each { |chunk| chunks << chunk }
    expect(JSON.parse(chunks.join).dig("error", "code")).to eq("payload_too_large")
  end

  it "treats a missing body stream as invalid json" do
    env = Rack::MockRequest.env_for("/api/v1/passwords", method: "POST",
      "CONTENT_TYPE" => "application/json", "CONTENT_LENGTH" => "0")
    env["rack.input"] = nil
    status, _, body = TaskPilot::PasswordTransport.new(->(_e) { [ 200, {}, [ "ok" ] ] }).call(env)
    expect(status).to eq(400)
    chunks = []
    body.each { |chunk| chunks << chunk }
    expect(JSON.parse(chunks.join).dig("error", "code")).to eq("invalid_json")
  end

  it "raises IOError body read as invalid json" do
    env = Rack::MockRequest.env_for("/api/v1/passwords", method: "POST",
      "CONTENT_TYPE" => "application/json", "CONTENT_LENGTH" => "2")
    env["rack.input"] = StringIO.new("{}")
    allow(env["rack.input"]).to receive(:read).and_raise(IOError)
    status, _, body = TaskPilot::PasswordTransport.new(->(_e) { [ 200, {}, [ "ok" ] ] }).call(env)
    expect(status).to eq(400)
  end

  it "resets the password and signs the user in" do
    token = user.send(:set_reset_password_token)
    reset_password({ reset_password_token: token, password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" })
    expect(response).to have_http_status(:ok)
    expect(result).to eq("status" => "password_reset", "user" => { "name" => "Asha Pilot" })
    expect(response.headers["Set-Cookie"]).to include("_task_pilot_session=")
  end

  it "rejects an invalid reset token" do
    reset_password({ reset_password_token: "0" * 10, password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" })
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "code")).to eq("invalid_input")
  end

  it "rejects missing reset fields" do
    reset_password({})
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "code")).to eq("invalid_input")
    expect(result.dig("error", "fields")).to have_key("reset_password_token")
  end

  it "reports a missing token while other fields are valid" do
    reset_password({ password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" })
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "fields")).to have_key("reset_password_token")
    expect(result.dig("error", "fields")).not_to have_key("password")
  end

  it "reports mixed missing reset fields" do
    reset_password({ reset_password_token: "valid-token", password: "" })
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "fields")).to have_key("password")
    expect(result.dig("error", "fields")).to have_key("password_confirmation")
    expect(result.dig("error", "fields")).not_to have_key("reset_password_token")
  end

  it "rejects malformed update JSON" do
    reset_password("{broken")
    expect(response).to have_http_status(:bad_request)
    expect(result.dig("error", "code")).to eq("invalid_json")
  end

  it "rejects missing update transport metadata" do
    status, _, body = Api::V1::PasswordsController.action(:update).call(
      Rack::MockRequest.env_for("/api/v1/passwords", method: "PUT")
    )
    expect(status).to eq(400)
    chunks = []
    body.each { |chunk| chunks << chunk }
    expect(JSON.parse(chunks.join).dig("error", "code")).to eq("invalid_json")
  end
end
