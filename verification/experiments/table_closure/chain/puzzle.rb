# frozen_string_literal: true

# No guessed table. Each equation joins all sources. Two extremal
# solutions isolate feedback from ordinary propagation of external values.
require "tsort"
require_relative "graph"

module Chain
  class Puzzle
    attr_reader :graph, :universe, :lower, :upper, :feedback, :open, :cyclic, :literals

    def initialize(graph, extra: [])
      @graph = graph
      @inputs = graph.rows.transform_values { |edges| edges.filter_map(&:source).uniq }
      raise "Unknown endpoint" unless (@inputs.values.flatten - graph.rows.keys).empty?
      names = graph.rows.values.flatten.filter_map(&:literal) + extra
      @universe = (%w[nil true false ::Integer ::String ::Symbol] + names.flat_map { atoms(_1) } + [:other]).uniq.freeze
      @bits = universe.each_with_index.to_h { |v, i| [v, 1 << i] }
      @full = (1 << universe.size) - 1
      @literals = graph.rows.transform_values do |edges|
        raise "Empty source list" if edges.empty?
        raise "Dispatch needs its own transfer" if edges.any?(&:message)
        edges.filter_map(&:literal).reduce(0) { |memo, type| memo | mask(type) }
      end
      external = graph.rows.select { |_, edges| edges.any?(&:stop) }.keys
      @open = downstream(external)
      components = TSort.strongly_connected_components(graph.rows.each_key.method(:each),
        ->(id, &block) { @inputs.fetch(id).each(&block) })
      @cyclic = components.select { |component| component.size > 1 || @inputs[component.first].include?(component.first) }.flatten.to_set
      @feedback = downstream(cyclic.to_a)
      @lower = solve(0)
      @upper = solve(@full)
      raise "Bounds inverted" unless lower.all? { |id, m| (m & upper.fetch(id)) == m }
    end

    def atoms(name) = name == "bool" ? %w[true false] : [name]
    def mask(type) = atoms(type).reduce(0) { |m, atom| m | @bits.fetch(atom, @bits.fetch(:other)) }
    def width(m) = m.to_s(2).count("1")
    def labels(m) = universe.select { |atom| (m & @bits.fetch(atom)).positive? }

    def downstream(ids)
      queue = ids.dup
      reached = ids.to_set
      queue.each do |id|
        graph.dependents[id].each { |child| queue << child if reached.add?(child) }
      end
      reached
    end

    def solve(start, decision = nil, value = nil)
      table = graph.rows.keys.to_h { [_1, start] }
      queue = table.keys
      queue.each do |id|
        answer = if id == decision
                   value
                 elsif graph.rows.fetch(id).any?(&:stop)
                   @full
                 else
                   @inputs.fetch(id).reduce(literals.fetch(id)) { |m, k| m | table.fetch(k) }
                 end
        next if table[id] == answer
        table[id] = answer
        queue.concat(graph.dependents[id].to_a)
      end
      table
    end

    def reason(id)
      return :mixed if open.include?(id) && feedback.include?(id)
      return :external if open.include?(id)
      return :feedback if feedback.include?(id)
      :finite
    end

    def group(m)
      return :open if m == @full
      case width(m)
      when 0 then :empty
      when 1 then :one
      when 2..3 then :two_or_three
      else :many
      end
    end

    # A hypothetical cut is a boundary, not a proof of the given type.
    # The seed is excluded from every gain. Recompute its dependents only.
    def shrink(id, type)
      value = mask(type)
      return if upper.fetch(id) != @full || value == @full || (value & @bits.fetch(:other)).positive?
      table = upper.dup
      table[id] = value
      queue = graph.dependents[id].to_a
      changed = {}
      queue.each do |child|
        next if child == id || graph.rows.fetch(child).any?(&:stop)
        narrowed = @inputs[child].reduce(literals[child]) { |m, k| m | table.fetch(k) }
        next if table[child] == narrowed
        raise "Widening" unless (table[child] & narrowed) == narrowed
        table[child] = changed[child] = narrowed
        queue.concat(graph.dependents[child].to_a)
      end
      { reduced: changed.size, eliminated: changed.sum { |k, m| width(upper[k]) - width(m) },
        single: changed.values.count { group(_1) == :one }, changed: changed }
    end

    def summary
      { alphabet: universe.size, reasons: upper.keys.map { reason(_1) }.tally,
        cyclic: cyclic.size, unequal: upper.count { |id, m| lower[id] != m },
        upper: upper.values.map { group(_1) }.tally, lower: lower.values.map { group(_1) }.tally }
    end
  end
end
