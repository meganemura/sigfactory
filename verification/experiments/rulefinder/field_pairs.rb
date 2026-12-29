# frozen_string_literal: true

require_relative "parameter_pairs"

class FieldPairs < ParameterPairs
  def constructor_sources
    inputs = Hash.new { |h, id| h[id] = Set.new }
    constructors = defs[:initialize].group_by { |id, _| id[1] }
    calls.each do |call, _|
      next unless call.name == :new && (call.receiver.is_a?(Prism::ConstantReadNode) ||
        call.receiver.is_a?(Prism::ConstantPathNode))
      matches = constructors[call.receiver.slice.delete_prefix("::")]
      next unless matches&.one?
      id, params = matches.first
      next unless params && id[2] == "initialize"
      actual = args(call)
      next if actual.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      params.requireds.each_with_index do |par, i|
        next unless par.respond_to?(:name)
        value = resolve(actual[i])
        next unless value.is_a?(Prism::CallNode) && !value.attribute_write?
        inputs[[:p, id[1], id[2], par.name.to_s]] << [value.name, i]
        yield [:p, id[1], id[2], par.name.to_s], value if block_given?
      end
      kw = actual.last
      next unless kw.is_a?(Prism::KeywordHashNode)
      next unless kw.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
      names = kw.elements.map { _1.key.unescaped }
      next unless names.uniq == names
      kw.elements.each do |e|
        name = e.key.unescaped
        next unless params.keywords.any? { _1.name.to_s == name }
        value = resolve(e.value)
        next unless value.is_a?(Prism::CallNode) && !value.attribute_write?
        inputs[[:p, id[1], id[2], name]] << [value.name, name]
        yield [:p, id[1], id[2], name], value if block_given?
      end
    end
    inputs
  end

  def initialize
    super
    @links = {}
  end

  def visit(n, owner = nil, method = nil)
    if owner && n.is_a?(Prism::DefNode) && !n.receiver && n.body.is_a?(Prism::StatementsNode)
      params = n.parameters
      names = params ? (params.requireds + params.keywords).filter_map { |p| p.name if p.respond_to?(:name) } : []
      walk(n.body) do |node|
        names.delete(node.name) if node.type.to_s.match?(/\Alocal_variable_.*(write|target)_node\z/)
      end
      stmts = n.body.body
      stmts.each_with_index do |stmt, i|
        next unless stmt.is_a?(Prism::InstanceVariableWriteNode)
        read = stmt.value
        next unless read.is_a?(Prism::LocalVariableReadNode) && names.include?(read.name)
        ops = Set.new
        stmts.drop(i + 1).each { |later| field_reads(later, stmt.name, ops) }
        @links[read] = [[:p, owner, n.name.to_s, read.name.to_s], ops]
      end
    end
    super
  end

  def field_reads(n, field, ops)
    case n
    when Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode,
         Prism::ModuleNode, Prism::SingletonClassNode
      return
    when Prism::CallNode
      recv = n.receiver
      ops << n if recv.is_a?(Prism::InstanceVariableReadNode) && recv.name == field && !n.attribute_write?
    end
    n.compact_child_nodes.each { field_reads(_1, field, ops) }
  end

  def evidence(id, extra = {})
    param, ops = @links[single.fetch(id).first]
    return [:unlinked, []] unless param
    sources = @incoming[param] | extra.fetch(param, Set.new)
    keys = sources.to_a.product((ops & @live).to_a).map { |(src, pos), op| [src, op.name, pos] }.uniq
    [[param[2] == "initialize", sources.any?, ops.any?, (ops & @live).any?], keys]
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  ranks = Hash.new { |h, k| h[k] = [0, 0] }
  rank_slots(ARGV, graph_class: FieldPairs) do |graph, pool, unknown|
    rest = graph.partition(pool).fetch(:residual)
    extra = graph.constructor_sources
    pool.each do |id|
      next unless id.first == :f && graph.form(id) == :local_variable_read_node
      stage, keys = graph.evidence(id)
      updated, keys = graph.evidence(id, extra)
      totals[[!!unknown, :constructor_added]] += 1 if stage != updated
      totals[[!!unknown, rest.include?(id), stage]] += 1
      keys.each { |key| ranks[key][unknown ? 0 : 1] += 1 }
    end
  end
  p totals
  p [ranks.size, ranks.values.map(&:sum).max.to_i]
  p ranks.select { |_, counts| counts.sum >= 10 }
end
