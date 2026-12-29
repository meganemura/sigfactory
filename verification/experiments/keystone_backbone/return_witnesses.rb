# frozen_string_literal: true

require_relative "site_ranking"

class ReturnWitnesses < SiteRanking
  def target(edge)
    return edge.source unless edge.message
    fixed = @closed[edge.source]&.type
    "m:#{fixed}##{edge.message}" if fixed
  end

  # Union over finite normal derivations. Keep explicit evidence
  # separate from the fact that any opaque endpoint admits any label.
  def paths(returns_only: false)
    concrete = {}
    opaque = {}
    @ids.each do |root|
      queue = [root]
      seen = Set[root]
      labels = Set.new
      queue.each do |id|
        edges = @rows[id]
        if !edges || (returns_only && !selected?(:returns, id, edges))
          opaque[root] = true
          next
        end
        edges.each do |edge|
          if (literal = edge_domain(edge, {}, :ordinary))
            labels.merge(literal)
          elsif (dest = target(edge)) && @rows.key?(dest)
            queue << dest if seen.add?(dest)
          else
            opaque[root] = true
          end
        end
      end
      concrete[root] = labels.to_a.sort
    end
    [concrete, opaque]
  end

  def audit(counts)
    f = models(:none, wide: true)
    equal = models(:returns, wide: true)
    concrete, opaque = paths
    tails = @scan.defs.to_h do |key, bodies|
      body = bodies.first.body if bodies.one?
      [@scan.method_id(key), body.is_a?(Prism::StatementsNode) ? body.body.last : nil]
    end
    only, external = paths(returns_only: true)
    domain = @base | self.class.core.keys | %i[other1 other2]
    @ids.each do |id|
      result = opaque[id] ? domain : concrete[id]
      alone = external[id] ? domain : only[id]
      raise unless (result - f[id]).empty? && (result - alone).empty?
      [alone, result].each_with_index do |values, i|
        status = if values.empty?
                   :empty
                 elsif values.size > 1
                   :alternative
                 elsif i == 1 && f[id].one?
                   :forward
                 else
                   :extra
                 end
        counts[[i, status]] += 1
      end
      counts[:finite_reduction] += 1 if result.size < f[id].size
      if selected?(:returns, id, @rows.fetch(id, []))
        counts[:multi] += 1
        counts[:mixed] += 1 if concrete[id].size >= 2
        counts[:mixed_conflict] += 1 if concrete[id].size >= 2 && equal[id].empty?
      end
      next unless equal[id].one? && f[id].size > 1
      witness = equal[id].first
      counts[:prior] += 1
      tail = tails[id]
      if (tail.is_a?(Prism::IfNode) && !tail.subsequent) || (tail.is_a?(Prism::UnlessNode) && !tail.else_clause)
        counts[:implicit_nil] += 1
        counts[:implicit_nil_fixed] += 1 if witness == "nil"
      end
      counts[:inherited] += 1 unless selected?(:returns, id, @rows.fetch(id, []))
      counts[:with_result] += 1 if result.include?(witness)
      counts[:other] += 1 if result.any? { |v| v != witness }
      counts[:concrete_other] += 1 if concrete[id].any? { |v| v != witness }
      counts[:opaque] += 1 if opaque[id]
      counts[:no_concrete] += 1 if concrete[id].empty?
      if opaque[id]
        counts[:direct] += 1 if @rows.fetch(id, []).any? do |edge|
          !edge_domain(edge, {}, :ordinary) && !@rows.key?(target(edge))
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ReturnWitnesses.new(Input.read(root)).audit(counts) }
  p counts
end
