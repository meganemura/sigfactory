# frozen_string_literal: true

require_relative "selection"

module Chain
  class Annotated < Panel
    attr_reader :categories

    # Separate syntactic exit values from branch tests and earlier
    # statements. Unsupported constructs keep all their mentions.
    def split(node, role, key, groups)
      return unless node
      case node
      when Prism::StatementsNode
        node.body.each_with_index do |child, i|
          split(child, i == node.body.size - 1 ? role : :discard, key, groups)
        end
      when Prism::IfNode, Prism::UnlessNode
        split(node.predicate, :guard, key, groups)
        split(node.statements, role, key, groups)
        split(node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause, role, key, groups)
      when Prism::ElseNode
        split(node.statements, role, key, groups)
      when Prism::ReturnNode
        split(node.arguments, :result, key, groups)
      else
        parts = ResponseRoute.nodes(node)
        opaque = parts.any? { _1.is_a?(Prism::ReturnNode) || _1.is_a?(Prism::BeginNode) }
        groups[opaque ? :opaque : role].merge(occurrences(node, key).keys)
      end
    end

    def roles
      out = {}
      defs.each do |key, nodes|
        id = method_id(key)
        next unless @categories[id] == :control_flow
        @rebound = ResponseRoute.nodes(nodes.first).filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
        groups = Hash.new { |h, k| h[k] = Set.new }
        split(nodes.first.body, :result, key, groups)
        labels = {}
        %i[discard guard opaque result].each { |kind| groups[kind].each { labels[_1] = kind } }
        out[id] = labels
      end
      out
    end

    def projection(options)
      @categories = options.to_h do |id, deps|
        rows = graph.rows.fetch(id)
        stops = rows.filter_map(&:stop).uniq.sort
        [id, stops.empty? ? :recorded : stops.one? ? stops.first : :mixed]
      end
      super
    end
  end

  class Loss < Selection
    def trace(seeds, categories, roles)
      any = expand(seeds, Set.new, false)
      all = expand(seeds, Set.new, true)
      missing = any - all
      external = missing.to_h { |id| [id, @inputs.fetch(id).reject { any.include?(_1) }] }
      direct = external.select { |_, xs| !xs.empty? }.keys.to_set
      downstream = direct.dup
      queue = direct.to_a
      queue.each do |id|
        @outputs.fetch(id).each do |target|
          queue << target if missing.include?(target) && downstream.add?(target)
        end
      end
      by_kind = direct.group_by { categories.fetch(_1) }
      recovery = by_kind.transform_values do |ids|
        relaxed = @inputs.dup
        ids.each { |id| relaxed[id] = relaxed[id] - external[id] }
        added = Selection.new(relaxed).expand(seeds, Set.new, true) - all
        raise "Escaped relaxed reach" unless added.subset?(missing)
        [ids.size, added.size, (added - ids).size]
      end
      flow = external.slice(*by_kind.fetch(:control_flow, []))
      labels = flow.map { |id, xs| xs.map { |x| roles.fetch(id).fetch(x, :unknown) }.uniq.sort }
      yield flow.keys.zip(labels).to_h if block_given?
      sensitivity = [[:guard], [:discard], [:guard, :discard]].map do |drop|
        relaxed = @inputs.dup
        roles.each do |id, map|
          kept = relaxed.fetch(id).reject { |x| drop.include?(map[x]) }
          relaxed[id] = kept
        end
        trial = Selection.new(relaxed)
        free = roles.keys.select { |id| relaxed.fetch(id).empty? && !@inputs.fetch(id).empty? }
        initial = trial.expand(free, Set.new, true)
        remaining = seeds - initial.to_a
        now = trial.expand(free + remaining, Set.new, true)
        raise "Lost coverage" unless all.subset?(now)
        [drop, { grants: free.size, initial: initial.size, decisions: remaining.size,
                 following: now.size - initial.size - remaining.size, added: (now - all).size }]
      end
      { roles: labels.tally, sensitivity: sensitivity, lost: missing.size, direct: direct.size, downstream: (downstream - direct).size,
        cyclic: (missing - downstream).size, missing_inputs: external.values.flatten(1).uniq.size,
        kinds: recovery, downstream_kinds: (downstream - direct).map { categories.fetch(_1) }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  categories = {}
  roles = {}
  graphs = Chain::Annotated.load(ARGV) do |index, scan|
    scan.categories.each { |id, kind| categories[[index, id]] = kind }
    scan.roles.each { |id, map| roles[[index, id]] = map.transform_keys { [index, _1] } }
  end
  graphs.each do |label, graph|
    trial = Chain::Loss.new(graph)
    seeds, = trial.greedy(393, false)
    p [label, trial.trace(seeds, categories, roles)]
  end
end
