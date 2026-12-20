class Cleanup
  Duplicate = Data.define(:kind, :name, :locations, :changes) do
    # Only send identifiers and locations to the reviewer. The runner owns the edits.
    def to_h
      { kind: kind, name: name, locations: locations }
    end
  end
  Definition = Data.define(:path, :source, :node, :modifier, :single, :owner) do
    def location
      "#{path}:#{node.location.start_line}"
    end
  end

  def duplicates(coverage, ranges)
    definitions = ranges.flat_map do |path, spans|
      next [] unless coverage.key?(path) && clean?(path)
      source = File.read(path)
      next [] unless Cleanup.eligible?(path, source)
      data = coverage.fetch(path)
      raise "#{path} changed during analysis" unless data.fetch("source") == source.lines(chomp: true)
      private_definitions(path, source, data.fetch("lines"), spans)
    end

    # Prefer reusing a local method. Never propose overlapping edits to a file.
    groups = definitions.group_by { |d| [ d.path, d.node.slice.delete_prefix("def #{d.node.name}") ] }
    plans = groups.values.filter_map { |group| local_aliases(group) if group.size > 1 }
    siblings = definitions.select(&:single).group_by { |d| [ File.dirname(d.path), d.node.slice ] }
    siblings.each_value do |group|
      next if group.size < 2
      plan = extract_module(group)
      plans << plan if plan
    end
    used = []
    plans.select do |plan|
      next false if used.intersect?(plan.changes.keys)
      used.concat(plan.changes.keys)
    end
  end

  private

  def private_definitions(path, source, hits, spans)
    return [] if source.match?(/\b(?:super|yield|__method__|__callee__|__FILE__|__dir__|caller|alias_method|prepend|include|extend)\b/)
    tree = Prism.parse(source)
    return [] unless tree.success? && tree.value.statements.body.one?
    owner = tree.value.statements.body.first
    return [] unless owner.is_a?(Prism::ClassNode) && !owner.superclass && owner.body.is_a?(Prism::StatementsNode)
    statements = owner.body.body
    index = statements.index { |node| node.is_a?(Prism::CallNode) && node.slice == "private" }
    return [] unless index && statements.all? { |node| node == statements[index] || node.is_a?(Prism::DefNode) }
    return [] unless statements.grep(Prism::DefNode).map(&:name).uniq.size == statements.size - 1

    lines = source.lines
    modifier = statements[index].location.start_line
    return [] unless lines[modifier - 1].strip == "private"
    methods = statements.drop(index + 1)
    methods.filter_map do |node|
      first = node.location.start_line
      last = node.location.end_line
      next unless spans.any? { |span| span.cover?(first) || span.cover?(first + 1) }
      next unless last - first >= 4 && !node.receiver && node.name.match?(/\A[a-z][a-z0-9_]*\z/)
      next if node.name.start_with?("initialize", "before_", "after_", "around_")
      next unless lines[(first - 1)...last].join.strip == node.slice && node.slice.start_with?("def #{node.name}")
      next if node.slice.match?(/[@$#]|\b[A-Z]\w*|<<|\b(?:transaction|lock|authorize|authenticate)\b/)
      counts = hits[first...last].compact
      next if counts.empty? || !counts.all?(&:positive?)
      next if lines[first - 2].strip.start_with?("#")
      Definition.new(path, source, node, modifier, methods.one?, owner.constant_path.slice)
    end
  end

  def local_aliases(group)
    canonical, *copies = group.sort_by { |d| d.node.location.start_line }
    lines = canonical.source.lines
    copies.reverse_each do |copy|
      first = copy.node.location.start_line - 1
      indent = lines[first][/\A\s*/]
      lines[first...copy.node.location.end_line] = [ "#{indent}alias #{copy.node.name} #{canonical.node.name}\n" ]
    end
    Duplicate.new(:alias, canonical.node.name, group.map(&:location), { canonical.path => [ canonical.source, lines.join ] })
  end

  def extract_module(group)
    first = group.first
    path = first.path
    return unless path.match?(%r{\Aapp/(?:services|operations)/[a-z][a-z0-9_]*/[a-z0-9_]+\.rb\z})
    namespace = camelize(File.basename(File.dirname(path)))
    return unless group.all? do |item|
      item.owner == "#{namespace}::#{camelize(File.basename(item.path, '.rb'))}" &&
        item.source.lines[item.modifier...(item.node.location.start_line - 1)].all? { |line| line.strip.empty? }
    end
    name = first.node.name.to_s
    target = File.join(File.dirname(path), "#{name}.rb")
    constant = "#{namespace}::#{camelize(name)}"
    return unless available?(target)
    return if group.any? { |item| item.source.include?(camelize(name)) || item.source.match?(/^\s*#.*(?:coding|encoding|frozen_string_literal)/) }

    changes = group.to_h do |item|
      lines = item.source.lines
      lines.slice!((item.modifier - 1)...item.node.location.end_line)
      lines.delete_at(item.modifier - 2) if lines[item.modifier - 2].strip.empty?
      start = lines.index { |line| line.strip == "class #{item.owner}" }
      return unless start
      lines.insert(start + 1, "  include ::#{constant}\n\n")
      [ item.path, [ item.source, lines.join ] ]
    end
    changes[target] = [ nil, "module #{constant}\n  private\n\n  #{first.node.slice}\nend\n" ]
    Duplicate.new(:extract_module, constant, group.map(&:location), changes)
  end

  def camelize(name)
    name.split("_").map(&:capitalize).join
  end
end
