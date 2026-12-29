# frozen_string_literal: true

require_relative "arguments"
require_relative "../table_closure/chain/requirements"

class Guards
  Branch = Data.define(:key, :yes, :no)
  OPAQUE = [nil].freeze

  def initialize(body)
    nodes = ResponseRoute.nodes(body)
    @unsafe = nodes.any? do |n|
      (n != body && Chain::Requirements::SCOPES.any? { n.is_a?(_1) }) ||
        (n.is_a?(Prism::CallNode) && Chain::Requirements::REFLECTION.include?(n.name))
    end
    @writes = nodes.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
    @visited = Set.new
    @tree = compile(body.body)
    @supported = @visited == nodes.grep(Prism::ReturnNode).to_set
  end

  def guard(node)
    if !@unsafe && node.is_a?(Prism::LocalVariableReadNode) && node.depth.zero? && !@writes.include?(node.name)
      node.name
    else
      node.location.start_offset
    end
  end

  # A discarded expression can affect a result here only via return.
  def compile(node, continuation = nil)
    case node
    when Prism::StatementsNode
      node.body.reverse_each.reduce(continuation) { |rest, child| compile(child, rest) }
    when Prism::IfNode, Prism::UnlessNode
      return continuation if continuation && ResponseRoute.nodes(node).none? { _1.is_a?(Prism::ReturnNode) }
      yes = compile(node.statements, continuation)
      other = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
      no = compile(other, continuation)
      yes, no = no, yes if node.is_a?(Prism::UnlessNode)
      Branch.new(guard(node.predicate), yes, no)
    when Prism::ElseNode then compile(node.statements, continuation)
    when Prism::ReturnNode
      @visited << node
      args = node.arguments&.arguments || []
      args.size > 1 ? OPAQUE : compile(args.first)
    when nil then continuation || ["nil"]
    else
      return continuation if continuation
      label = Arguments::LITERALS[node.type]
      [%w[true false].include?(label) ? "bool" : label]
    end
  end

  def outputs(tree = @tree, bindings = {}, share: true)
    return OPAQUE unless @supported
    return tree unless tree.is_a?(Branch)
    if share && bindings.key?(tree.key)
      return outputs(bindings[tree.key] ? tree.yes : tree.no, bindings)
    end
    outputs(tree.yes, bindings.merge(tree.key => true), share: share) |
      outputs(tree.no, bindings.merge(tree.key => false), share: share)
  end

  def repeats?(tree = @tree, seen = Set.new)
    return false unless @supported && tree.is_a?(Branch)
    return true if seen.include?(tree.key)
    path = seen | [tree.key]
    repeats?(tree.yes, path) || repeats?(tree.no, path)
  end

  def classify
    local = outputs(share: false)
    exact = outputs
    raise unless (exact - local).empty?
    Dispatch.classify(exact, known_receiver: local.size == 1 && !local.first.nil?)
  end

  def self.measure(source, counts)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      nodes = ResponseRoute.nodes(body)
      tests = nodes.select { |n| n.is_a?(Prism::IfNode) || n.is_a?(Prism::UnlessNode) }
      next if tests.size < 2
      model = new(body)
      keys = tests.map { model.guard(_1.predicate) }
      repeated = keys.grep(Symbol).tally.values.any? { _1 > 1 }
      result = model.classify
      counts[[:all, result.first]] += 1
      counts[[:repeated, result.first]] += 1 if repeated
      counts[:narrowed] += 1 unless (model.outputs(share: false) - model.outputs).empty?
      if repeated
        counts[:opaque] += 1 if model.outputs.include?(nil)
        counts[:repeated_in_result] += 1 if model.repeats?
      end
      if result.first == :extra
        raise unless Dispatch.classify(model.outputs(share: false)) == [:alternative]
        counts[:lost_on_split] += 1
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| Guards.measure(Input.read(root), counts) }
  p counts
end
