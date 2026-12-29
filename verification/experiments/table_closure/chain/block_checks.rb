# frozen_string_literal: true

require_relative "paid_calls"

module Chain
  class BlockChecks
    # One check per target even when several sends must be checked.
    # Every result is otherwise supplied for free in this relaxation.
    def self.gate(data, kind)
      data.map do |g, ids, extra, fees, missing, groups|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        checks = fees.dup
        groups.each do |id, group|
          next unless kind == :all || group == kind
          token = "review:block:" + id
          checks << token
          copy.add(token, :review, stop: :outside)
          copy.rows[id] = g.rows.fetch(id).reject { _1.stop == :complex_call }
          copy.add(id, :gate, source: token)
        end
        [copy, ids, extra, checks, missing, {}]
      end
    end

    def self.trials(data)
      %i[all other_block format forwarded_block].to_h do |kind|
        [kind, PaidLimits.measure(gate(data, kind), nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidCalls.data(pairs)
  Chain::PaidLimits.report(data, Chain::BlockChecks.trials(data), pairs.map(&:last))
end
