# frozen_string_literal: true

require_relative "query_space"

module QueryPools
  cases = QuerySpace::CASES
  first = QuerySpace::WORLDS
  groups = first.each_index.group_by { |i| first[i] }
  groups.reject! { |(bits, _), _| !bits[1] && bits[3] }
  raise unless groups.size == 12
  policies = {
    enumeration: ->(_) { 0 },
    shortest_source: ->(input) { input.first.size },
    shortest_filtered: ->(input) { input[1].size },
    distinct_ends: ->(input) { xs = input[1]; [xs.first == xs.last ? 1 : 0, xs.size] },
    short_limit: lambda { |(_, xs, limit)|
      [xs.first == xs.last ? 1 : 0, xs.size, limit || 0]
    },
    balanced: lambda { |(_, xs, limit)|
      [limit == 0 || xs.first == xs.last ? 1 : 0, xs.size, limit || 0]
    },
    diverse: ->(input) { -input[1].uniq.size }
  }
  # Freeze all candidate pools and tie breaks before consulting last.
  POOLS = policies.transform_values do |score|
    groups.values.map do |indices|
      costs = indices.to_h { |i| [i, score.call(cases[i])] }
      best = costs.values.min
      indices.select { |i| costs[i] == best }
    end
  end
end
