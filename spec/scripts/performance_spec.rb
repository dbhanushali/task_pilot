require_relative "../../tools/performance/support"

RSpec.describe Performance do
  it "only derives a disposable test database from the existing test connection" do
    url = described_class.database_url("postgresql://localhost:5432/source_test?pool=5", "task_pilot_perf_123456789abc_test")
    expect(url).to eq("postgresql://localhost:5432/task_pilot_perf_123456789abc_test?pool=5")
    expect { described_class.database_url("postgresql:///source_test?database=shared", "task_pilot_perf_123456789abc_test") }.to raise_error(ArgumentError)
    expect { described_class.database_url("postgresql:///source_test", "shared") }.to raise_error(ArgumentError)
  end

  it "allows only local API paths with no embedded secrets or redirects" do
    expect(described_class.paths([ "/api/v1/registrations/policies" ])).to eq([ "/api/v1/registrations/policies" ])
    [ [], [ "https://example.test/api/v1/users" ], [ "/api/v1/../admin" ], [ "/api/v1/users?token=x" ], [ "//example.test" ] ].each do |paths|
      expect { described_class.paths(paths) }.to raise_error(ArgumentError)
    end
  end

  it "fails when the slow profile did not actually inject delay or metrics are missing" do
    expect { described_class.check_proxy!(110) }.not_to raise_error
    [ nil, 0, 65 ].each do |duration|
      expect { described_class.check_proxy!(duration) }.to raise_error(/latency/)
    end
  end

  it "rejects inconsistent k6 reports even if the command exits successfully" do
    report = { "requests" => 23, "failed" => 0, "checksFailed" => 0, "p95Ms" => 155.0 }
    expect { described_class.check_api!(report, 23, 2000) }.not_to raise_error
    [ { "requests" => 0 }, { "failed" => 23 }, { "checksFailed" => 1 }, { "p95Ms" => 2500 } ].each do |bad|
      expect { described_class.check_api!(report.merge(bad), 23, 2000) }.to raise_error(/API/)
    end
  end

  it "reuses verification for a read-only autopilot run and never requests a fix" do
    require_relative "../../tools/cleanup/runner"
    runner = Cleanup.new
    allow(runner).to receive(:puts)
    expect(runner).to receive(:baseline).with(verify_all: true).and_return({})
    expect(runner).to receive(:scan).with("--scan", {})
    expect(runner).to receive(:scan_duplicates).with("--scan", {})
    expect(runner).not_to receive(:apply)
    Dir.mktmpdir { |dir| Dir.chdir(dir) { runner.run("--scan", tool: "maintain", autopilot: true) } }
  end
end
