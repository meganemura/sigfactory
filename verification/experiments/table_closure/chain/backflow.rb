# frozen_string_literal: true

require_relative "trade"

module Chain
  class Backflow
    attr_reader :paths

    def initialize(graph, labels)
      @graph = graph
      @labels = labels
      @paths = Hash.new { |h, k| h[k] = {} }
      labels.each_key do |root|
        queue = [[root, 0]]
        queue.each do |id, depth|
          graph.rows.fetch(id).each do |edge|
            source = edge.source
            next unless source && !edge.message && !labels.key?(source)
            next if paths[source].key?(root)
            paths[source][root] = [depth + 1, edge.kind]
            queue << [source, depth + 1]
          end
        end
      end
    end

    def self.contexts(scan)
      sites = Hash.new { |h, k| h[k] = Set.new }
      scan.defs.each do |key, nodes|
        next unless nodes.one?
        parts = ResponseRoute.nodes(nodes.first)
        parents = {}
        parts.each { |node| node.compact_child_nodes.each { parents[_1] = node } }
        parts.grep(Prism::CallNode).each do |call|
          dest = scan.origin(call, key)
          next unless dest && (ids = scan.parameters[dest])
          args = call.arguments&.arguments || []
          next unless ids.size == args.size
          args.zip(ids).each do |arg, id|
            next unless arg.is_a?(Prism::LocalVariableReadNode) && arg.depth.zero?
            child = call
            tags = []
            while (parent = parents[child])
              case parent
              when Prism::WhenNode, Prism::InNode then tags << :case_arm
              when Prism::IfNode, Prism::UnlessNode
                tags << :branch unless parent.predicate.equal?(child)
              when Prism::AndNode, Prism::OrNode
                tags << :short_circuit if parent.right.equal?(child)
              when Prism::BlockNode, Prism::LambdaNode then tags << :block
              end
              child = parent
            end
            sites[[scan.parameter_id(key, arg.name), id]] << (tags.first || :other)
          end
        end
      end
      sites
    end

    def self.intersections(scan, graph, labels, reference)
      sites = contexts(scan)
      inputs = Minimum.new(graph).inputs
      extras = reference.filter_map do |id, (status, type, interface)|
        next unless inputs.key?(id) && !labels.key?(id) && %i[typed interface].include?(status)
        [id, [status, type, interface]]
      end.to_h
      multi = new(graph, labels.merge(extras)).paths.select { |_, origins| origins.size > 1 }
      result = multi.map do |id, origins|
        distinct = origins.keys.map { extras.fetch(_1, :previous) }.uniq.size
        gates = origins.flat_map { |root, (depth, _)| depth == 1 ? sites[[id, root]].to_a : [:indirect] }.uniq.sort
        [id[0], reference.dig(id, 0), distinct, gates]
      end
      result.tally
    end

    def self.frontier(graph, labels, reference)
      open = Minimum.new(graph).inputs.keys - labels.keys
      parents = Hash.new { |h, k| h[k] = Set.new }
      open.each do |id|
        graph.rows.fetch(id).each do |e|
          parents[e.source] << id if e.source && e.source != id && !labels.key?(e.source)
        end
      end
      plans = [%i[typed], %i[typed interface]].map do |statuses|
        extras = open.filter_map do |id|
          status, type = reference[id]
          [id, type || status] if statuses.include?(status)
        end.to_h
        trial = new(graph, labels.merge(extras))
        { extra: extras.size, reached: trial.paths.size,
          multi: trial.paths.count { |_, origins| origins.size > 1 } }
      end
      { open: open.size, sources: parents.size, parents: parents.values.map(&:size).tally,
        mixed: parents.values.count { |xs| xs.map { _1[0] }.uniq.size > 1 },
        sources_by_status: parents.keys.map { reference.dig(_1, 0) }.tally, plans: plans }
    end

    def measure(reference)
      mult = paths.select { |_, origins| origins.size > 1 }
      direct = paths.select { |_, origins| origins.values.any? { _1.first == 1 } }
      agreements = mult.values.map do |origins|
        tags = origins.keys.map { @labels.fetch(_1) }.uniq
        next :same if tags.one?
        (tags - %w[bool true false]).empty? ? :boolean : :distinct
      end
      checks = paths.map do |id, origins|
        status, type = reference[id]
        next status || :absent unless status == :typed && Graph.exact?(type)
        origins.keys.all? { @labels.fetch(_1) == type } ? :equal : :different
      end
      { reached: paths.size, direct: direct.size, multi: mult.size, agreement: agreements.tally,
        inputs: paths.keys.map { _1[0] }.tally, checks: checks.tally,
        depth: paths.values.map { |x| x.values.map(&:first).min }.tally,
        barriers: paths.keys.flat_map { |id| @graph.rows.fetch(id).filter_map(&:stop).uniq }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Trade.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  reference = inventory(ARGV.last)
  graph = scan.model(scan.exits, reference)
  seeds, derived = scan.snapshot(graph, reference)
  labels = seeds.merge(derived.transform_values(&:type))
  p Chain::Backflow.intersections(scan, graph, labels, reference)
  p Chain::Backflow.frontier(graph, labels, reference)
  inputs = Chain::Minimum.new(graph).inputs
  extra = reference.filter_map do |id, (status, type, _)|
    next unless inputs.key?(id) && !labels.key?(id) && status == :typed && Chain::Graph.exact?(type)
    [id, type]
  end.to_h
  free = graph.close(seeds.merge(extra)).except(*labels.keys, *extra.keys)
  p extras: extra.size, forward: free.size, reverse: Chain::Backflow.new(graph, labels.merge(extra).merge(free.transform_values(&:type))).measure(reference)
  p Chain::Backflow.new(graph, labels).measure(reference)
end
