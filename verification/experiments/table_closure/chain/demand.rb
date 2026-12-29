# frozen_string_literal: true

# A second model for comparison only. A component is assumed to carry one
# uniform class, including all of its writes and inputs. Reject conflicts.
# The outside class remains a candidate under all message requirements.
require_relative "puzzle"

module Chain
  class Demand
    BUILTINS = { "nil" => "NilClass", "true" => "TrueClass", "false" => "FalseClass" }.freeze

    def initialize(puzzle, demands, modules)
      @puzzle = puzzle
      @demands = demands
      @modules = modules
      @mask = {}
    end

    def supports?(atom, name)
      return true if atom == :other
      klass = BUILTINS.fetch(atom) { atom.delete_prefix("::") }
      info = @modules[klass]
      return true unless info && info["class"] && info["objects"]&.any?
      info["objects"].any? do |ancestor|
        methods = @modules.dig(ancestor, "methods")
        !methods || methods.key?(name)
      end
    end

    def mask(name)
      @mask[name] ||= @puzzle.universe.each_with_index.sum { |atom, i| supports?(atom, name) ? 1 << i : 0 }
    end

    def components
      links = Hash.new { |h, k| h[k] = Set.new }
      @puzzle.graph.rows.each do |id, edges|
        edges.filter_map(&:source).each do |source|
          links[id] << source
          links[source] << id
        end
      end
      seen = Set.new
      @puzzle.upper.keys.filter_map do |start|
        next unless seen.add?(start)
        ids = [start]
        ids.each { |id| links[id].each { |x| ids << x if seen.add?(x) } }
        common = ids.map { @puzzle.upper.fetch(_1) }.reduce(:&)
        names = ids.flat_map { @demands.fetch(_1, []).to_a }.uniq
        narrowed = names.reduce(common) { |m, name| m & mask(name) }
        { ids: ids, common: common, narrowed: narrowed, names: names }
      end
    end

    def measure(components)
      summary = Hash.new(0)
      components.each do |row|
        ids = row[:ids]
        n = row[:narrowed]
        if n.zero?
          summary[row[:common].zero? ? :uniform_conflict : :message_conflict] += ids.size
          next
        end
        ids.each do |id|
          summary[:uniform_reduced] += 1 if row[:common] != @puzzle.upper[id]
          summary[:message_reduced] += 1 if n != row[:common]
          summary[:indirect] += 1 if n != row[:common] && @demands.fetch(id, []).empty?
          summary[:other_only] += 1 if @puzzle.labels(n) == [:other]
          summary[@puzzle.group(n)] += 1
        end
      end
      summary
    end
  end
end
