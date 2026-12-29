# frozen_string_literal: true

require_relative "incoming_link"
require_relative "paid_limits"

module Chain
  class IncomingLimits < IncomingLink
    def self.reasons(root, project)
      load(root, project) do |scan, _, graph, *|
        groups = {}
        scan.incoming(graph) { |id, reason| groups[id] = reason }
        groups
      end
    end

    def self.split(data, reasons)
      data.zip(reasons).map do |row, groups|
        ids = row.last.select { |_,kind| kind == :no_visible_call }.keys
        raise "Different populations" unless ids.to_set == groups.keys.to_set
        [*row.take(5), groups]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidLimits.prepare(pairs.map { Chain::PathPrice.gather(*_1) })
  split = Chain::IncomingLimits.split(data, pairs.map { Chain::IncomingLimits.reasons(*_1) })
  Chain::PaidLimits.report(split, Chain::PaidLimits.trials(split), pairs.map(&:last))
end
