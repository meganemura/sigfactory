# frozen_string_literal: true

require_relative "contracts"

module Chain
  # Each contract has a nonempty finite set of tags. No contract is
  # known until its whole set is supplied. Literal roots are fixed.
  class Unions
    attr_reader :rows, :groups

    def initialize(scan)
      @rows = {}
      scan.measure do |components, support, tags|
        @groups = components
        components.flatten.each { |id| @rows[id] = [support.fetch(id), tags.fetch(id)] }
      end
    end

    def resolve(id, known)
      inputs, literals = rows.fetch(id)
      return unless inputs.all? { known.key?(_1) }
      inputs.reduce(literals) do |set, key|
        values = known.fetch(key)
        raise "Empty contract" if values.empty?
        set | values
      end
    end

    # All targets share one fixed set of mandatory producers. Each
    # component uses disjoint keys, so local optima combine by knapsack.
    def frontier(cap: 1, width: nil)
      raise "Invalid cap" unless cap.positive?
      eligible = rows.select { |_, (keys, fixed)| !width || fixed.size + cap * keys.size <= width }
      dp = [0]
      groups.each do |ids|
        local = eligible.slice(*ids).values.map(&:first)
        next if local.empty?
        keys = local.reduce(Set.new, :|).to_a
        raise "Component too large for enumeration" if keys.size > 16
        scores = (0..keys.size).map do |n|
          keys.combination(n).map do |subset|
            available = subset.to_set
            local.count { _1.subset?(available) }
          end.max
        end
        updated = Array.new(dp.size + keys.size, 0)
        dp.each_with_index do |prior, i|
          scores.each_with_index do |gain, j|
            updated[i + j] = [updated[i + j], prior + gain].max
          end
        end
        dp = updated
      end
      raise "Incomplete frontier" unless dp.last == eligible.size
      dp
    end

    def summary(cap)
      raise "Invalid cap" unless cap.positive?
      { literal: rows.values.map { _1.last.size }.tally,
        minimum: rows.values.map { [1, _1.last.size].max }.tally,
        maximum: rows.values.map { |keys, fixed| fixed.size + cap * keys.size }.tally,
        largest: groups.map { |ids| ids.flat_map { rows[_1].first.to_a }.uniq.size }.max }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "../input"
  combined = [0]
  ARGV.each do |root|
    scan = Chain::Contracts.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    model = Chain::Unions.new(scan)
    p model.summary(1), model.summary(2)
    [nil, 1, 2].each do |width|
      dp = model.frontier(width: width)
      unless width
        next_curve = Array.new(combined.size + dp.size - 1, 0)
        combined.each_with_index do |score, i|
          dp.each_with_index { |n, j| next_curve[i + j] = [next_curve[i + j], score + n].max }
        end
        combined = next_curve
      end
      p width: width, required: dp.size - 1, covered: dp.last, gains: [1, 5, 10, 20, 50].map { dp[_1] || dp.last }, half: dp.index { _1 * 2 >= dp.last }
    end
  end
  p aggregate: combined.last, required: combined.size - 1, half: combined.index { _1 * 2 >= combined.last },
    budget: [1, 10, 40, 70, 100, 200, 300, 400].to_h { [_1, combined[_1] || combined.last] }
end
