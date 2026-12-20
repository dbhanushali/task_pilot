require "digest"
require "fileutils"
require "json"
require "open3"
require "tmpdir"

class SecretScanner
  VERSION = "8.30.1"
  DIGESTS = {
    "darwin_arm64" => "b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5",
    "darwin_x64" => "dfe101a4db2255fc85120ac7f3d25e4342c3c20cf749f2c20a18081af1952709",
    "linux_arm64" => "e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080",
    "linux_x64" => "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb"
  }.freeze
  CACHE = File.expand_path("../../tmp/git-security", __dir__)
  RULES = File.expand_path("rules.toml", __dir__)
  HOOK = "#!/bin/sh\nexec bin/secrets --staged\n"

  def run(mode)
    raise "Run from the repository root" unless git("rev-parse", "--show-prefix").strip.empty?
    Dir.mktmpdir("task-pilot-scan") do |dir|
      @dir = dir
      @binary = install_binary
      return install_hook if mode == "--install"
      return report(scan("git", "--log-opts=--all --full-history"), "history") if mode == "--history"

      staged = staged_findings
      clean = report(staged, "staged")
      return fix(staged) if mode == "--fix" && !clean
      if mode == "--all"
        working = snapshot(git("ls-files", "--cached", "--others", "--exclude-standard", "-z"), staged: false)
        clean = report(working, "working tree") && clean
      end
      clean
    end
  end

  private

  def staged_findings
    names = git("diff", "--cached", "--no-renames", "--name-only", "-z", "--diff-filter=ACMT")
    snapshot(names, staged: true)
  end

  def git(*args)
    output, _, status = Open3.capture3("git", "--literal-pathspecs", *args, binmode: true)
    raise "Git #{args.first} failed" unless status.success?
    output
  end

  def install_binary
    cpu = { "arm64" => "arm64", "aarch64" => "arm64", "x86_64" => "x64" }[RbConfig::CONFIG["host_cpu"]]
    platform = "#{RUBY_PLATFORM[/darwin|linux/]}_#{cpu}"
    digest = DIGESTS.fetch(platform) { raise "Unsupported Gitleaks platform" }
    FileUtils.mkdir_p(CACHE)
    archive = File.join(CACHE, "gitleaks.tar.gz")
    unless File.file?(archive) && Digest::SHA256.file(archive).hexdigest == digest
      url = "https://github.com/gitleaks/gitleaks/releases/download/v#{VERSION}/gitleaks_#{VERSION}_#{platform}.tar.gz"
      Dir.mktmpdir(nil, CACHE) do |temp|
        download = File.join(temp, "release")
        system("curl", "-fsSL", "--proto", "=https", "--retry", "2", "--max-time", "120", "-o", download, url, exception: true)
        raise "Gitleaks checksum mismatch" unless Digest::SHA256.file(download).hexdigest == digest
        File.rename(download, archive)
      end
    end
    system("tar", "-xzf", archive, "-C", @dir, "gitleaks", exception: true)
    File.join(@dir, "gitleaks")
  end

  def install_hook
    path = git("rev-parse", "--git-path", "hooks/pre-commit").chomp
    raise "Custom core.hooksPath detected. Chain bin/secrets --staged manually." if system("git", "config", "--get", "core.hooksPath", out: File::NULL)
    raise "Existing pre-commit hook preserved" if File.symlink?(path) || (File.exist?(path) && File.read(path) != HOOK)
    FileUtils.mkdir_p(File.dirname(path))
    File.open(path, "wx", 0o755) { |file| file.write(HOOK) } unless File.exist?(path)
    File.chmod(0o755, path)
    puts "Pre-commit secret scan enabled."
    true
  end

  def sensitive?(path)
    name = File.basename(path).downcase
    (name.match?(/\A\.env(?:\.|\z)/) && !%w[.env.example .env.sample .env.template].include?(name)) ||
      name.match?(/\A(?:id_rsa|id_ed25519|id_dsa|id_ecdsa|\.netrc|\.pgpass|\.npmrc)\z|\.(?:key|p12|pfx|jks)\z/) ||
      path.end_with?(".aws/credentials", ".docker/config.json")
  end

  # Scan full blobs, including unchanged context and partial staging. Never run checkout filters.
  def snapshot(names, staged:)
    root = Dir.mktmpdir(staged ? "index" : "worktree", @dir)
    findings = []
    files = names.split("\0").uniq
    files.each do |path|
      next if !staged && !File.exist?(path) && !File.symlink?(path)
      raise "Unsafe repository path" if path.start_with?("/") || path.split("/").include?("..")
      if sensitive?(path)
        findings << { "File" => path, "RuleID" => "private-file" }
        next
      end
      dest = File.join(root, path)
      FileUtils.mkdir_p(File.dirname(dest))
      if staged
        File.binwrite(dest, git("cat-file", "blob", ":0:#{path}"))
      else
        next if File.symlink?(path) || File.directory?(path)
        raise "Unexpected file type" unless File.file?(path) && File.realpath(path) == File.expand_path(path)
        FileUtils.copy_file(path, dest)
      end
    end
    findings + scan("dir", root).map do |item|
      path = item.fetch("File").delete_prefix("#{root}/")
      raise "Unexpected scanner path" unless files.include?(path.b)
      item.merge("File" => path)
    end
  end

  def scan(*args)
    output, _, status = Open3.capture3(@binary, *args, "--redact=100", "--no-banner", "--log-level", "error",
      "--config", RULES, "--gitleaks-ignore-path", @dir, "--ignore-gitleaks-allow", "--exit-code", "42",
      "--report-format", "json", "--report-path", "-")
    raise "Gitleaks failed. Check scanner installation and rules." unless [ 0, 42 ].include?(status.exitstatus)
    rows = JSON.parse(output)
    raise "Invalid Gitleaks result" unless rows.is_a?(Array) && rows.empty? == status.success?
    rows
  rescue JSON::ParserError
    raise "Unreadable Gitleaks result"
  end

  def report(rows, scope)
    rows.each do |item|
      location = [ item.fetch("File").dump, item["StartLine"], item["Commit"]&.slice(0, 12) ].compact.join(":")
      warn "#{scope} #{location} (#{item.fetch('RuleID')})"
    end
    puts "#{scope}: #{rows.size} potential secret(s)"
    rows.empty?
  end

  def fix(rows)
    paths = rows.map { |row| row.fetch("File") }.uniq
    unless system("git", "--literal-pathspecs", "diff", "--quiet", "--", *paths)
      warn "Partial staging or local changes detected. Index preserved. Review the flagged paths."
      return false
    end
    if system("git", "rev-parse", "--verify", "--quiet", "HEAD", out: File::NULL)
      git("restore", "--staged", "--", *paths)
    else
      git("rm", "--cached", "--quiet", "--", *paths)
    end
    puts "Unstaged #{paths.size} flagged file(s). Local contents preserved. Remove credentials before staging again."
    report(staged_findings, "staged")
  end
end
