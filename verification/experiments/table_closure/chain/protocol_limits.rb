# frozen_string_literal: true

require_relative "eager_limits"

module Chain
  class ProtocolLimits
    def self.trials(data,groups)
      rows = {}
      { narrow: %i[single few], eager: %i[none single few many] }.each do |kind,kinds|
        active = data.zip(groups).map do |row,g|
          candidates = g.slice(*row.last.keys).select { |_,v| kinds.include?(v) }
          [*row.take(5),candidates.transform_values { :compatible }]
        end
        rows[kind] = PaidLimits.measure(active,:compatible)
        # Relax all barriers at each target. Charge just one check
        # even if the protocol uses several different messages.
        gated = active.map do |g,ids,extra,fees,missing,matches|
          copy = Graph.new
          copy.rows.merge!(g.rows)
          checks = fees.dup
          matches.each_key do |id|
            token = "review:protocol:" + id
            checks << token
            copy.add(token,:review,stop: :outside)
            copy.rows[id] = g.rows.fetch(id).reject(&:stop)
            copy.add(id,:gate,source: token)
          end
          [copy,ids,extra,checks,missing,{}]
        end
        rows[:"#{kind}_review"] = PaidLimits.measure(gated,nil)
      end
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map { Chain::EagerLimits.classify(*_1) }
  Chain::PaidLimits.report(data, Chain::ProtocolLimits.trials(data,groups), pairs.map(&:last))
end
