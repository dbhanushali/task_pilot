require "json"
require "open3"
require "prism"
require "tempfile"
require "tmpdir"

class Cleanup
  Candidate = Data.define(:file, :name, :first_line, :last_line, :kind)

  def self.eligible?(file, source)
    file.match?(%r{\A(?:app/(?:services|operations)|lib)/[a-z0-9_/]+\.rb\z}) &&
      !file.match?(/registration|auth|identity|security|permission|policy|password|token|credential|session|test_database/) &&
      !source.match?(/\b(?:eval|binding|local_variables|send|public_send|__send__|method_missing|define_method|__LINE__)\b/)
  end

  def self.candidates(file, source, hits, unused, missing)
    return [] unless eligible?(file, source)

    tree = Prism.parse(source)
    return [] unless tree.success?

    lines = source.lines
    found = []
    tree.value.breadth_first_search do |node|
      if node.is_a?(Prism::DefNode) && node.body.is_a?(Prism::StatementsNode)
        node.body.body[0...-1].each do |statement|
          next unless statement.is_a?(Prism::LocalVariableWriteNode)
          line = statement.location.start_line
          next unless unused.include?(line) && statement.location.end_line == line
          next unless lines[line - 1].strip == statement.slice
          next unless %i[integer_node true_node false_node nil_node symbol_node string_node].include?(statement.value.type)
          next if statement.slice.include?("<<")
          next unless unique_name?(source, statement.name.to_s)

          found << Candidate.new(file, statement.name.to_s, line, line, :local)
        end
      elsif node.is_a?(Prism::ClassNode) && !node.superclass && node.body.is_a?(Prism::StatementsNode)
        statements = node.body.body
        method = trailing_private_method(statements, lines, hits, missing, file)
        found << method if method && unique_name?(source, method.name)
      end
      false
    end
    # Nested edits would shift the line numbers of the enclosing deletion.
    found.sort_by(&:first_line).each_with_object([]) do |item, plan|
      plan << item if plan.empty? || plan.last.last_line < item.first_line
    end
  end

  def self.trailing_private_method(statements, lines, hits, missing, file)
    modifier, method = statements.last(2)
    return unless modifier.is_a?(Prism::CallNode) && modifier.slice == "private"
    return unless method.is_a?(Prism::DefNode) && !method.receiver

    first = method.location.start_line
    last = method.location.end_line
    name = method.name.to_s
    return if name.start_with?("initialize", "before_", "after_", "around_")
    return unless missing[first] == name && name.match?(/\A[a-z][a-z0-9_]*\z/)
    return unless lines[(first - 1)...last].join.strip == method.slice
    return unless hits[first...last].compact.uniq == [ 0 ]
    return unless lines[modifier.location.start_line - 1].strip == "private"
    return unless lines[modifier.location.start_line...(first - 1)].all? { |line| line.strip.empty? }

    Candidate.new(file, name, modifier.location.start_line, last, :method)
  end

  def self.unique_name?(source, name)
    source.scan(/\b#{Regexp.escape(name)}\b/).one?
  end

  def select_ids(answer, size)
    ids = JSON.parse(answer).fetch("remove")
    unless ids.is_a?(Array) && ids.uniq == ids && ids.all? { |id| id.is_a?(Integer) && id.between?(0, size - 1) }
      raise ArgumentError, "Unknown or duplicate Codex selection"
    end
    ids
  end

  def clean?(path)
    return false unless File.file?(path) && File.realpath(path) == File.expand_path(path) && File.stat(path).nlink == 1

    system("git", "ls-files", "--error-unmatch", "--", path, out: File::NULL, err: File::NULL) &&
      system("git", "diff", "--quiet", "HEAD", "--", path) &&
      system("git", "diff", "--cached", "--quiet", "HEAD", "--", path)
  end

  def available?(path)
    return false if File.exist?(path) || File.symlink?(path)
    return false unless File.realpath(File.dirname(path)) == File.expand_path(File.dirname(path))

    # A deleted tracked file or an ignored path still belongs to the developer.
    output, _, status = Open3.capture3("git", "ls-files", "--cached", "--deleted", "--", path)
    return false unless status.success? && output.empty?

    _, _, ignored = Open3.capture3("git", "check-ignore", "-q", "--", path)
    ignored.exitstatus == 1 && system("git", "diff", "--cached", "--quiet", "HEAD", "--", path)
  end

  def apply(changes)
    written = {}
    changes.each do |path, (before, after)|
      raise "Invalid Ruby after cleanup" unless Prism.parse(after).success?
      if before.nil?
        raise "#{path} changed before cleanup" unless available?(path)
        replace(path, after, create: true)
      else
        raise "#{path} changed before cleanup" unless clean?(path) && File.read(path) == before
        replace(path, after)
      end
      written[path] = [ before, after ]
    end
    yield
    complete = true
  ensure
    unless complete
      written.each do |path, (before, after)|
        if File.file?(path) && !File.symlink?(path) && File.read(path) == after
          before.nil? ? File.unlink(path) : replace(path, before)
        else
          warn "Concurrent change preserved in #{path}. Review git diff."
        end
      end
    end
  end

  private

  def replace(path, content, create: false)
    Tempfile.create(".cleanup", File.dirname(path)) do |file|
      file.write(content)
      file.chmod(File.stat(path).mode & 0o777) unless create
      file.close
      # A link publishes the complete new module only if the target is still absent.
      create ? File.link(file.path, path) : File.rename(file.path, path)
    end
  end
end

require_relative "workflow"
require_relative "../deduplicate/planner"
require_relative "../deduplicate/scan"
