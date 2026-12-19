RSpec.describe TaskPilot::SessionTransport do
  let(:captured) { {} }
  let(:endpoint) { ->(env) { captured[:env] = env; [ 201, {}, [ "ok" ] ] } }
  let(:transport) { described_class.new(endpoint) }

  def env_for(body = '{"email":"pilot@example.test","password":"synthetic"}', **overrides)
    env = Rack::MockRequest.env_for("/api/v1/sessions", method: "POST", input: body)
    env.merge("CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => "198.51.100.10").merge(overrides)
  end

  it "passes non-session and non-POST requests through unchanged" do
    expect(transport.call(env_for.merge("PATH_INFO" => "/login"))).to eq([ 201, {}, [ "ok" ] ])
    expect(transport.call(env_for.merge("REQUEST_METHOD" => "GET"))).to eq([ 201, {}, [ "ok" ] ])
  end

  it "requires uncompressed application/json" do
    [ "text/plain", "application/x-www-form-urlencoded", "" ].each do |type|
      status, _, body = transport.call(env_for.merge("CONTENT_TYPE" => type))
      expect(status).to eq(415)
      expect(JSON.parse(body.join).dig("error", "code")).to eq("unsupported_media_type")
    end
    status, = transport.call(env_for.merge("HTTP_CONTENT_ENCODING" => "gzip"))
    expect(status).to eq(415)
    expect(transport.call(env_for.merge("HTTP_CONTENT_ENCODING" => "identity")).first).to eq(201)
  end

  it "keeps query strings out of the login boundary" do
    status, _, body = transport.call(env_for.merge("QUERY_STRING" => "role=admin"))
    expect(status).to eq(400)
    expect(JSON.parse(body.join).dig("error", "code")).to eq("query_not_allowed")
  end

  it "rejects declared and actual bodies above 16 KiB" do
    status, _, body = transport.call(env_for.merge("CONTENT_LENGTH" => (described_class::MAX_BYTES + 1).to_s))
    expect(status).to eq(413)
    expect(JSON.parse(body.join).dig("error", "code")).to eq("payload_too_large")

    status, _, body = transport.call(env_for(" " * (described_class::MAX_BYTES + 1), "CONTENT_LENGTH" => nil))
    expect(status).to eq(413)
    expect(JSON.parse(body.join).dig("error", "code")).to eq("payload_too_large")
  end

  it "returns a generic error for a missing or unreadable stream" do
    [ nil, Object.new.tap { |object| def object.read(*) = raise(IOError, "private stream detail") } ].each do |stream|
      status, _, body = transport.call(env_for.merge("rack.input" => stream, "CONTENT_LENGTH" => "5"))
      expect(status).to eq(400)
      expect(JSON.parse(body.join).dig("error", "code")).to eq("invalid_json")
      expect(body.join).not_to include("private stream detail")
    end
  end

  it "bounds the stream before the controller parses it" do
    body = '{"email":"pilot@example.test","password":"synthetic"}'
    expect(transport.call(env_for(body))).to eq([ 201, {}, [ "ok" ] ])

    env = captured.fetch(:env)
    expect(env.fetch(described_class::BODY)).to eq(body)
    expect(env["CONTENT_LENGTH"]).to eq("0")
    expect(env["rack.input"].read).to eq("")
  end
end
