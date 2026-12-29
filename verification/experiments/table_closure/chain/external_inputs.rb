# frozen_string_literal: true

require_relative "stages"

module Chain
  class ExternalInputs < Exits
    attr_reader :calls

    def build
      @calls = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::CallNode)
        graph.rows.fetch(target).drop(first).each do |e|
          next unless e.stop == :external_call
          @calls[e] ||= [origin(expr, key), expr.arguments&.arguments&.size || 0]
        end
      end
      result
    end

    def self.load(root, project)
      Supports.load(root, project) do |scan, modules|
        ext = new.initialize_mode([:branch, :short_circuit] + Combination::RULES)
        ext.defs.merge!(scan.defs)
        ext.build
        graph, missing, original = Supports.stitch(ext.exits, scan.slots, modules)
        mapping = {}.compare_by_identity
        graph.rows.each_value do |edges|
          edges.each do |e|
            next unless e.stop == :external_call
            dest, arity = ext.calls.fetch(e)
            kind, owner, info = FieldLookup.first(modules, dest)
            if owner && info[2] != owner.last
              kind = :alias
              owner = nil
            end
            mapping[e] = [kind, owner, arity, dest.last]
          end
        end
        return yield(ext, modules, graph, missing, original, mapping) if block_given?
        [graph, missing, original, mapping]
      end
    end

    def self.expand(graph, missing, original, mapping, split: false)
      copy = Graph.new
      inputs = Set.new
      graph.rows.each do |id, edges|
        copy.rows[id] = edges.map do |e|
          next e unless mapping.key?(e)
          _, owner, arity, = mapping.fetch(e)
          next e unless owner
          token = "external:" + JSON.generate([owner, split ? arity : nil])
          inputs << token
          e.with(source: token, stop: nil, requires: e.requires + %i[dispatch constant_identity external_coverage])
        end
      end
      inputs.each { copy.add(_1, :contract, stop: :outside) }
      [copy, missing, original, inputs]
    end
  end
end

module Chain
  class ExternalInputs
    def self.measure(runs, split: false)
      f = Choices.new
      expanded = runs.each_with_index.map do |run, i|
        g, missing, ids, inputs = expand(*run, split: split)
        f.add(i, g, missing, ids, writers: false, literals: true, additional: inputs)
        [g, missing, ids]
      end
      exact, greedy, picks = f.curves
      p split: split, population: f.population, baseline: f.baseline, reachable: f.ways.size,
        contracts: expanded.sum { |g,| g.rows.keys.grep(/^external:/).size }
      [1, 2, 5, 10, 42, 100, 247, 313, f.population / 10, picks.size - 1].uniq.each do |k|
        chosen = picks[k] || picks.last
        contracts = chosen.count { _1.last.start_with?("external:") }
        p budget: k, followers: exact[k] || exact.last, greedy: greedy[k] || greedy.last,
          contracts: contracts, slots: chosen.size - contracts
      end
      p replay: Replay.verify(expanded, f)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::ExternalInputs.load(*_1) }
  p edges: runs.flat_map { _1.last.values.map(&:first) }.tally
  [false, true].each { |split| Chain::ExternalInputs.measure(runs, split: split) }
end
