require_relative "runner"

tool = File.basename($PROGRAM_NAME)
autopilot = tool == "autopilot"
usage = autopilot ? "Usage: bin/autopilot [--fix]" : "Usage: bin/#{tool} --scan | --fix | --verify"
if ARGV == [ "--help" ] || ARGV == [ "-h" ]
  puts usage
  exit
end
if autopilot
  abort usage unless ARGV.empty? || ARGV == [ "--fix" ]
  tool = "maintain"
elsif ARGV.size != 1 || !%w[--scan --fix --verify].include?(ARGV.first)
  abort usage
end

ENV["RAILS_ENV"] = "test"
ENV["TEST_DATABASE_URL"] ||= "postgresql:///task_pilot_cleanup_test"
ENV["COVERAGE_PREFLIGHT"] = "1"
ENV["VERIFY_MIGRATIONS"] = "1"
ENV["RUBOCOP_CACHE_ROOT"] = "tmp/rubocop"

begin
  system("bin/secrets", "--all", exception: true) if ARGV.first == "--fix"
  if autopilot
    require_relative "../performance/setup"
    install_packages("tools/deduplicate")
    env = Cleanup::TOOL_BUNDLE.merge("BUNDLE_FROZEN" => "true")
    system(env, "bundle", "install", exception: true) unless system(env, "bundle", "check")
  end
  Cleanup.new.run(ARGV.first || "--scan", tool: tool, autopilot: autopilot)
rescue StandardError => error
  abort "#{tool} failed: #{error.message}"
end
