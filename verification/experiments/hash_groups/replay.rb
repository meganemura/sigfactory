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
