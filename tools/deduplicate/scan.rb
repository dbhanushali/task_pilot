class Cleanup
  def scan_duplicates(mode, coverage)
    spans = Hash.new { |hash, path| hash[path] = [] }
    flay = capture("bundle", "exec", "flay", "--mass", "10", "app", "lib", "spec", env: TOOL_BUNDLE)
    @report << "## Flay structural matches\n\n```\n#{flay.strip}\n```"
    flay.scan(/^  ((?:app|lib)\/[^:]+\.rb):(\d+)$/) do |file, line|
      spans[file] << (line.to_i..line.to_i)
    end

    pairs = clone_pairs
    @report << "## jscpd (#{pairs.size} pairs)"
    pairs.each do |pair|
      locations = pair.fetch_values("firstFile", "secondFile").map do |item|
        path = item.fetch("name").delete_prefix("#{Dir.pwd}/")
        first, last = item.fetch_values("start", "end")
        spans[path] << (first..last) if path.end_with?(".rb")
        "`#{path}:#{first}-#{last}`"
      end
      @report << "- #{locations.join(' and ')}"
    end

    lint = capture("bin/rubocop", "--only", "Lint/DuplicateMethods,Lint/DuplicateBranch",
      "--format", "json", "app", "lib", codes: [ 0, 1 ])
    results = JSON.parse(lint)
    @report << "## RuboCop (#{results.fetch('summary').fetch('offense_count')} offenses)"
    results.fetch("files").each do |file|
      file.fetch("offenses").each do |offense|
        @report << "- `#{file.fetch('path')}:#{offense.fetch('location').fetch('start_line')}` #{offense.fetch('cop_name')}"
        spans.delete(file.fetch("path"))
      end
    end

    plans = duplicates(coverage, spans.except(*@pending.keys))
    puts "#{pairs.size} jscpd pairs. #{plans.size} eligible consolidations."
    @report << "## Eligible consolidations (#{plans.size})"
    plans.each_with_index { |plan, id| @report << "- #{id} #{plan.kind} `#{plan.name}` in #{plan.locations.join(', ')}" }
    return if mode == "--scan" || plans.empty?

    selected = review(plans, action: "consolidations").map { |id| plans.fetch(id) }
    @report << "Codex selected #{selected.size} consolidations."
    selected.each do |plan|
      stage(plan.changes, [ "Consolidated `#{plan.name}` in #{plan.locations.join(', ')}." ])
    end
  end

  private

  def clone_pairs
    Dir.mktmpdir do |dir|
      check("tools/deduplicate/node_modules/.bin/jscpd", "--absolute", "--reporters", "json",
        "--output", dir, "--min-lines", "4", "--min-tokens", "25", "app", "lib", "spec")
      JSON.parse(File.read(File.join(dir, "jscpd-report.json"))).fetch("duplicates")
    end
  end
end
