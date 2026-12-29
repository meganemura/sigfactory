# frozen_string_literal: true

require_relative "adaptive"

module Chain
  class ReservedOrder < Adaptive
    def protected_targets
      ways.select { |_, paths| paths.any? { |path| path.none? { ways.key?(_1) } } }.keys.to_set
    end

    def reserve(sequence, protected, cap)
      raise ArgumentError if cap.negative?
      spent = 0
      prefix = sequence.take_while do |key|
        spent += 1 if protected.include?(key)
        spent <= cap
      end
      picked = prefix.to_set
      tail = Adaptive.new([], false)
      ways.each do |id, paths|
        next if picked.include?(id) || paths.any? { _1.subset?(picked) }
        rest = paths.map { _1 - picked }.reject { _1.intersect?(protected) }
        tail.ways[id] = Supports.minimal(rest) unless rest.empty?
      end
      [prefix.size, prefix + tail.order(:full)]
    end

    def report(shared)
      goal = (2 * population).ceildiv(5)
      exact = Residual.new(ways).ranges.map(&:gain)
      protected = protected_targets
      seq = order(:full)
      limit = population / 10
      p shared: shared, protected: protected.size,
        spent: [limit, seq.size].map { (protected & seq.take(_1)).size }
      [0, protected.size - goal].uniq.each do |cap|
        cut, sequence = reserve(seq, protected, cap)
        inputs = Set.new
        gains = [0] + sequence.map { |key| score(ways, inputs.add(key)) }
        raise "Duplicate" unless sequence.size == inputs.size
        raise "Overspent" if (protected & inputs).size > cap
        raise "Incomplete" if gains.last < protected.size - cap
        first = gains.index { _1 >= goal }
        [limit, first, sequence.size].each { |k| check(sequence.take(k).to_set, gains.fetch(k)) }
        gaps = (0...[exact.size, gains.size].max).map do |k|
          (exact[k] || exact.last) - (gains[k] || gains.last)
        end
        raise "Exceeded optimum" if gaps.min.negative?
        check(sequence.take(gaps.index(gaps.max)).to_set, gains[gaps.index(gaps.max)] || gains.last)
        p worst: gaps.max, first_worst: gaps.index(gaps.max), drops: gains.each_cons(2).count { |a,b| a > b }
        p cap: cap, cut: cut, at_budget: gains.fetch(limit), threshold: first,
          final: gains.last, cost: sequence.size
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::ReservedOrder.new(runs, shared).report(shared) }
end
