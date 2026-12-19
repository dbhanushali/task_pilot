RSpec.describe Authentication::RateLimit do
  include ActiveSupport::Testing::TimeHelpers

  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:email) { "pilot+limit@example.test" }
  let(:env) { { "REMOTE_ADDR" => "198.51.100.10" } }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  it "allows attempts under the source and account limits" do
    freeze_time do
      expect(described_class.check(env, email)).to be_nil
    end
  end

  it "limits repeated attempts per source with a retry delay" do
    stub_const("Authentication::RateLimit::SOURCE_LIMIT", 1)
    freeze_time do
      expect(described_class.check(env, email)).to be_nil
      expect(described_class.check(env, "other@example.test")).to be_between(1, described_class::SOURCE_WINDOW)
      expect(described_class.check({ "REMOTE_ADDR" => "198.51.100.11" }, email)).to be_nil
    end
  end

  it "limits repeated attempts per canonical account across sources" do
    stub_const("Authentication::RateLimit::ACCOUNT_LIMIT", 1)
    freeze_time do
      expect(described_class.check({ "REMOTE_ADDR" => "198.51.100.10" }, email)).to be_nil
      expect(described_class.check({ "REMOTE_ADDR" => "198.51.100.11" }, "  PILOT+LIMIT@Example.Test "))
        .to be_between(1, described_class::ACCOUNT_WINDOW)
      expect(described_class.check({ "REMOTE_ADDR" => "198.51.100.12" }, "other@example.test")).to be_nil
    end
  end

  it "uses the forwarded client only from an explicitly trusted proxy" do
    settings = Rails.configuration.x.registration
    previous = settings.trusted_proxies
    settings.trusted_proxies = [ IPAddr.new("10.20.30.40/32") ]
    stub_const("Authentication::RateLimit::SOURCE_LIMIT", 1)
    proxy_env = { "REMOTE_ADDR" => "10.20.30.40", "HTTP_X_FORWARDED_FOR" => "198.51.100.1" }

    freeze_time do
      expect(described_class.check(proxy_env, email)).to be_nil
      expect(described_class.check(proxy_env, "other@example.test")).to be_between(1, described_class::SOURCE_WINDOW)
      expect(described_class.check(proxy_env.merge("HTTP_X_FORWARDED_FOR" => "198.51.100.2"), email)).to be_nil
    end
  ensure
    settings.trusted_proxies = previous
  end

  it "fails closed when the shared counter is unavailable or malformed" do
    [ nil, 0 ].each do |value|
      allow(cache).to receive(:increment).and_return(value)
      expect(described_class.check(env, email)).to eq(:unavailable)
    end
    allow(cache).to receive(:increment).and_raise(NotImplementedError, "private backend detail")
    allow(Rails.logger).to receive(:warn).and_call_original
    expect(described_class.check(env, email)).to eq(:unavailable)
    expect(Rails.logger).to have_received(:warn).with("Authentication rate limit failed (NotImplementedError)")
  end

  it "fails closed when the client address cannot be parsed" do
    expect(described_class.check({}, email)).to eq(:unavailable)
  end
end
