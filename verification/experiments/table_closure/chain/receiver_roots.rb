# frozen_string_literal: true

require_relative "receiver_ceiling"

module Chain
  class ReceiverRoots < InnerContracts
    # For this upper-bound experiment a chain of ordinary sends costs
    # only the decision needed for its root. No value tags are propagated.
    def receiver_request(recv, key, name)
      depth = 0
      seen = Set.new
      loop do
        request = super(recv, key, name)
        return request + [depth] if request.first || request[3] || !seen.add?(recv)
        if substitute?(recv)
          recv = @values.fetch(recv)
        elsif recv.is_a?(Prism::CallNode) && recv.receiver && !recv.block &&
              !recv.safe_navigation? && !recv.attribute_write?
          recv = recv.receiver
          depth += 1
        else
          return request + [depth]
        end
      end
    end

    def self.limit(runs, depth)
      runs.map do |g, missing, ids, extra, demands|
        filtered = demands.transform_values do |calls|
          calls.map do |slot, name, kind, mode, hops|
            [depth && hops > depth ? nil : slot, name, kind, mode, hops]
          end
        end
        [g, missing, ids, extra, filtered]
      end
    end

    def self.report(runs)
      depths = runs.flat_map do |run|
        run.last.values.filter_map { |calls| calls.map(&:last).max if calls.all?(&:first) }
      end
      p depth: depths.tally
      [0, 1, 2, nil].each do |level|
        limited = limit(runs, level)
        f = ReceiverCeiling.frontier(limited)
        states = ReceiverCeiling.new(f.ways).ranges
        goal = (f.population * 2.0 / 5).round
        threshold = states.index { _1.gain >= goal }
        p depth_limit: level, base: f.baseline, individual: f.ways.size,
          followers: [2, 10, 42, 100, 393].map { |k| (states[k] || states.last).gain },
          minimum_for_goal: threshold, maximum: states.last.gain, cost: states.index(states.last)
      end
      ReceiverCeiling.report(runs)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::ReceiverRoots.report(ARGV.each_slice(2).map { Chain::ReceiverRoots.extract(*_1) })
end
