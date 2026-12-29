# frozen_string_literal: true

# Bounds for knowing producer locations under the all-inputs rule.
# Deliberately erase types here. A sufficient structural cut need not
# produce a consistent Ruby type assignment.
require_relative "puzzle"

module Chain
  class Minimum
    attr_reader :inputs, :forced

    def initialize(graph)
      @inputs = {}
      @forced = Set.new
      graph.rows.each do |key, edges|
        next if key.to_s.start_with?("m:") && key.to_s.end_with?("#initialize")
        raise "Non-static dependency" if edges.any?(&:message)
        forced << key if edges.any?(&:stop)
        inputs[key] = edges.filter_map(&:source).uniq
      end
      raise "Missing input" unless (inputs.values.flatten - inputs.keys).empty?
    end

    def close(decisions)
      known = decisions.to_set.dup
      loop do
        before = known.size
        inputs.each do |key, deps|
          known << key if !forced.include?(key) && deps.all? { known.include?(_1) }
        end
        break if known.size == before
      end
      known
    end

    def bounds
      base = close([])
      remaining = inputs.keys.to_set - close(forced)
      components = TSort.strongly_connected_components(remaining.method(:each),
        ->(id, &block) { inputs[id].select { remaining.include?(_1) }.each(&block) })
      cycles = components.select { |xs| xs.size > 1 || inputs[xs.first].include?(xs.first) }
      lower = forced.size + cycles.size
      cut = forced | cycles.flatten.to_set
      cycles.flatten.sort.each do |key|
        smaller = cut - [key]
        cut = smaller if close(smaller).size == inputs.size
      end
      reached = close(cut)
      raise "Invalid bounds" unless reached.size == inputs.size && lower <= cut.size
      { total: inputs.size, structural_base: base.size, forced: forced.size, cyclic_groups: cycles.size,
        lower: lower, upper: cut.size, following: (reached - cut - base).size, left: (inputs.keys - reached.to_a).size,
        decisions: cut.to_a, cycles: cycles }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "source"
  require_relative "../input"
  ARGV.each do |root|
    scan = Chain::Source.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    p Chain::Minimum.new(scan.build).bounds.except(:decisions, :cycles)
  end
end
