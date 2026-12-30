# frozen_string_literal: true

# Counts, for the app in the current folder, every place of its own Ruby code
# that gives a value and how many have a type, and where the untyped ones
# start. Run it in the app's bundle after `sigfactory rbs`, with a scarp that
# knows --values. It prints counts alone: no name, path or line of the app.
require "json"
require "set"
require "prism"
require "sigfactory"
require "sigfactory/cli"

# Follows an untyped value back to the declaration it starts at: a parameter,
# an instance variable, a constant, or the result of a method. It stays inside
# one def, so what it counts for a declaration is what hangs on it there.
class Origins
  UNSURE = %w[untyped partial].freeze

  def setup(text, values, calls)
    @states = {}
    values.each { |v| @states[[v["kind"], *v["start"].values, *v["end"].values]] = v["state"] }
    @decls = calls.to_h { |c| [[c["method_name"], *c["start"].values, *c["end"].values], c["method_decls"]] }
    @parents = {}.compare_by_identity
    @seen = Set.new.compare_by_identity
    root = Prism.parse(text).value
    link(root)
    @nodes = [root, *@parents.keys]
  end

  # [kind of declaration, its name] for each untyped place, or nil where the
  # text does not say.
  def each
    @nodes.each do |node|
      kind = kind(node) or next
      next unless state(node) == "untyped"

      @seen.clear
      yield kind, start(node)
    end
  end

  # Whether nothing reads the value of a call, as `has_many :orders` in a class
  # body or a statement with another behind it. The last statement of any other
  # body counts as read.
  def dropped?(node)
    list = @parents[node]
    return false unless list.is_a?(Prism::StatementsNode)

    node != list.body.last || [Prism::ClassNode, Prism::ModuleNode, Prism::ProgramNode].any? { _1 === @parents[list] }
  end

  # The calls whose value nothing reads, by state.
  def dropped = @nodes.select { _1.is_a?(Prism::CallNode) && dropped?(_1) }.filter_map { state(_1) }

  def link(node)
    node.compact_child_nodes.each { |child| @parents[child] = node; link(child) }
  end

  def kind(node)
    case node
    when Prism::CallNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode then "call"
    when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode then "local_read"
    when Prism::InstanceVariableReadNode then "instance_variable_read"
    when Prism::ConstantReadNode, Prism::ConstantPathNode then "constant"
    when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
         Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
      holder(node).is_a?(Prism::DefNode) ? "parameter" : "block_parameter"
    when Prism::LocalVariableOrWriteNode, Prism::InstanceVariableOrWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode then "operator_write"
    when Prism::LocalVariableTargetNode then "binding"
    end
  end

  def place(node)
    at = node.location
    last = at
    if node.is_a?(Prism::CallNode)
      last = node.closing_loc || node.arguments&.location || node.message_loc || at
      last = node.block.location if node.closing_loc.nil? && node.block.is_a?(Prism::BlockArgumentNode)
    end
    [at.start_line, at.start_character_column, last.end_line, last.end_character_column]
  end

  def state(node) = (kind = kind(node)) && @states[[kind, *place(node)]]
  def unsure?(node) = UNSURE.include?(state(node)) || (kind(node).nil? && !start(node).nil?)

  def holder(node)
    node = @parents[node]
    node = @parents[node] while node && !node.is_a?(Prism::DefNode) && !node.is_a?(Prism::BlockNode) && !node.is_a?(Prism::LambdaNode) && !node.is_a?(Prism::ClassNode) && !node.is_a?(Prism::ModuleNode)
    node
  end

  def owner(node)
    names = []
    while (node = @parents[node])
      names.unshift(node.constant_path.slice) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
    end
    names.join("::")
  end

  def start(node)
    return if node.nil? || @seen.include?(node)

    # A node stays seen for the whole search of one place: a node that gave no
    # origin once gives none again, and following each way to it anew takes
    # time that grows with every write of a local.
    @seen << node
    found(node)
  end

  def found(node)
    case node
    when Prism::ParenthesesNode then start(node.body)
    when Prism::StatementsNode then start(node.body.last)
    when Prism::BeginNode then start(node.statements)
    when Prism::ElseNode then start(node.statements)
    when Prism::IfNode, Prism::UnlessNode then start(node.statements) || start(node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause)
    when Prism::OrNode, Prism::AndNode then start(node.left) || start(node.right)
    when Prism::CaseNode then node.conditions.filter_map { start(_1.statements) }.first || start(node.else_clause)
    when Prism::ArrayNode then node.elements.filter_map { start(_1) if unsure?(_1) }.first
    when Prism::AssocNode, Prism::AssocSplatNode then start(node.value)
    when Prism::HashNode, Prism::KeywordHashNode then node.elements.filter_map { start(_1) }.first
    when Prism::LocalVariableWriteNode then start(node.value)
    when Prism::LocalVariableOrWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableOperatorWriteNode
      node.name.start_with?("@") ? ["instance variable", "#{owner(node)} #{node.name}"] : start(node.value)
    when Prism::CallNode
      return unless UNSURE.include?(state(node))
      return start(node.receiver) if node.receiver && unsure?(node.receiver)

      ["method", @decls[[node.name.to_s, *place(node)]]&.first || "#{node.receiver ? "?" : owner(node)}##{node.name}"]
    when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode then UNSURE.include?(state(node)) ? ["method", "#{owner(node)} #{node.class}"] : nil
    when Prism::InstanceVariableReadNode then UNSURE.include?(state(node)) ? ["instance variable", "#{owner(node)} #{node.name}"] : nil
    when Prism::ConstantReadNode, Prism::ConstantPathNode then UNSURE.include?(state(node)) ? ["constant", node.slice] : nil
    when Prism::LocalVariableReadNode then UNSURE.include?(state(node)) ? local(node, node.name, node.depth) : nil
    when Prism::ItLocalVariableReadNode then block_value(holder(node))
    when Prism::LocalVariableTargetNode then target(node)
    when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
         Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
      parameter(node)
    end
  end

  def parameter(node)
    around = holder(node)
    around.is_a?(Prism::DefNode) ? ["parameter", "#{owner(node)}##{around.name}(#{node.name}) #{around.location.start_line}"] : block_value(around)
  end

  # What a block is handed comes from the receiver of its call, or from the
  # method, whose signature says nothing of it.
  def block_value(block)
    call = @parents[block]
    return unless call.is_a?(Prism::CallNode)
    return start(call.receiver) if call.receiver && unsure?(call.receiver) && start(call.receiver)

    ["block of a method", @decls[[call.name.to_s, *place(call)]]&.first || "##{call.name}"]
  end

  def target(node)
    write = @parents[node]
    write = @parents[write] while write && !write.is_a?(Prism::MultiWriteNode) && !write.is_a?(Prism::RescueNode) && !write.is_a?(Prism::StatementsNode)
    start(write.value) if write.is_a?(Prism::MultiWriteNode)
  end

  def local(node, name, depth)
    scope = node
    loop do
      scope = @parents[scope] or return
      next unless scope.respond_to?(:locals)
      break if depth.zero?

      depth -= 1
    end
    writes = []
    inside(scope, 0) do |one, deep|
      case one
      when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
           Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
        writes << one if one.name == name && deep.zero?
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        writes << one if one.name == name && one.depth == deep
      end
    end
    # The nearest write in front of the read, then any.
    near, far = writes.partition { _1.location.start_offset < node.location.start_offset }
    [*near.reverse, *far].each { |one| (origin = start(one)) && (return origin) }
    nil
  end

  # With a list in place of a call for each level, since a search is deep
  # already where it comes here.
  def inside(node, deep)
    rest = node.compact_child_nodes.map { [_1, deep] }.reverse
    while (child, deep = rest.pop)
      yield child, deep
      next if child.is_a?(Prism::DefNode) || child.is_a?(Prism::ClassNode) || child.is_a?(Prism::ModuleNode)

      deep += 1 if child.is_a?(Prism::BlockNode) || child.is_a?(Prism::LambdaNode)
      rest.concat(child.compact_child_nodes.map { [_1, deep] }.reverse)
    end
  end
end

module ValueCoverage
  LITERALS = %w[literal collection_literal lambda_literal].freeze
  SETS = { "exact" => %w[--exact-joins], "all" => %w[--exact-joins --every-overload --split-arguments --narrow-values] }.freeze

  def stats(_paths, json:, frozen:, evidence:)
    prepared = prepare(frozen: true) or return 2
    project, facts, = prepared
    changed, = project.send(:checked_inputs)
    folders = Sigfactory::TypeBreakdown.folders(facts.inputs.patterns).map { "#{_1}/" }
    own = facts.namespaces.map { _1.name.delete_prefix("::") }.to_set
    out = { "templates_not_counted" => facts.templates.size, "sets" => {} }
    SETS.each do |name, flags|
      args = ["check", "--format=json", "--values", "--calls", "--validate=skip", "--severity-level=hint", "--with-fixes", *flags]
      files = JSON.parse(project.send(:check_text, changed, args)).fetch("files").select { _1["kind"] == "ruby" && _1["path"].end_with?(".rb") && _1["path"].start_with?(*folders) }
      # The checker reads a template as the Ruby its handler compiled it to, under
      # a path of its own. That text holds the handler's code (`@output_buffer`),
      # so its counts stay apart.
      files, templates = files.partition { File.file?(_1["path"]) }
      out["sets"][name] = { "files" => files.size, "files_not_checked" => files.count { !_1["values"] }, "kinds" => kinds(files), "templates" => templates.size, "template_kinds" => kinds(templates) }
      out["origins"] = followed(files, own, project) if name == "exact"
    end
    @out.puts JSON.pretty_generate(out)
    0
  end

  # The counts above do not hang on this, so an error here loses none of them.
  def followed(files, own, project)
    origins(files, own, project)
  rescue SystemStackError => e
    { "error" => e.class.name }
  end

  def kinds(files)
    rows = Hash.new { |h, k| h[k] = Hash.new(0) }
    files.each do |file|
      (file["values"] || []).each do |v|
        state = v["state"] == "typed" && Sigfactory::InterfaceOnly.in?(v["type"]) ? "interface" : v["state"]
        kind = v["kind"] == "constant" && v["type"].to_s.start_with?("singleton(") ? "constant (class name)" : v["kind"]
        rows[kind][state] += 1
      end
    end
    rows
  end

  def origins(files, own, project)
    kinds = Hash.new(0)
    held = Hash.new { |h, k| h[k] = [0, Set.new] }
    dropped = Hash.new(0)
    all = files.sum { |f| (f["values"] || []).count { |v| v["state"] == "untyped" && !LITERALS.include?(v["kind"]) } }
    files.each do |file|
      next unless file["values"]

      found = Origins.new(project.send(:source, file["path"]), file["values"], file["calls"] || [])
      found.dropped.each { dropped[_1] += 1 }
      found.each do |kind, origin|
        next unless origin

        what, name = origin
        if what == "method"
          names = own.include?(name.delete_prefix("::").split(/[#.]/).first)
          what = names ? "method of the app" : "method of a library"
        end
        kinds[what] += 1
        held[[what, what == "parameter" ? "#{file["path"]} #{name}" : name]][0] += 1
        held[[what, what == "parameter" ? "#{file["path"]} #{name}" : name]][1] << kind
      end
    end
    # A parameter counts itself, and hangs nothing where it stands alone.
    by = held.group_by { |(what, _), _| what }.transform_values { |rows| spread(rows.map { _1.last.first }) }
    { "untyped" => all, "unknown" => all - kinds.values.sum, "calls_nothing_reads" => dropped, "places" => kinds, "declarations" => by, "every" => spread(held.values.map(&:first)) }
  end

  # How many declarations, how many places hang on one, and how few of them
  # hold a half and four fifths of the places.
  def spread(counts)
    counts = counts.sort.reverse
    total = counts.sum
    reach = ->(share) { sum = 0; counts.index { (sum += _1) >= total * share }.to_i + 1 }
    { "declarations" => counts.size, "places" => total, "mean" => (total.to_f / counts.size).round(2), "median" => counts[counts.size / 2], "top" => counts.first(10), "for_half" => reach[0.5], "for_80" => reach[0.8] }
  end
end

