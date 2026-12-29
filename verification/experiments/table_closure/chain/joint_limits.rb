# frozen_string_literal: true

require_relative "paid_limits"

module Chain
  class JointLimits
    CORE = %i[no_visible_call parameter_shape local_binding receiver].freeze

    def self.trials(runs, data)
      [nil, *CORE].to_h do |omit|
        allowed = CORE - [omit]
        grouped = data.zip(runs).map do |row, (g,*)|
          targets = row.last.keys.select do |id|
            (g.rows.fetch(id).filter_map(&:stop) - allowed).empty?
          end
          [*row.take(5), targets.to_h { |id| [id,:joint] }]
        end
        [omit || :together, PaidLimits.measure(grouped, :joint)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::PathPrice.gather(*_1) }
  data = Chain::PaidLimits.prepare(runs)
  Chain::PaidLimits.report(data, Chain::JointLimits.trials(runs, data), pairs.map(&:last))
end
