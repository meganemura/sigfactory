# frozen_string_literal: true

require_relative "minimum"
require_relative "source"
require_relative "../input"

module Chain
  class Reach
    def initialize(graph, extra: {})
      problem = Minimum.new(graph)
      @base = problem.close([])
      @nodes = problem.inputs.keys.to_set - @base
      @links = Hash.new { |h, k| h[k] = Set.new }
      @nodes.each do |target|
        problem.inputs.fetch(target).each { |input| @links[input] << target if @nodes.include?(input) }
        extra.fetch(target, []).each { |input| @links[input] << target if @nodes.include?(input) }
      end
    end

    def following(id)
      seen = Set[id]
      queue = [id]
      queue.each { |key| @links[key].each { |child| queue << child if seen.add?(child) } }
      seen.delete(id)
    end

    # Include each seed in its own set, then subtract the fixed budget.
    # For every prefix P the optimum union is bounded by |P| plus the
    # largest k uncovered marginal sizes. The greedy union is a witness.
    def coverage(downstream, budget)
      budget = [budget, downstream.size].min
      sets = downstream.map { |key, ids| ids | [key] }
      covered = Set.new
      upper = sets.size
      budget.times do
        winner = sets.max_by(&:size)
        sizes = sets.map(&:size)
        upper = [upper, covered.size + sizes.max(budget).sum].min
        covered.merge(winner)
        sets = sets.filter_map do |s|
          remainder = s - winner
          remainder unless remainder.empty?
        end
        break if sets.empty?
      end
      raise "Inverted bounds" if covered.size > upper
      [covered.size - budget, upper - budget]
    end

    def measure
      downstream = @nodes.to_h { |id| [id, following(id)] }
      reachable = downstream.values.reduce(Set.new, :|)
      roots = @nodes - reachable
      budget = (@nodes.size + @base.size) / 10
      lower, upper = coverage(downstream, budget)
      { base: @base.size, unknown: @nodes.size, roots: roots.size,
        dead: @nodes.count { @links[_1].empty? }, isolated: roots.count { @links[_1].empty? },
        reachable: reachable.size, max: downstream.values.map(&:size).max,
        budget: budget, witness: lower, upper: [reachable.size, upper].min,
        by_kind: @nodes.group_by { _1[0] }.transform_values { |ids| [ids.size, ids.count { @links[_1].empty? }] } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    tree = Prism.parse(Input.read(root)).value
    [[], [:branch, :short_circuit]].each do |modes|
      scan = Chain::Source.new.initialize_mode(modes)
      scan.scan(tree)
      p Chain::Reach.new(scan.build).measure
    end
  end
end
