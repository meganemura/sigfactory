# frozen_string_literal: true

# Follow the first recorded untyped value per parameter. A dependency
# describes a refusal, never a prediction that changing it will add a type.
# bundle exec ruby verification/metrics/argument_origins.rb APP calls.json
require_relative "parameter_callers"

class ArgumentOrigins
  BlockOrigin = Data.define(:receiver, :site, :expression)
  REASON = /\Athe value passed at ((?:app|lib)\/.+\.rb):(\d+) is untyped,/

  def self.measure(app, document)
    read = ->(name) { JSON.parse(File.read(File.join(app, ".sigfactory", "#{name}.json"))) }
    texts = ParameterCallers::Texts.new(app)
    new(read.call("facts"), document, texts).report(read.call("results").fetch("parameters"))
  end

  def initialize(facts, document, texts)
    @texts = texts
    @files = document.fetch("files").group_by { _1.fetch("path") }
    @shapes = Hash.new { |hash, key| hash[key] = [] }
    facts.fetch("namespaces").each do |namespace|
      owner = "::" + namespace.fetch("name").delete_prefix("::")
      namespace.fetch("defined_methods").each do |method|
        next if method["singleton"]

        @shapes[[owner, method.fetch("name")]] << method.fetch("parameters")
      end
    end
  end

  def report(rows)
    grouped = rows.group_by { _1.values_at("owner", "method", "parameter") }
    edges = {}
    grouped.each do |key, decisions|
      next unless decisions.any? { REASON.match?(_1["reason"]) }

      edges[key] = decisions.one? ? origin(key, REASON.match(decisions.first["reason"])) : :ambiguous
    end
    direct = edges.values.map { _1.is_a?(Array) ? :parameter : category(_1) }
    ends = edges.keys.map { terminal(_1, edges, grouped) }
    blocks = ends.grep(BlockOrigin)
    receivers = blocks.map(&:receiver).tally
    # Keep paths and positions inside the calculation. The output contains
    # neither application identifiers nor argument expressions.
    sources = blocks.select { _1.receiver == :untyped }.group_by(&:expression).transform_values do |group|
      sites = group.map(&:site).tally
      { slots: group.size, sites: sites.size, largest: sites.values.max }
    end
    { decisions: rows.size, traced_slots: edges.size, direct: direct.tally,
      terminal: ends.map { category(_1) }.tally, block_receivers: receivers,
      untyped_sources: sources }
  end

  private

  def category(value) = value.is_a?(BlockOrigin) ? :block : value

  # The call yielding a value is distinct from the call receiving it.
  # A typed receiver alone supplies no guarantee about the yielded input.
  def block_origin(calls, range, path, source, node)
    matches = calls.select { UntypedRoots.range(_1) == range }
    site = [path, range]
    return BlockOrigin.new(:unresolved, site, nil) unless matches.one?

    call = matches.first
    receiver = call["receiver_type"]
    if receiver == "untyped"
      yielding = source.ancestors(node).grep(Prism::BlockNode).map { source.parents[_1.object_id] }
      target = yielding.find { _1.is_a?(Prism::CallNode) && UntypedRoots.send_range(_1) == range }
      return BlockOrigin.new(:untyped, site, expression(source, target&.receiver))
    end
    resolved = !receiver.to_s.empty? && call["kind"] == "typed" && !call["method_decls"].to_a.empty?
    BlockOrigin.new(resolved ? :resolved_call : :unresolved, site, nil)
  end

  def expression(source, node)
    while node.is_a?(Prism::ParenthesesNode)
      statements = node.body
      return :other unless statements.is_a?(Prism::StatementsNode) && statements.body.one?

      node = statements.body.first
    end
    case node
    when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode
      kind, = UntypedRoots.local_origin(source, node)
      { call: :assigned_call, parameter: :parameter, block: :outer_block }.fetch(kind, :local)
    when Prism::ConstantReadNode, Prism::ConstantPathNode then :constant
    when Prism::CallNode then node.name == :+ ? :addition : :call
    else :other
    end
  end

  def terminal(key, edges, grouped)
    seen = Set.new
    while key.is_a?(Array)
      return :cycle unless seen.add?(key)
      return grouped.key?(key) ? :other_decision : :outside_inventory unless edges.key?(key)

      key = edges.fetch(key)
    end
    key
  end

  def origin(key, reason)
    owner, method, name = key
    path, line = reason.captures
    files = @files[path]
    return :unmatched if path.split("/").include?("..") || !files&.one?

    shapes = @shapes[[owner, method]]
    return :unmatched unless shapes.one?

    candidates = files.first["calls"].to_a.select do |call|
      call.dig("start", "line") == line.to_i && call["method_decls"].to_a.include?("#{owner}##{method}")
    end
    return :ambiguous if candidates.size > 1
    return :unmatched unless candidates.one?

    call = candidates.first
    return :unmatched unless call["method_decls"].one? && call["kind"] == "typed"

    indexed = call.fetch("arguments", []).each_with_index.map { |arg, i| arg.merge("index" => i) }
    values = ParameterCallers.fill(shapes.first, call.merge("arguments" => indexed))[name]
    return :unmatched unless values.one? && values.first.last&.fetch("type", nil) == "untyped"

    source = @texts.source(path)
    node = ParameterCallers.argument_node(source, call, values.first.last)
    return :unmatched unless node
    return :other_value unless node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::ItLocalVariableReadNode)

    kind, detail = UntypedRoots.local_origin(source, node)
    return block_origin(files.first["calls"], detail, path, source, node) if kind == :block
    return :other_value unless kind == :parameter

    scope = source.ancestors(node)
    return :unmatched if scope.any? { _1.is_a?(Prism::SingletonClassNode) }
    return :unmatched if scope.find { _1.is_a?(Prism::DefNode) }&.receiver

    ["::" + UntypedRoots.owner(source, node).delete_prefix("::"), detail, UntypedRoots.local_name(node).to_s]
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: argument_origins.rb APP calls.json" unless ARGV.size == 2
  puts JSON.pretty_generate(ArgumentOrigins.measure(ARGV.first, JSON.parse(File.read(ARGV.last))))
end
