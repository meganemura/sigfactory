# frozen_string_literal: true

require_relative "formal_transfer"

module Chain
  class IncomingLink < FormalTransfer
    # Unique app spelling is a filter, not evidence of lookup. Require
    # dispatch and call coverage separately for all proposed transfers.
    def incoming(g)
      owners = defs.keys.group_by(&:last)
      sites = Hash.new { |h,k| h[k] = [] }
      defs.each do |key, nodes|
        nodes.each do |body|
          parts = ResponseRoute.nodes(body)
          complex = parts.any? { |n| n != body && %i[def_node class_node module_node singleton_class_node].include?(n.type) }
          writes = parts.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
          parts.grep(Prism::CallNode).each { |c| sites[c.name.to_s] << [key, c, writes, complex] }
        end
      end
      proposals = {}.compare_by_identity
      counts = Hash.new(0)
      parameters.each do |key, params|
        params.each_with_index do |id, i|
          row = g.rows[id]
          next unless row&.one? && row.first.stop == :no_visible_call
          calls = sites[key.last]
          reason = if calls.empty?
                     :absent
                   elsif !owners.fetch(key.last).one? || !defs.fetch(key).one? || key.last == "initialize"
                     :ambiguous
                   elsif calls.any? { |_, c, _, complex| complex || c.block || c.safe_navigation? ||
                     c.attribute_write? || !c.receiver || c.arguments&.arguments&.size != params.size ||
                     c.arguments.arguments.any? { |a| %i[splat_node keyword_hash_node forwarding_arguments_node].include?(a.type) } }
                     :shape
                   else
                     sources = calls.map do |owner, c, writes, _|
                       @rebound = writes
                       expr = c.arguments.arguments.fetch(i)
                       receiver_slot(expr, owner) || formal(expr, owner) || Binding::LITERALS[expr.type]
                     end
                     if sources.any? { |s| !s || s == id || !(g.rows.key?(s) || Binding::LITERALS.value?(s)) }
                       :value
                     else
                       proposals[row.first] = sources.uniq
                       :linked
                     end
                   end
          counts[reason] += 1
          yield id, reason if block_given?
        end
      end
      [proposals, counts]
    end

    def self.connect_calls(g, proposals)
      copy = Graph.new
      g.rows.each do |id, edges|
        copy.rows[id] = edges.flat_map do |edge|
          next [edge] unless proposals.key?(edge)
          proposals.fetch(edge).map do |source|
            attrs = g.rows.key?(source) ? { source: source } : { literal: source }
            edge.with(**attrs, stop: nil, requires: edge.requires + %i[dispatch all_calls lexical_binding field_identity])
          end
        end
      end
      copy
    end

    def self.read(root, project)
      load(root, project) do |scan, _, graph, missing, ids, mapping|
        proposals, counts = scan.incoming(graph)
        warn counts.inspect
        [connect_calls(graph, proposals), missing, ids, mapping]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::IncomingLink.read(*_1) }
  Chain::CohortCurve.measure(runs, pairs.map(&:last))
end
