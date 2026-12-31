# frozen_string_literal: true

# Nil is a possible element. An empty batch still creates a key.
batches = [[], ["pear"], [nil], ["apple", "pear"]]
events = %i[first second].product(batches)
cases = 0
empty_groups = 0
events.repeated_permutation(5) do |plan|
  table = {}
  plan.each do |key, items|
    if items.empty?
      table[key] ||= []
    elsif items.size == 1
      (table[key] ||= []) << items.first
    else
      (table[key] ||= []).concat(items)
    end
  end

  %i[first second].each do |key|
    selected = plan.select { |k, _| k == key }
    raise unless table.key?(key) == !selected.empty?
    next if selected.empty?

    expected = selected.flat_map(&:last)
    raise unless table.fetch(key) == expected

    empty_groups += 1 if expected.empty?
  end
  raise if table.size == 2 && table[:first].equal?(table[:second])

  cases += 1
end
puts "cases=#{cases} present_empty=#{empty_groups}"

# A truthy shared default skips insertion. Sharing a single array between
# keys also destroys per-key isolation even when both keys are present.
shared = []
table = Hash.new(shared)
(table[:first] ||= []) << "pear"
raise unless table.empty? && table[:second] == ["pear"]

table = {}
%i[first second].each { |key| table[key] ||= shared }
table[:first] << "apple"
raise unless table[:second].include?("apple")

# Use a fresh tuple for every event. Numerically equal integer and float
# components need distinct groups under ordinary Ruby hash equality.
tuple_cases = 0
events = [[1, []], [1, ["pear"]], [1.0, []], [1.0, [2]]]
events.repeated_permutation(5) do |plan|
  groups = {}
  plan.each { |id, batch| (groups[[:item, id]] ||= []).concat(batch) }
  [1, 1.0].each do |id|
    rows = plan.select { |other, _| other.eql?(id) }
    key = [:item, id]
    raise unless groups.key?(key) == !rows.empty?
    next if rows.empty?

    expected_type = id.is_a?(Integer) ? String : Integer
    raise unless groups.fetch(key) == rows.flat_map(&:last)
    raise unless groups.fetch(key).all? { |element| element.is_a?(expected_type) }
  end
  tuple_cases += 1
end
puts "tuple_cases=#{tuple_cases}"

identity = {}.compare_by_identity
2.times { (identity[[:item, 1]] ||= []) << "pear" }
raise unless identity.size == 2

# A skipped row creates no group. A short tuple can instead emit nil.
def by_section(rows)
  table = {}
  rows.each { |section, fruit| (table[section] ||= []) << fruit if section }
  table
end

raise unless by_section([[nil, "pear"], [0, "apple"], [0, "pear"]]) == { 0 => ["apple", "pear"] }
raise unless by_section([[:item]]) == { item: [nil] }
