# frozen_string_literal: true

require_relative "producers"
require_relative "../table_closure/chain/locals"

class LocalPaths < Producers
  class Bindings < Chain::Locals
    attr_reader :values
  end

  def input_kind(read, body, target)
    parents = {}
    ResponseRoute.nodes(body).each { |n| n.compact_child_nodes.each { parents[_1] = n } }
    scope = read
    scope = parents.fetch(scope) until [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode].any? { scope.is_a?(_1) }
    args = scope.parameters
    args = args.parameters if args.is_a?(Prism::BlockParametersNode)
    return :implicit_input unless args.is_a?(Prism::ParametersNode)
    parameter = args.compact_child_nodes.find { |n| n.respond_to?(:name) && n.name == read.name }
    return :no_write unless parameter
    return parameter.type if scope == body
    call = parents[scope]
    return :lambda_input unless call.is_a?(Prism::CallNode)
    (@block_calls ||= {}.compare_by_identity)[graph.rows.fetch(target).last] = [call, read.name]
    return :array_input if call.receiver.is_a?(Prism::ArrayNode)
    return :implicit_send_input unless call.receiver
    case call.receiver
    when Prism::CallNode then :send_block_input
    when Prism::LocalVariableReadNode then :local_block_input
    when Prism::InstanceVariableReadNode then :field_block_input
    else :other_block_input
    end
  end

  def edge(target, kind, key, expr, requires = [])
    if @values&.key?(expr) && @selected.include?(target)
      @changes << target
      return edge(target, kind, key, @values.fetch(expr), requires + %i[binding_identity no_hidden_write])
    end
    result = super
    if @selected.include?(target) && expr.is_a?(Prism::LocalVariableReadNode) && graph.rows[target].last.stop == :local_binding
      body = defs.fetch(key).first
      nodes = ResponseRoute.nodes(body)
      writes = nodes.select { |n| n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && n.name == expr.name }
      reason = if expr.depth.positive?
                 :capture
               elsif writes.empty?
                 input_kind(expr, body, target)
               elsif writes.size > 1
                 :multiple_writes
               elsif !writes.first.is_a?(Prism::LocalVariableWriteNode)
                 :other_write
               elsif nodes.grep(Prism::CallNode).any? { Chain::Requirements::REFLECTION.include?(_1.name) }
                 :reflection
               else
                 :scope_or_order
               end
      @reasons[target] << reason
    end
    result
  end

  def compare(source, counts)
    tree = Prism.parse(source).value
    baseline = Arguments.new
    baseline.scan(tree)
    old = baseline.build
    bindings = Bindings.new
    bindings.scan(tree)
    bindings.build
    @values = bindings.values
    @changes = Set.new
    @reasons = Hash.new { |h, k| h[k] = Set.new }
    uses = old.rows.values.flatten.select do |edge|
      edge.message && old.rows.fetch(edge.source).filter_map(&:stop).uniq == [:local_binding]
    end
    @selected = uses.map(&:source).to_set
    scan(tree)
    build
    @closed = graph.close
    counts[:uses] += uses.size
    counts[:sources] += @selected.size
    counts[:changed_sources] += @changes.size
    uses.each do |edge|
      id = edge.source
      counts[[:unchanged, @reasons[id].to_a.sort]] += 1 unless @changes.include?(id)
      next unless @changes.include?(id)
      counts[:changed_uses] += 1
      tags = origins(id)
      counts[[:changed_tags, tags.include?(nil), tags.compact.size]] += 1
      stops = graph.rows.fetch(id).filter_map(&:stop).uniq
      counts[[:after, stops.empty? ? :transfer : stops.one? ? stops.first : :multiple]] += 1
    end
    # Keep the original result cohort even when a substituted RHS adds a send.
    cohort = old.rows.select { |_, edges| edges.any?(&:message) }.keys
    measure_graph(counts, cohort)
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| LocalPaths.new.compare(Input.read(root), counts) }
  p counts
end
