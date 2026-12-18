require_relative "../../tools/cleanup/runner"

RSpec.describe "Ruby deduplication" do
  let(:runner) { Cleanup.new }
  let(:one) { "app/services/billing/invoice.rb" }
  let(:two) { "app/services/billing/order.rb" }
  let(:target) { "app/services/billing/format_amount.rb" }
  let(:source) do
    <<~CODE
      class Billing::Invoice
        def call(value)
          format_amount(value)
        end

        private

        def format_amount(value)
          normalized = value.strip.downcase
          normalized = normalized.delete_prefix("usd")
          normalized.split(".").first.to_i
        end
      end
    CODE
  end

  around do |example|
    Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
  end

  before do
    FileUtils.mkdir_p(File.dirname(one))
    File.write(one, source)
    File.write(two, source.sub("Invoice", "Order"))
    allow(runner).to receive(:clean?).and_return(true)
    allow(runner).to receive(:available?).and_return(true)
    allow(runner).to receive(:puts)
  end

  def measurements(hits: 1)
    [ one, two ].to_h do |path|
      lines = File.readlines(path, chomp: true)
      [ path, { "source" => lines, "lines" => Array.new(lines.length, hits) } ]
    end
  end

  def plans(hits: 1)
    runner.duplicates(measurements(hits: hits), { one => [ 1..100 ], two => [ 1..100 ] })
  end

  it "extracts one private implementation for all matching siblings, preserving callers" do
    group = plans.sole
    expect(group.changes.keys).to contain_exactly(one, two, target)
    runner.apply(group.changes) do
      stub_const("Billing", Module.new)
      load File.expand_path(target)
      [ one, two ].each { |file| load File.expand_path(file) }
      [ Billing::Invoice, Billing::Order ].each do |klass|
        expect(klass.new.call(" USD25.99 ")).to eq(25)
        expect(klass.private_instance_methods).to include(:format_amount)
        expect(klass.instance_method(:format_amount).owner).to eq(Billing::FormatAmount)
      end
    end
    expect(plans).to be_empty
  end

  it "shares identical same-class private implementations without adding a module" do
    copy = source[/  def format_amount.*?^  end/m].sub("format_amount", "display_amount")
    File.write(one, source.sub(/^end$/, "\n#{copy}\nend"))
    allow(runner).to receive(:clean?).with(two).and_return(false)
    change = plans.sole.changes.fetch(one).last
    expect(change).to include("alias display_amount format_amount")
    expect(change.scan("delete_prefix").length).to eq(1)
  end

  it "rejects different literals, uncovered logic, protected paths and dynamic dispatch" do
    expect(plans(hits: 0)).to be_empty
    expect(runner.duplicates({}, {})).to be_empty
    File.write(two, File.read(two).sub("usd", "eur"))
    expect(plans).to be_empty
    [ "super", "__method__", "@amount", "Billing::DEFAULT", "yield", "send(:charge)" ].each do |expression|
      File.write(one, source.sub("value.strip", expression))
      File.write(two, source.sub("Invoice", "Order").sub("value.strip", expression))
      expect(plans).to be_empty
    end
    expect(Cleanup.eligible?("app/operations/registration/signup.rb", source)).to be(false)
  end

  it "leaves dirty sources and occupied destinations untouched" do
    allow(runner).to receive(:clean?).with(two).and_return(false)
    expect(plans).to be_empty
    allow(runner).to receive(:clean?).with(two).and_return(true)
    changes = plans.sole.changes
    File.write(target, "developer edit")
    expect { runner.apply(changes) { true } }.to raise_error(/changed|exist/i)
    expect(File.read(one)).to eq(source)
    expect(File.read(target)).to eq("developer edit")
  end

  def stub_analysis
    expect(runner).to receive(:baseline).once.and_return(measurements)
    allow(runner).to receive(:capture).and_return(
      "1) IDENTICAL code found in :defn\n  #{one}:8\n  #{two}:8\n",
      '{"summary":{"offense_count":0},"files":[]}'
    )
    allow(runner).to receive(:clone_pairs).and_return([])
  end

  it "scans without invoking Codex or applying changes" do
    stub_analysis
    expect(runner).not_to receive(:review)
    expect(runner).not_to receive(:apply)
    runner.run("--scan", tool: "deduplicate")
    expect(File.read("tmp/reports/duplicate_code.md")).to include("Eligible consolidations (1)")
  end

  it "restores both stages and removes only its own new file on verification failure" do
    stub_analysis
    File.write("other.rb", "original")
    expect(runner).to receive(:scan) do
      runner.send(:stage, { "other.rb" => [ "original", "cleaned" ] }, [ "cleaned" ])
    end
    expect(runner).to receive(:review).with(anything, action: "consolidations").and_return([ 0 ])
    expect(runner).to receive(:verify).once do
      expect(File.read("other.rb")).to eq("cleaned")
      expect(File.read(target)).to include("module Billing::FormatAmount")
      expect(File.read(two)).to include("include ::Billing::FormatAmount")
      raise "verification failed"
    end
    expect { runner.run("--fix", tool: "maintain") }.to raise_error("verification failed")
    expect(File.read("tmp/reports/maintenance.md")).to include("Stopped before completion")
    expect(File.read("other.rb")).to eq("original")
    expect(File.read(one)).to eq(source)
    expect(File.read(two)).to eq(source.sub("Invoice", "Order"))
    expect(File.exist?(target)).to be(false)
  end
end
