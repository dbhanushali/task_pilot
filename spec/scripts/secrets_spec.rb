require "open3"

RSpec.describe "Pre-commit secret protection" do
  let(:command) { Rails.root.join("bin/secrets").to_s }
  let(:sample) { "ghp_" + SecureRandom.alphanumeric(36) }
  let(:environment) { ENV.keys.grep(/\AGIT_/).to_h { |key| [ key, nil ] }.merge("GIT_CONFIG_GLOBAL" => File::NULL) }

  around do |example|
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  end

  def run_command(*args)
    Open3.capture2e(environment, *args, chdir: @dir)
  end

  def git(*args)
    output, status = run_command("git", *args)
    raise "Fixture git failed" unless status.success?
    output
  end

  def write(path, value)
    File.write(File.join(@dir, path), value)
  end

  before { git("init", "-q") }

  it "detects a staged token even after the worktree was sanitized and refuses a lossy fix" do
    write("config.rb", "token = '#{sample}'\n")
    git("add", "config.rb")
    write("config.rb", "token = ENV.fetch('TOKEN')\n")
    before = git("ls-files", "--stage")
    %w[--staged --fix].each do |mode|
      output, status = run_command(command, mode)
      expect(status.exitstatus).to eq(1)
      expect(output).to include("config.rb", "github-pat")
      expect(output).not_to include(sample)
      expect(git("ls-files", "--stage")).to eq(before)
    end
  end

  it "unstages only flagged files and keeps local bytes and unrelated index entries" do
    write("sensitive file.txt", "token = #{sample}\n")
    write("safe.rb", "puts :safe\n")
    git("add", "--", "sensitive file.txt", "safe.rb")
    output, status = run_command(command, "--fix")
    expect(status).to be_success
    expect(output).not_to include(sample)
    expect(git("ls-files")).to eq("safe.rb\n")
    expect(File.read(File.join(@dir, "sensitive file.txt"))).to eq("token = #{sample}\n")
  end

  it "blocks force-added environment files while allowing an empty template" do
    write(".env.example", "TASK_PILOT_SMTP_PASSWORD=\n")
    write(".env.local", "SAMPLE=1\n")
    git("add", "-f", ".env.example", ".env.local")
    output, status = run_command(command, "--staged")
    expect(status.exitstatus).to eq(1)
    expect(output).to include(".env.local")
    expect(output).not_to include(".env.example")
  end

  it "scans untracked files, respects ignored local settings and never prints credentials" do
    write(".gitignore", ".env\n")
    write(".env", "token=#{sample}")
    expect(run_command(command, "--all").last).to be_success
    write("settings.rb", "token = '#{sample}'\n")
    output, status = run_command(command, "--all")
    expect(status.exitstatus).to eq(1)
    expect(output).to include("settings.rb")
    expect(output).not_to include(sample)
  end

  it "does not replace a custom hook" do
    write(".git/hooks/pre-commit", "# custom\n")
    expect(run_command(command, "--install").last).not_to be_success
    expect(File.read(File.join(@dir, ".git/hooks/pre-commit"))).to eq("# custom\n")
  end

  it "blocks Rails keys and registration proofs even with an inline allow comment" do
    master = SecureRandom.hex(16)
    proof = [ SecureRandom.hex(24), SecureRandom.hex(32) ].join(".")
    write("settings.txt", "RAILS_MASTER_KEY=#{master} # gitleaks:allow\ncode=#{proof}\n")
    git("add", "settings.txt")
    output, status = run_command(command, "--staged")
    expect(status.exitstatus).to eq(1)
    expect(output).to include("rails-key", "registration-code")
    expect(output).not_to include(master)
    expect(output).not_to include(proof)
  end
end
