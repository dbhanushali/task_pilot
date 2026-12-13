require "digest"
require "open3"
require "ripper"

module CoveragePolicy
  SOURCES = "{app,lib}/**/*.rb"
  GROUP = "Changed Ruby files"

  def self.git(*args)
    output, error, status = Open3.capture3("git", *args)
    raise "Cannot determine coverage scope: #{error.strip}" unless status.success?

    output
  end

  def self.changed_files(base)
    # Diff includes index and working-tree edits. The filesystem also catches untracked files.
    commit = git("merge-base", "HEAD", "--", base).strip
    tracked = git("ls-tree", "-rz", "--name-only", commit, "--", "app", "lib").split("\0")
    changed = git("diff", "--no-renames", "--name-only", "-z", commit, "--", "app", "lib").split("\0")
    sources = Dir.glob(SOURCES, File::FNM_DOTMATCH)
    ((sources - tracked) | (sources & changed)).sort
  end

  def self.snapshot(base)
    changed_files(base).to_h { |file| [ file, Digest::SHA256.file(file).hexdigest ] }
  end

  def self.start(files, preflight: false)
    if files.empty?
      raise "Cannot sign off on an empty coverage scope. Check COVERAGE_BASE." unless preflight

      warn "No Ruby changes (preflight only)."
    end

    require "simplecov"
    SimpleCov.start "rails" do
      cover CoveragePolicy::SOURCES
      group(CoveragePolicy::GROUP) { |source| files.include?(source.project_filename) }
      merging false
      coverage :line, minimum: 90 do
        files.each { |file| maximum_missed 0, per: file }
      end
      coverage :branch do
        files.each { |file| maximum_missed 0, per: file }
      end
    end
  end

  def self.validate!(file, data)
    raise "#{file}: missing runtime coverage" unless data
    unless data[:lines].is_a?(Array) && data[:branches].is_a?(Hash)
      raise "#{file}: missing line or branch measurements"
    end

    valid = ->(hits) { hits.is_a?(Integer) && hits >= 0 }
    unless data[:lines].compact.all?(&valid) && data[:branches].values.all? { |outcomes| outcomes.is_a?(Hash) && outcomes.values.all?(&valid) }
      raise "#{file}: invalid runtime hit counts"
    end

    Ripper.lex(File.read(file)).each do |_, type, text|
      if type == :on_comment && text.match?(/:nocov:|simplecov\s*:\s*disable|coverage\s*:\s*off/i)
        raise "#{file}: coverage suppression directive"
      end
    end
  end

  def self.verify!(files)
    raise "Coverage measurement unavailable" unless Coverage.running?

    # Read the unsuppressed counters before SimpleCov finalizes its report.
    raw = Coverage.peek_result
    puts
    files.each do |file|
      data = raw[File.expand_path(file)]
      validate!(file, data)
      lines = data[:lines]
      branches = data[:branches].values.flat_map(&:to_a)
      missed_lines = lines.each_index.filter_map { |index| index + 1 if lines[index] == 0 }
      missed_branches = branches.filter_map { |(type, _, line), hits| "#{type} at line #{line}" if hits.zero? }
      puts "#{file}: lines #{lines.compact.count(&:positive?)}/#{lines.compact.size}, " \
           "branches #{branches.size - missed_branches.size}/#{branches.size}"
      puts "  uncovered lines: #{missed_lines.join(', ')}" if missed_lines.any?
      puts "  uncovered branches: #{missed_branches.join(', ')}" if missed_branches.any?
    end

    result = SimpleCov.result
    missing = Dir.glob(SOURCES, File::FNM_DOTMATCH) - result.files.map(&:project_filename)
    raise "SimpleCov omitted files: #{missing.join(', ')}" if missing.any?

    report(GROUP, result.groups.fetch(GROUP)) unless files.empty?
    report("Repository Ruby coverage", result)
  end

  def self.report(label, result)
    lines, branches = result.coverage_statistics.values_at(:line, :branch)
    raise "#{label} measurements unavailable" unless lines && branches
    raise "No repository lines measured" if label != GROUP && lines.total.zero?

    puts "#{label}: lines #{lines.covered}/#{lines.total}, branches #{branches.covered}/#{branches.total}"
  end

  def self.verify_suite!(examples, loaded)
    missing = Dir.glob("spec/**/*_spec.rb", File::FNM_DOTMATCH).map { |file| File.expand_path(file) } - loaded.to_a
    raise "Coverage requires the full suite. Missing: #{missing.join(', ')}" if missing.any?
    raise "No RSpec examples discovered" if examples.empty?

    incomplete = examples.reject { |example| example.execution_result.status == :passed }
    raise "Incomplete examples: #{incomplete.map(&:location).join(', ')}" if incomplete.any?
  end
end

if ENV["COVERAGE"] == "1"
  abort "Start coverage before Rails loads in test" if defined?(Rails) || ENV.fetch("RAILS_ENV", "test") != "test"
  abort "Coverage requires a real run without SPEC_OPTS" if RSpec.configuration.dry_run? || !ENV["SPEC_OPTS"].to_s.strip.empty?

  base = ENV.fetch("COVERAGE_BASE") do
    system("git", "show-ref", "--verify", "--quiet", "refs/heads/develop") ? "develop" : "origin/develop"
  end
  sources = CoveragePolicy.snapshot(base)
  CoveragePolicy.start(sources.keys, preflight: ENV["COVERAGE_PREFLIGHT"] == "1")

  RSpec.configure do |config|
    config.after(:suite) do
      CoveragePolicy.verify_suite!(RSpec.world.all_examples, config.loaded_spec_files)
      raise "Coverage scope or source changed during the run" unless sources == CoveragePolicy.snapshot(base)

      CoveragePolicy.verify!(sources.keys)
    end
  end
end
