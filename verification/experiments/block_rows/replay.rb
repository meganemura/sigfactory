# frozen_string_literal: true

values = [nil, false, true, "pear", 0]
cases = short = explicit_nil = 0
(0..5).each do |length|
  values.repeated_permutation(length) do |row|
    required = [row].map { |a, b, c, d| [a, b, c, d] }.first
    calls = []
    optional = [row].map do |a, b, c = (calls << 2; :fruit), d = (calls << 3; :section)|
      [a, b, c, d]
    end.first
    raise unless required == 4.times.map { |i| row.fetch(i, nil) }
    raise unless optional == [row[0], row[1], row.fetch(2, :fruit), row.fetch(3, :section)]
    raise unless calls == [2, 3].select { |i| i >= length }

    cases += 1
    short += 1 if length < 4
    explicit_nil += 1 if length >= 4 && row[3].nil?
  end
end
puts "rows=#{cases} short=#{short} explicit_nil_at_four=#{explicit_nil}"

# These operations yield different input shapes.
row = ["pear", 1]
raise unless [row].map { |a| a } == [row]
raise unless [row].each_with_index.map { |a, b| [a, b] } == [[row, 0]]
raise unless { fruit: 1 }.map { |a, b| [a, b] } == [[:fruit, 1]]

class Item
  def to_ary = ["pear", 1]
end

raise unless [Item.new].map { |a, b| [a, b] } == [row]

# A stable outer binding does not ensure the width of each nested row.
rows = [["fruit", "pear"]]
rows.dup.first.dup.pop
raise unless rows.map { |_, value| value } == ["pear"]

rows.dup.first.pop
raise unless rows.map { |_, value| value } == [nil]
raise unless rows.map { |_, value = :missing| value } == [:missing]
