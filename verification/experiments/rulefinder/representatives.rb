# frozen_string_literal: true

require_relative "query_space"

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
pools = policies.transform_values do |score|
  groups.values.map do |indices|
    costs = indices.to_h { |i| [i, score.call(cases[i])] }
    best = costs.values.min
    indices.select { |i| costs[i] == best }
  end
end

last = cases.map { QuerySpace.describe(_1, :last) }
reference = QuerySpace.infer(last.uniq)
pools.each do |policy, pool|
  tags = pool.map { |indices| last.values_at(*indices).uniq }
  outcomes = tags.first.product(*tags.drop(1))
  exact = outcomes.count { |sample| QuerySpace.infer(sample.uniq) == reference }
  selected = pool.map(&:first)
  detected = selected.count { |i| first[i] != last[i] }
  p policy: policy, exact: exact, assignments: outcomes.size,
    canonical_exact: QuerySpace.infer(last.values_at(*selected).uniq) == reference,
    differing: detected, max_filtered: selected.map { |i| cases[i][1].size }.max
  if %i[short_limit balanced].include?(policy)
    raise unless exact == outcomes.size && detected == 4
    raise unless last.values_at(*selected).tally == first.values_at(*selected).tally
    inputs = selected.map { |i| [first[i][0][0], cases[i][1], cases[i][2]] }
    closed = inputs.map { |typed, xs, n| [typed, xs.reverse, n] }.tally == inputs.tally
    p closed: closed
    raise unless closed == (policy == :balanced)
  end
  next unless policy == :shortest_filtered

  raise unless pool.flatten.all? { |i| cases[i][1].size <= 1 }
  raise unless exact == outcomes.size && detected.zero?
end
