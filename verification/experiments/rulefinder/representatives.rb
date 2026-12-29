# frozen_string_literal: true

require_relative "pools"

cases = QuerySpace::CASES
first = QuerySpace::WORLDS
pools = QueryPools::POOLS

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
