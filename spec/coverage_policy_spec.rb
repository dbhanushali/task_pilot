require "fileutils"
require "open3"
require "tmpdir"
require_relative "spec_helper"

RSpec.describe CoveragePolicy do
  def run_fixture(*invocations, preflight: false)
    Dir.mktmpdir do |directory|
      FileUtils.mkdir_p("#{directory}/app")
      File.write("#{directory}/app/fixture.rb", <<~RUBY)
        def fixture_status(active)
          active ? :active : :inactive
        end

        def fixture_unrelated
          :unrelated
        end
      RUBY
      # Keep the repository above 90% even when a changed line is missed.
      File.write("#{directory}/app/existing.rb", "1.to_s\n" * 12)
      code = <<~RUBY
        require "simplecov"
        files = #{(preflight ? [] : [ "app/fixture.rb" ]).inspect}
        CoveragePolicy.start(files, preflight: #{preflight})
        require_relative "app/existing"
        require_relative "app/fixture" unless ARGV.empty?
        ARGV.each do |entry|
          case entry
          when "active" then fixture_status(true)
          when "inactive" then fixture_status(false)
          when "unrelated" then fixture_unrelated
          end
        end
        CoveragePolicy.verify!(files)
      RUBY
      output, status = Open3.capture2e({ "COVERAGE" => nil }, RbConfig.ruby, "-rbundler/setup", "-r",
        File.expand_path("spec_helper", __dir__), "-e", code, *invocations, chdir: directory)
      [ output, status.success? ]
    end
  end

  it "reports exact passing line and branch counts from a fresh run" do
    output, passed = run_fixture("active", "inactive", "unrelated")
    expect(passed).to be(true), output
    expect(output).to include("Changed Ruby files: lines 4/4, branches 2/2", "Repository Ruby coverage: lines 16/16")
  end

  it "rejects an uncovered executable line even when all branches ran" do
    output, passed = run_fixture("active", "inactive")
    expect(passed).to be(false)
    expect(output).to include("lines 3/4", "branches 2/2", "uncovered lines: 6")
  end

  it "rejects a missed branch even when all executable lines ran" do
    output, passed = run_fixture("active", "unrelated")
    expect(passed).to be(false)
    expect(output).to include("lines 4/4", "branches 1/2", "uncovered branches: else at line 2")
  end

  it "rejects a file omitted from runtime coverage" do
    output, passed = run_fixture
    expect(passed).to be(false)
    expect(output).to include("app/fixture.rb: missing runtime coverage")
  end

  it "rejects coverage suppression even with fully covered counters" do
    Dir.mktmpdir do |directory|
      file = File.join(directory, "suppressed.rb")
      File.write(file, ":covered # :nocov:\n")
      expect { described_class.validate!(file, lines: [ 1 ], branches: {}) }.to raise_error(/suppression directive/)
    end
  end

  it "uses the merge base and includes shared, staged and untracked Ruby files" do
    allow(described_class).to receive(:git).with("merge-base", "HEAD", "--", "target").and_return("base\n")
    allow(described_class).to receive(:git).with("ls-tree", "-rz", "--name-only", "base", "--", "app", "lib")
      .and_return("app/shared.rb\0app/existing.rb\0lib/deleted.rb\0")
    allow(described_class).to receive(:git).with("diff", "--no-renames", "--name-only", "-z", "base", "--", "app", "lib")
      .and_return("app/shared.rb\0app/staged.rb\0lib/deleted.rb\0")
    allow(Dir).to receive(:glob).and_call_original
    allow(Dir).to receive(:glob).with(described_class::SOURCES, File::FNM_DOTMATCH)
      .and_return(%w[app/shared.rb app/existing.rb app/staged.rb app/validators/new.rb lib/support/new.rb])

    expect(described_class.changed_files("target")).to eq(%w[app/shared.rb app/staged.rb app/validators/new.rb lib/support/new.rb])
  end

  it "fails closed if the requested base is unavailable" do
    expect { described_class.changed_files("invalid..target") }.to raise_error(/Cannot determine coverage scope/)
  end

  it "rejects missing branch measurements" do
    expect { described_class.validate!(__FILE__, lines: [ 1 ]) }.to raise_error(/missing line or branch measurements/)
  end

  it "rejects invalid runtime hit counts" do
    expect { described_class.validate!(__FILE__, lines: [ -1 ], branches: {}) }.to raise_error(/invalid runtime hit counts/)
    expect { described_class.validate!(__FILE__, lines: [ 1 ], branches: { test: { then: nil } }) }.to raise_error(/invalid runtime hit counts/)
  end

  it "does not accept an empty scope for signoff" do
    expect { described_class.start([]) }.to raise_error(/empty coverage scope/)
  end

  it "permits only an explicit preflight for an empty diff" do
    output, passed = run_fixture("active", "inactive", "unrelated", preflight: true)
    expect(passed).to be(true), output
    expect(output).to include("preflight only")
  end

  it "rejects skipped, pending and filtered examples" do
    examples = [ :pending, nil ].map do |status|
      result = RSpec::Core::Example::ExecutionResult.new
      result.status = status
      instance_double(RSpec::Core::Example, location: status ? "pending" : "filtered", execution_result: result)
    end
    files = Dir.glob("spec/**/*_spec.rb").map { |file| File.expand_path(file) }
    expect { described_class.verify_suite!(examples, files) }.to raise_error(/Incomplete examples: pending, filtered/)
  end

  it "rejects a partial file selection" do
    expect { described_class.verify_suite!([], []) }.to raise_error(/requires the full suite/)
  end
end
