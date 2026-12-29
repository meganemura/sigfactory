# frozen_string_literal: true

require_relative "prefix"

module Chain
  class Choices < Prefix
    State = Data.define(:gain, :count, :must, :may) do
      def join(other)
        return self if gain > other.gain
        return other if gain < other.gain
        State.new(gain, count + other.count, must & other.must, may | other.may)
      end

      def product(other)
        State.new(gain + other.gain, count * other.count, must | other.must, may | other.may)
      end
    end

    # Among maximizers use the smallest actual cost. Padding a saturated
    # answer with unused decisions cannot make them meaningful choices.
    def optimal
      blocks = components
      keys = blocks.flat_map(&:first)
      bit = keys.each_with_index.to_h { |id, i| [id, 1 << i] }
      dp = [State.new(0, 1, 0, 0)]
      blocks.each do |ids, rows|
        options = (0..ids.size).map do |n|
          ids.combination(n).map do |set|
            mask = set.sum { bit.fetch(_1) }
            State.new(score(rows, set.to_set), 1, mask, mask)
          end.reduce(:join)
        end
        options = options.take(options.map(&:gain).index(options.map(&:gain).max) + 1)
        dp = (0..dp.size + options.size - 2).map do |k|
          ([0, k - dp.size + 1].max..[k, options.size - 1].min).map do |i|
            dp[k - i].product(options[i])
          end.reduce(:join)
        end
      end
      best = 0
      states = dp.each_index.map do |k|
        best = k if dp[k].gain > dp[best].gain
        [best, dp[best]]
      end
      [bit, states]
    end

    def summarize
      bits, states = optimal
      raise "Frontier mismatch" unless states.map { _1.last.gain } == curves.first
      pair = states.fetch(2).last.must
      pivot = states.index(states.max_by { |cost, s| s.gain - cost })
      anchor = states[pivot].last.must
      last = states.each_index.drop(pivot).take_while { |k| (states[k].last.must & anchor) == anchor }.last
      p pivot: pivot, anchor_end: last
      p budgets_requiring_pair: states.count { |_, s| (s.must & pair) == pair } if pair.digits(2).sum == 2
      states.each_with_index do |(cost, s), k|
        required = bits.filter_map { |(_, id), b| id[0] if (b & s.must).positive? }
        p budget: k, cost: cost, gain: s.gain, sets: s.count,
          required: required.tally, optional: (s.may ^ s.must).digits(2).sum
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  all = Chain::Choices.new
  ARGV.each_slice(2).with_index do |pair, i|
    all.add(i, *Chain::Supports.load(*pair), writers: false, literals: true)
  end
  all.summarize
end
