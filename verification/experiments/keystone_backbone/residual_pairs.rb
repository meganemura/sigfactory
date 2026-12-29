# frozen_string_literal: true

require_relative "inherited_fields"

class ResidualPairs < InheritedFields
  def residual(id, table, path = [])
    return [] if table.key?(id)
    return [[:cycle, nil]] if path.include?(id)
    return [[:absent, nil]] unless @rows.key?(id)
    @rows.fetch(id).flat_map do |edge|
      next [] if edge_domain(edge, table, :ordinary)
      next [[edge.stop, @expressions[edge]]] if edge.stop
      next [[:dispatch, @expressions[edge]]] if edge.message && !@closed[edge.source]
      dest = edge.message ? "m:#{@closed.fetch(edge.source).type}##{edge.message}" : edge.source
      residual(dest, table, path + [id])
    end
  end

  def self_trial(c)
    owners = {}
    @scan.defs.each do |key, bodies|
      next if key[1] || !bodies.one?
      nodes = ResponseRoute.nodes(bodies.first)
      next if nodes.any? { |n| n.is_a?(Prism::BlockNode) || n.is_a?(Prism::LambdaNode) }
      nodes.grep(Prism::SelfNode).each { |s| owners[s.location.start_offset] = key.first }
    end
    [false, true].each do |forward|
      table = forward ? @finite.dup : {}
      loop do
        before = table.size
        @rows.each do |id, edges|
          next if table.key?(id)
          values = edges.map do |e|
            node = @expressions[e]
            if node.is_a?(Prism::SelfNode) && (owner = owners[node.location.start_offset])
              [owner]
            elsif forward
              edge_domain(e, table, :ordinary)
            end
          end
          table[id] = values.flatten.uniq unless values.include?(nil)
        end
        break if table.size == before
      end
      c[[:self, forward, :one]] += table.values.count(&:one?)
      c[[:self, forward, :multi]] += (table.keys - @finite.keys).count { |id| table[id].size > 1 }
    end
  end

  def measure(c)
    self_trial(c)
    f = models(:none, wide: true)
    finder = closure
    demands(:all).each do |id, names|
      next if names.empty? || !f[id].include?(:other1)
      original = blockers(id)
      next unless original.size == 2 || original == [:expression]
      group = original.size == 2 ? :pair : :expression
      c[group] += 1
      [@finite, finder].each_with_index do |table, i|
        pending = residual(id, table)
        types = pending.map(&:first).uniq.sort
        c[[group, i, types.size]] += 1
        c[[:rank, types]] += 1 if group == :pair && i.zero?
        if table.key?(id)
          labels = table.fetch(id)
          c[[group, :fixed]] += 1 if labels.one?
          c[[group, :multi]] += 1 if labels.size > 1
          c[[group, :reject_array]] += 1 if labels.size == 2 && labels.include?("::Array") &&
                                             !names.subset?(self.class.core.fetch("::Array"))
        end
        next unless i.zero? && group == :expression
        kinds = pending.map { |_, node| node.type }.uniq
        c[[:syntax, kinds.one? ? kinds.first : :mixed]] += 1
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ResidualPairs.new(Input.read(root)).measure(counts) }
  p counts.sort_by { |_, count| -count }
end
