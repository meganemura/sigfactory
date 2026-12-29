# frozen_string_literal: true

require_relative "site_ranking"

class TailTruth < SiteRanking
  def truth(node, key, table, rebound)
    case node
    when Prism::ParenthesesNode
      truth(node.body.body.last, key, table, rebound) if node.body.is_a?(Prism::StatementsNode)
    when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
      truth(node.value, key, table, rebound)
    when Prism::NilNode, Prism::FalseNode then false
    when Prism::TrueNode, Prism::IntegerNode, Prism::StringNode, Prism::SymbolNode,
         Prism::ArrayNode, Prism::HashNode then true
    when Prism::AndNode, Prism::OrNode
      values = [node.left, node.right].map { |n| truth(n, key, table, rebound) }
      decisive = node.is_a?(Prism::OrNode)
      return decisive if values.include?(decisive)
      !decisive unless values.include?(nil)
    else
      id = case node
           when Prism::InstanceVariableReadNode
             @scan.field(key, node.name) unless key[1]
           when Prism::LocalVariableReadNode
             @scan.parameter_id(key, node.name) if node.depth.zero? && !rebound.include?(node.name)
           when Prism::CallNode
             dest = @scan.origin(node, key)
             @scan.method_id(dest) if dest && !node.block && !node.safe_navigation? &&
                                       !node.attribute_write? && node.name != :new
           end
      labels = table.fetch(id, [])
      flags = labels.map { |x| !%w[nil false].include?(x) }.uniq
      flags.first if flags.size == 1
    end
  end

  def audit(c)
    f = models(:none, wide: true)
    full = @base | self.class.core.keys | %i[other1 other2]
    only = @ids.to_h { |id| [id, full] }
    both = f.dup
    @scan.defs.each do |key, bodies|
      next unless bodies.one? && bodies.first.body.is_a?(Prism::StatementsNode)
      tail = bodies.first.body.body.last
      next unless tail.is_a?(Prism::IfNode) || tail.is_a?(Prism::UnlessNode)
      id = @scan.method_id(key)
      edges = @rows.fetch(id)
      next unless edges.size >= 2
      next unless edges.any? { |e| edge_domain(e, f, :ordinary)&.one? }
      open = f[id].size > 1
      c[:eligible] += 1 if open
      if open
        pred = tail.predicate
        c[pred.type] += 1
        reads = ResponseRoute.nodes(pred).select { |n| n.is_a?(Prism::LocalVariableReadNode) || n.is_a?(Prism::InstanceVariableReadNode) }
        rest = ResponseRoute.nodes(tail) - ResponseRoute.nodes(pred)
        c[:reuse] += 1 if reads.any? { |r| rest.any? { |n| n.class == r.class && n.name == r.name } }
        yield id, tail, reads, rest, edges if block_given?
      end
      rebound = ResponseRoute.nodes(bodies.first).filter_map do |n|
        n.name if n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/)
      end
      [{}, f].each_with_index do |table, i|
        verdict = truth(tail.predicate, key, table, rebound)
        if verdict.nil?
          c[:unknown] += 1 if open && i == 1
          next
        end
        c[[:decided, i]] += 1 if open
        # With two edges each arm contributed exactly one, then before else.
        next unless edges.size == 2
        verdict = !verdict if tail.is_a?(Prism::UnlessNode)
        labels = edge_domain(edges[verdict ? 0 : 1], table, :ordinary) || full
        if i.zero?
          only[id] = labels
        else
          both[id] = f[id] & labels
        end
      end
    end
    @ids.each do |id|
      [f, only, both].each_with_index { |t, i| c[[i, [2, t.fetch(id).size].min]] += 1 }
      c[:forward_gain] += 1 if both[id].one? && f[id].size > 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| TailTruth.new(Input.read(root)).audit(counts) }
  p counts
end
