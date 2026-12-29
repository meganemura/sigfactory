# frozen_string_literal: true

require_relative "view_limits"

module Chain
  class CallerChecks
    def self.trials(incoming, per_definition: false)
      %i[ambiguous shape value linked all].to_h do |kind|
        rows = incoming.map do |row|
          groups = row.last.select { |_,v| kind == :all ? v != :absent : kind == v }
          [*row.take(5), groups.transform_values { :compatible }]
        end
        [kind, PaidLimits.measure(ViewLimits.paid(rows, per_definition: per_definition), nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidLimits.prepare(pairs.map { Chain::PaidFormal.gather(*_1) })
  incoming = Chain::IncomingLimits.split(data, pairs.map { Chain::IncomingLimits.reasons(*_1) })
  Chain::PaidLimits.report(incoming, Chain::CallerChecks.trials(incoming), pairs.map(&:last))
  Chain::PaidLimits.report(incoming, Chain::CallerChecks.trials(incoming, per_definition: true), pairs.map(&:last))
end
