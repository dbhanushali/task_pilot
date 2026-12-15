RSpec.describe "Registration JSON API", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let!(:publication) { create(:registration_policy_publication) }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:attributes) do
    {
      name: "Synthetic Registrant", organization_name: "Synthetic Workspace",
      email: "synthetic+signup@example.test", password: "synthetic registration phrase",
      password_confirmation: "synthetic registration phrase", terms_accepted: true, privacy_acknowledged: true
    }
  end
  let(:headers) do
    { "CONTENT_TYPE" => "application/json", "HTTP_IF_MATCH" => publication.revision }
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def submit(body = attributes.to_json, headers: self.headers, path: "/api/v1/registrations")
    post path, params: body, headers: headers
  end

  def result
    JSON.parse(response.body)
  end

  def row_counts
    [ User.count, Organization.count, Membership.count, RegistrationPolicyAcceptance.count, RegistrationDelivery.count ]
  end

  def public_headers
    response.headers.to_h.except("x-request-id", "X-Request-Id", "x-runtime", "X-Runtime")
  end

  it "returns the same generic response for a new signup, repeat, and case variant" do
    expect { submit }.to change { row_counts }.from([ 0, 0, 0, 0, 0 ]).to([ 1, 1, 1, 2, 1 ])
    expect(response).to have_http_status(:accepted)
    expect(result).to eq("status" => "accepted", "message" => "If eligible, check your email for next steps.")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers).not_to have_key("Set-Cookie")
    expect(response.headers).not_to have_key("Location")
    expect(ActionMailer::Base.deliveries).to be_empty
    body, first_headers = response.body, public_headers

    expect { submit(attributes.merge(email: attributes[:email].upcase).to_json) }.not_to change { row_counts }
    expect(response).to have_http_status(:accepted)
    expect(response.body).to eq(body)
    expect(public_headers).to eq(first_headers)

    User.create!(name: "Existing verified address", email: "established@example.test")
    expect { submit(attributes.merge(email: "established@example.test").to_json) }.not_to change { row_counts }
    expect(response).to have_http_status(:accepted)
    expect(response.body).to eq(body)
    expect(public_headers).to eq(first_headers)
  end

  it "accepts an anonymous JSON request even if browser or bearer credentials are present without accepting them as identity" do
    original = User.create!(name: "Established", email: "established@example.test")
    expect do
      submit(headers: headers.merge("HTTP_COOKIE" => "existing_session=opaque",
        "HTTP_AUTHORIZATION" => "Bearer opaque", "HTTP_ORIGIN" => "https://outside.example.test"))
    end.to change(User, :count).by(1)
    expect(response).to have_http_status(:accepted)
    expect(response.headers).not_to have_key("Set-Cookie")
    expect(response.headers).not_to have_key("Access-Control-Allow-Origin")
    expect(response.headers).not_to have_key("Access-Control-Allow-Credentials")
    expect(original.reload.memberships).to be_empty
  end

  it "screens passwords independently of ownership and accepts the full Unicode limit" do
    User.create!(name: "Established", email: "existing@example.test")
    [ "existing@example.test", attributes[:email] ].product(%w[Qwerty123456789 SpringField]).each do |email, weak|
      expect { submit(attributes.merge(email: email, password: weak, password_confirmation: weak).to_json) }
        .not_to change { row_counts }
      expect(response).to have_http_status(:unprocessable_content)
      expect(result.dig("error", "fields")).to eq("password" => "too_common")
      expect(response.body).not_to include(weak)
    end
    phrase = "🌿" * 127 + "🌲"
    submit(attributes.merge(password: phrase + "a", password_confirmation: phrase + "a").to_json)
    expect(response).to have_http_status(:unprocessable_content)
    expect(result.dig("error", "fields")).to eq("password" => "too_long", "password_confirmation" => "too_long")
    expect { submit(attributes.merge(password: phrase, password_confirmation: phrase).to_json) }.to change(User, :count).by(1)
    expect(response).to have_http_status(:accepted)
  end

  it "returns the same field errors for an existing and a fresh email" do
    User.create!(name: "Established", email: attributes[:email])
    observed = [ attributes[:email], "fresh@example.test" ].map do |email|
      expect { submit(attributes.merge(email: email, name: [], terms_accepted: "true", password_confirmation: "wrong").to_json) }
        .not_to change { row_counts }
      expect(response).to have_http_status(:unprocessable_content)
      result
    end
    expect(observed.uniq.sole).to eq("error" => {
      "code" => "invalid_input", "message" => "Check the registration fields.",
      "fields" => { "name" => "invalid_type", "terms_accepted" => "not_accepted", "password_confirmation" => "mismatch" }
    })
  end

  it "rejects injected privilege fields, wrapping, and nested values without echoing the input" do
    [
      attributes.merge(role: "secret probe", organization_id: 5, user_id: 9, registration_pending: false),
      { registration: attributes },
      attributes.merge(privacy_acknowledged: { account: "secret probe" })
    ].each do |payload|
      expect { submit(payload.to_json) }.not_to change { row_counts }
      expect(response).to have_http_status(:unprocessable_content)
      expect(result.dig("error", "code")).to eq("invalid_input")
      expect(response.body).not_to include("secret probe", attributes[:password], attributes[:email])
    end
  end

  it "handles malformed JSON, duplicate keys, invalid encoding and non-object JSON safely" do
    [ "{broken", '{"name":"a","name":"b"}', "{\"name\":\"\xff\"}".b, "[]", "null" ].each do |body|
      expect { submit(body) }.not_to change { row_counts }
      expect(response).to have_http_status(:bad_request)
      expect(result.dig("error", "code")).to eq("invalid_json")
      expect(response.body).not_to include("ParserError", "backtrace")
    end
  end

  it "enforces content type and encoding before parsing forms" do
    [ "application/x-www-form-urlencoded", "text/plain", "application/vnd.example+json", "" ].each do |type|
      submit("field=%Q0", headers: headers.merge("CONTENT_TYPE" => type))
      expect(response).to have_http_status(:unsupported_media_type)
      expect(result.dig("error", "code")).to eq("unsupported_media_type")
    end
    submit(headers: headers.merge("HTTP_CONTENT_ENCODING" => "gzip"))
    expect(response).to have_http_status(:unsupported_media_type)
  end

  it "returns a safe size error for bodies above 16 KiB" do
    expect(Registration::Signup).not_to receive(:call)
    submit(" " * (16 * 1024 + 1))
    expect(response).to have_http_status(:content_too_large)
    expect(result.dig("error", "code")).to eq("payload_too_large")
  end

  it "caps the actual stream when the declared length is absent or inaccurate" do
    transport = TaskPilot::RegistrationTransport.new(-> { raise "oversized data reached Rails" })
    [ nil, "5" ].each do |length|
      code, _, content = transport.call(
        "REQUEST_METHOD" => "POST", "PATH_INFO" => "/api/v1/registrations",
        "CONTENT_TYPE" => "application/json", "CONTENT_LENGTH" => length,
        "rack.input" => StringIO.new(" " * (16 * 1024 + 1))
      )
      expect(code).to eq(413)
      expect(JSON.parse(content.join).dig("error", "code")).to eq("payload_too_large")
    end
  end

  it "returns a generic JSON error for a missing or broken body stream" do
    broken = instance_double(StringIO)
    allow(broken).to receive(:read).and_raise(IOError, "upstream details")
    endpoint = Api::V1::RegistrationsController.action(:create)
    transport = TaskPilot::RegistrationTransport.new(endpoint)
    [ nil, broken ].each do |stream|
      env = Rack::MockRequest.env_for("/api/v1/registrations", method: "POST")
      code, _, content = transport.call(env.merge(
        "CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => "198.51.100.59", "rack.input" => stream
      ))
      expect(code).to eq(400)
      body = +""
      content.each { |chunk| body << chunk }
      expect(JSON.parse(body).dig("error", "code")).to eq("invalid_json")
      expect(body).not_to include("upstream details")
    end
    expect(endpoint.call(Rack::MockRequest.env_for("/api/v1/registrations", method: "POST")).first).to eq(400)
  end

  it "uses the same private JSON error contract before and after controller dispatch" do
    [ [ "text/plain", 415, "unsupported_media_type" ], [ "application/json", 400, "invalid_json" ] ].each do |type, status, code|
      submit("malformed", headers: { "CONTENT_TYPE" => type })
      expect(response.status).to eq(status)
      expect(response.media_type).to eq("application/json")
      expect(result.fetch("error")).to match("code" => code, "message" => a_kind_of(String))
      expect(response.headers["Cache-Control"]).to eq("no-store")
      expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
      expect(response.headers["Content-Security-Policy"]).to include("default-src 'none'")
      expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
      expect(response.headers["Set-Cookie"]).to be_nil
    end
  end

  it "keeps query values out of the JSON boundary" do
    expect { submit(path: "/api/v1/registrations?role=owner") }.not_to change { row_counts }
    expect(response).to have_http_status(:bad_request)
    expect(result.dig("error", "code")).to eq("query_not_allowed")
  end

  it "requires the displayed policy revision and fails safely when policies are stale or unavailable" do
    expect { submit(headers: headers.except("HTTP_IF_MATCH")) }.not_to change { row_counts }
    expect(response).to have_http_status(:precondition_required)
    expect(result.dig("error", "code")).to eq("policy_revision_required")

    expect { submit(headers: headers.merge("HTTP_IF_MATCH" => '"stale"')) }.not_to change { row_counts }
    expect(response).to have_http_status(:precondition_failed)
    expect(result.dig("error", "code")).to eq("policy_changed")

    publication.update!(current: false)
    expect { submit }.not_to change { row_counts }
    expect(response).to have_http_status(:service_unavailable)
    expect(result.dig("error", "code")).to eq("policies_unavailable")
  end

  it "caps work per source before validating or looking up accounts" do
    freeze_time do
      allow(Registration::Signup).to receive(:call).and_call_original
      10.times do
        submit("[]", headers: headers.merge("REMOTE_ADDR" => "198.51.100.21"))
        expect(response).to have_http_status(:bad_request)
      end
      submit(headers: headers.merge("REMOTE_ADDR" => "198.51.100.21", "HTTP_X_FORWARDED_FOR" => "203.0.113.8"))
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers.fetch("Retry-After").to_i).to be_between(1, 600)
      expect(result.dig("error", "code")).to eq("rate_limited")
      expect(Registration::Signup).not_to have_received(:call)

      submit(headers: headers.merge("REMOTE_ADDR" => "198.51.100.22"))
      expect(response).to have_http_status(:accepted)
      travel 10.minutes
      submit(headers: headers.merge("REMOTE_ADDR" => "198.51.100.21"))
      expect(response).to have_http_status(:accepted)
    end
  end

  it "caps global work across multiple sources" do
    stub_const("Registration::AbuseLimit::GLOBAL_LIMIT", 2)
    freeze_time do
      2.times do |index|
        submit("[]", headers: headers.merge("REMOTE_ADDR" => "198.51.100.#{index + 1}"))
        expect(response).to have_http_status(:bad_request)
      end
      submit(headers: headers.merge("REMOTE_ADDR" => "198.51.100.40"))
      expect(response).to have_http_status(:too_many_requests)
      expect(User.count).to eq(0)
    end
  end

  it "uses the forwarded client only when the socket peer is explicitly trusted" do
    settings = Rails.configuration.x.registration
    previous = settings.trusted_proxies
    settings.trusted_proxies = [ IPAddr.new("10.20.30.40/32") ]
    stub_const("Registration::AbuseLimit::SOURCE_LIMIT", 1)
    proxy_headers = headers.merge("REMOTE_ADDR" => "10.20.30.40")

    freeze_time do
      submit("[]", headers: proxy_headers.merge("HTTP_X_FORWARDED_FOR" => "198.51.100.1"))
      expect(response).to have_http_status(:bad_request)
      submit("[]", headers: proxy_headers.merge("HTTP_X_FORWARDED_FOR" => "198.51.100.1"))
      expect(response).to have_http_status(:too_many_requests)
      submit("[]", headers: proxy_headers.merge("HTTP_X_FORWARDED_FOR" => "198.51.100.2"))
      expect(response).to have_http_status(:bad_request)
    end
  ensure
    settings.trusted_proxies = previous
  end

  it "fails closed if the shared counter cannot reserve an attempt" do
    allow(cache).to receive(:increment).and_return(nil)
    expect(Registration::Signup).not_to receive(:call)
    submit
    expect(response).to have_http_status(:service_unavailable)
    expect(result.dig("error", "code")).to eq("rate_limit_unavailable")
  end

  it "fails closed on a backend exception without publishing error details" do
    allow(cache).to receive(:increment).and_raise("private cache response")
    allow(Rails.logger).to receive(:warn).and_call_original
    expect(Registration::Signup).not_to receive(:call)
    submit
    expect(response).to have_http_status(:service_unavailable)
    expect(result.dig("error", "code")).to eq("rate_limit_unavailable")
    expect(Rails.logger).not_to have_received(:warn).with(/private cache response/)
  end

  it "rolls back an unexpected persistence failure and redacts its message from responses and logs" do
    allow(RegistrationDelivery).to receive(:issue!).and_raise("private token and stack trace details")
    allow(Rails.logger).to receive(:error).and_call_original
    expect { submit }.not_to change { row_counts }
    expect(response).to have_http_status(:internal_server_error)
    expect(result.dig("error", "code")).to eq("internal_error")
    expect(response.body).not_to include("private token", attributes[:password], attributes[:email])
    expect(Rails.logger).not_to have_received(:error).with(/private token/)
  end

  it "handles an unknown operation result as a generic failure" do
    allow(Registration::Signup).to receive(:call).and_return(Registration::Signup::Result.new(status: :unexpected, errors: {}))
    submit
    expect(response).to have_http_status(:internal_server_error)
    expect(result.dig("error", "code")).to eq("internal_error")
  end
end
