require_relative "../../tools/cleanup/runner"

RSpec.describe Cleanup do
  let(:path) { "app/services/example.rb" }
  let(:source) do
    <<~CODE
      class Example
        def active
          forgotten = 42
          true
        end

        private

        def forgotten_helper
          false
        end
      end
    CODE
  end
  let(:runner) { described_class.new }

  def candidates(text = source, hits: 0, file: path)
    lines = Array.new(text.lines.size, 1)
    lines[9..10] = [ hits, nil ]
    described_class.candidates(file, text, lines, [ 3 ], { 9 => "forgotten_helper" }).map(&:name)
  end

  it "limits removal to an unused literal and an uncovered private method" do
    expect(candidates).to eq(%w[forgotten forgotten_helper])
    expect(candidates(hits: 1)).to eq(%w[forgotten])
    expect(candidates(source.sub("private", "public"))).to eq(%w[forgotten])
    expect(candidates(source.sub("true", "forgotten_helper"))).to eq(%w[forgotten])
  end

  it "protects side effects, implicit returns, reflection, inline comments and framework code" do
    [ "compute!", "42 # keep", "42; notify!" ].each do |rhs|
      expect(candidates(source.sub("42", rhs))).not_to include("forgotten")
    end
    expect(candidates(source.sub("    true\n", ""))).to be_empty
    expect(candidates(source.sub("true", "binding"))).to be_empty
    %w[app/models/example.rb app/operations/registration/signup.rb spec/sample.rb db/seeds.rb].each do |file|
      expect(candidates(file: file)).to be_empty
    end
  end

  it "rejects invented and repeated Codex IDs" do
    expect(runner.select_ids('{"remove":[0]}', 1)).to eq([ 0 ])
    [ "-1", "1", "0,0", '"0"' ].each do |ids|
      expect { runner.select_ids(%({"remove":[#{ids}]}), 1) }.to raise_error(ArgumentError)
    end
  end

  it "never combines overlapping deletions or removes a constructor" do
    nested = source.sub("    false", "    temp = 8\n    false")
    plan = described_class.candidates(path, nested, [ 1 ] * 9 + [ 0, 0, nil, nil ], [ 10 ], { 9 => "forgotten_helper" })
    expect(plan.map(&:name)).to eq([ "forgotten_helper" ])
    constructor = source.sub("forgotten_helper", "initialize")
    expect(described_class.candidates(path, constructor, [ 1 ] * 9 + [ 0, nil, nil ], [], { 9 => "initialize" })).to be_empty
  end

  context "with disposable sources" do
    around do |example|
      Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
    end

    before do
      allow(runner).to receive(:puts)
      FileUtils.mkdir_p("app/services")
      File.write(path, source)
      allow(runner).to receive(:clean?).and_return(true)
    end

    it "uses only reviewed IDs and verifies the resulting source before accepting it" do
      plan = described_class.candidates(path, source, [ 1 ] * 9 + [ 0, nil, nil ], [ 3 ], { 9 => "forgotten_helper" })
      allow(runner).to receive(:review).with(plan).and_return([ 0, 1 ])
      expect(runner).to receive(:verify) do
        expect(File.read(path)).to eq("class Example\n  def active\n    true\n  end\nend\n")
      end
      runner.send(:fix, plan, { path => source })
      expect(File.read(path)).not_to include("forgotten")
    end

    it "leaves the file untouched if Codex declines or fails" do
      allow(runner).to receive(:review).and_return([])
      expect(runner).not_to receive(:verify)
      runner.send(:fix, [], {})
      allow(runner).to receive(:review).and_raise("review failed")
      expect { runner.send(:fix, [], {}) }.to raise_error("review failed")
      expect(File.read(path)).to eq(source)
    end

    it "keeps verified edits and never touches dirty or stale files" do
      changes = { path => [ source, source.sub("    forgotten = 42\n", "") ] }
      allow(runner).to receive(:clean?).and_return(false)
      expect { runner.apply(changes) { true } }.to raise_error(/changed/)
      expect(File.read(path)).to eq(source)
      allow(runner).to receive(:clean?).and_return(true)
      runner.apply(changes) { true }
      expect(File.read(path)).to eq(changes[path].last)
      expect { runner.apply(changes) { true } }.to raise_error(/changed/)
    end

    it "rolls back failed verification and preserves concurrent user changes" do
      expect(runner).to receive(:warn).with(/Concurrent change preserved/)
      changes = { path => [ source, source.sub("    forgotten = 42\n", "") ] }
      expect { runner.apply(changes) { raise "failed" } }.to raise_error("failed")
      expect(File.read(path)).to eq(source)
      expect { runner.apply(changes) { File.write(path, "new edit"); raise "failed" } }.to raise_error("failed")
      expect(File.read(path)).to eq("new edit")
    end
  end
end
