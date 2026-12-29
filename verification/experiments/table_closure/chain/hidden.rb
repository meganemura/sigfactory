# frozen_string_literal: true

require_relative "budget"

module Chain
  # Inspect only blocked expression leaves. Keep the original equations
  # unchanged. The innermost edge call owns each emitted barrier.
  class Hidden < Combination
    attr_accessor :extended

    def build
      @hidden = {}.compare_by_identity
      built = super
      if extended
        defs.each do |key, nodes|
          next unless nodes.one?
          node = nodes.first
          @rebound = ResponseRoute.nodes(node).filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
          graph.rows.fetch(method_id(key)).each do |edge|
            @hidden[edge] = occurrences(node.body, key) if edge.stop == :control_flow
          end
        end
      end
      built
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      graph.rows.fetch(target).drop(first).each do |edge|
        next unless edge.stop && !@hidden.key?(edge)
        @hidden[edge] = occurrences(expr, key)
      end
      result
    end

    def occurrences(expr, key)
      found = Hash.new { |h, k| h[k] = Set.new }
      pending = [[expr, :root]]
      seen = Set.new
      until pending.empty?
        node, role = pending.pop
        next unless node && seen.add?([node, role])
        next if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        slot = receiver_slot(node, key)
        if extended && !slot && node.is_a?(Prism::LocalVariableReadNode) && node.depth.zero? && !@rebound.include?(node.name)
          slot = parameter_id(key, node.name)
        end
        found[slot] << role if slot
        pending << [@values.fetch(node), :alias] if substitute?(node)
        if role == :root && node.is_a?(Prism::CallNode)
          pending << [node.receiver, :receiver]
          node.arguments&.arguments&.each { pending << [_1, :argument] }
          pending << [node.block, :nested]
        else
          node.compact_child_nodes.each { pending << [_1, :nested] }
        end
      end
      found
    end

    # Relax every dependency to a choice of just one fresh input.
    # A source component still needs a seed. Singleton components
    # without a self-edge were never eligible as followers.
    def projection(options)
      components = TSort.strongly_connected_components(options.method(:each_key),
        ->(id, &block) { options.fetch(id).each(&block) })
      closed = components.select do |xs|
        group = xs.to_set
        xs.all? { |id| options.fetch(id).subset?(group) }
      end
      roots = closed.count { |xs| options.fetch(xs.first).empty? }
      isolated_loops = options.count { |id, xs| xs == Set[id] }
      ancestors = options.filter_map do |target, inputs|
        next if inputs.empty?
        visited = Set.new
        pending = inputs.to_a
        until pending.empty?
          id = pending.pop
          pending.concat(options.fetch(id).to_a) if visited.add?(id)
        end
        visited.delete(target)
        visited unless visited.empty?
      end
      packed = Set.new
      disjoint = ancestors.sort_by(&:size).count do |xs|
        next false unless packed.disjoint?(xs)
        packed.merge(xs)
      end
      { candidates: options.size - roots, cycles: closed.size - roots, upper: options.size - closed.size,
        disjoint: disjoint, isolated_loops: isolated_loops }
    end

    def report
      problem = Minimum.new(graph)
      base = problem.close([])
      options = problem.inputs.except(*base.to_a).transform_values { _1.to_set - base }
      empty = problem.inputs.select { |_, xs| xs.empty? }.keys
      blocked = empty.select { problem.forced.include?(_1) }
      roles = Hash.new(0)
      reasons = Hash.new(0)
      absent = Hash.new(0)
      scenarios = blocked.map do |id|
        edges = graph.rows.fetch(id).select(&:stop)
        candidates = edges.map do |edge|
          @hidden.fetch(edge, {}).select { |slot, _| slot != id && problem.inputs.key?(slot) }
        end
        fresh = candidates.map { |xs| xs.reject { |slot, _| base.include?(slot) } }
        options.fetch(id).merge(fresh.flat_map(&:keys))
        labels = fresh.flat_map { |xs| xs.values.flat_map(&:to_a) }.uniq
        labels.each { roles[_1] += 1 }
        edges.map(&:stop).uniq.each { (labels.empty? ? absent : reasons)[_1] += 1 }
        if edges.none? { @hidden.key?(_1) }
          :outside
        elsif candidates.all?(&:empty?)
          :none
        elsif labels.empty?
          :base_only
        elsif fresh.any?(&:empty?)
          :partial
        elsif (labels & [:receiver, :argument]).empty?
          :indirect
        else
          :direct_present
        end
      end
      { projection: projection(options), empty: empty.size, blocked: blocked.size, cases: scenarios.tally, roles: roles,
        with_fresh: reasons, without_fresh: absent }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  extended = ARGV.delete("--extended")
  ARGV.each do |root|
    scan = Chain::Hidden.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.extended = extended
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    p scan.report
  end
end
