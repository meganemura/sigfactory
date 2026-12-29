# frozen_string_literal: true

require_relative "outcome_limits"

module Chain
  class OutcomeChecks
    # An alternate one-review proof dominates direct selection at the
    # same cost. Keep all original producers on an internal node.
    def self.gate(data,groups,eligible)
      data.zip(groups).map do |(g,ids,extra,fees,missing,stops),group|
        keys = group.filter_map do |id,kind|
          next unless eligible.include?(kind) && ids.include?(id) && !missing.include?(id)
          [id,"review:outcome:" + id]
        end.to_h
        copy = Graph.new
        g.rows.each do |id,edges|
          copy.rows[keys.fetch(id,id)] = edges.map do |edge|
            keys.key?(edge.source) ? edge.with(source: keys.fetch(edge.source)) : edge
          end
        end
        keys.each { |id,key| copy.add(id,:outcome,source: key) }
        [copy,ids,extra,fees | keys.values,missing,stops]
      end
    end

    def self.trials(data,groups)
      pending = data.zip(groups).map do |(g,ids,extra,fees,missing,_),group|
        # Keep the existing proof whenever it is already free.
        group.except(*Minimum.new(g).close([]).to_a)
      end
      p pending.flat_map(&:values).tally
      cases = { comparison: [:comparison], predicate: [:predicate], calls: %i[comparison predicate conversion] }
      cases.transform_values { |kinds| PaidLimits.measure(gate(data,pending,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map { |root,_| Chain::OutcomeLimits.groups(root) }
  Chain::PaidLimits.report(data, Chain::OutcomeChecks.trials(data,groups), pairs.map(&:last))
end
