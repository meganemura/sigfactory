# frozen_string_literal: true

values = [nil, false, true, 0, "pear", [], {}]
missing = Object.new
cases = skipped = absent = wrote_falsey = 0
[missing, *values].product(values, values) do |slot, fallback, rhs|
  basket = Hash.new(fallback)
  basket[:fruit] = slot unless slot.equal?(missing)
  evaluations = 0
  result = (basket[:fruit] ||= begin
    evaluations += 1
    rhs
  end)

  previous = slot.equal?(missing) ? fallback : slot
  expected = previous ? previous : rhs
  raise unless evaluations == (previous ? 0 : 1) && result.equal?(expected)

  present = !slot.equal?(missing) || !fallback
  raise unless basket.key?(:fruit) == present
  raise if present && !basket.fetch(:fruit).equal?(result)

  cases += 1
  skipped += 1 if evaluations.zero?
  absent += 1 unless present
  wrote_falsey += 1 if evaluations == 1 && !result
end

# The default object is shared by missing keys, even after mutation.
shared = Hash.new([])
(shared[:fruit] ||= []) << "pear"
raise unless shared.empty? && shared[:other] == ["pear"]

# A default proc can write an object different from the one it returns.
custom = Hash.new { |hash, key| hash[key] = ["plum"]; ["apple"] }
result = (custom[:fruit] ||= [])
raise unless result == ["apple"] && custom.fetch(:fruit) == ["plum"]

puts "cases=#{cases} skipped=#{skipped} absent=#{absent} wrote_falsey=#{wrote_falsey}"
