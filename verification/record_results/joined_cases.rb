# frozen_string_literal: true

# A hash of the rule meets a literal of the same keys in one expression, so
# the checker prints the wider type alone and the record's text is gone. The
# hash changes there and is read under its first name. Each way to give the
# first name (GIVEN) with each way to join (JOINED). KIND=tuple holds the
# same for two values in a list.
TUPLE = ENV["KIND"] == "tuple"
NEW, OTHER, CHANGE, READ = TUPLE ? ["[1, \"a\"]", "[2, \"b\"]", "reverse!", "first"] : ["{ id: 1, name: \"a\" }", "{ id: 2, name: \"b\" }", "clear", "fetch(:id, nil)"]
READ_KEY = TUPLE ? ".first" : "[:id]"
GIVEN = {
  "a write" => ["got = row\n", ""],
  "a multiple write" => ["got, more = row, 1\n", ""],
  "a nested multiple write" => ["(got, more), _ = [row, 1], 2\n", ""],
  "a splat of a write" => ["got, *more = [row, 1]\n", ""],
  "a pattern" => ["row => got\n", ""],
  "a pattern in a list" => ["[row, 1] => [got, more]\n", ""],
  "a pattern in a hash" => ["{ a: row } => { a: got }\n", ""],
  "a case in" => ["case row\nin got then nil\nend\n", ""],
  "a for" => ["for got in [row] do end\n", ""],
  "a write in a condition" => ["return unless (got = row)\n", ""],
  "a write in a write" => ["also = got = row\n", ""],
  "a parameter" => ["", "(got = row)"],
  "a keyword" => ["", "(got: row)"],
  "a block" => ["[row].map do |got|\n", "", "\nend.first"],
  "a block, it" => ["[row].map do\ngot = it\n", "", "\nend.first"],
  "a block's own" => ["[1].map do |_, got = row|\n", "", "\nend.first"],
  "then" => ["row.then do |got|\n", "", "\nend"],
  "a lambda" => ["->(got) do\n", "", "\nend.(row)"]
}.freeze
JOINED = {
  "in a condition, a local" => "other = one == 1 ? got : #{OTHER}\nother.#{CHANGE}\n",
  "in an if, a local" => "if one == 1\n  other = got\nelse\n  other = #{OTHER}\nend\nother.#{CHANGE}\n",
  "in a condition" => "(one == 1 ? got : #{OTHER}).#{CHANGE}\n",
  "with or" => "(got || #{OTHER}).#{CHANGE}\n",
  "with or, a local" => "other = got || #{OTHER}\nother.#{CHANGE}\n",
  "a local of the wider type" => "other = #{OTHER}\nother = got\nother.#{CHANGE}\n",
  "an or write" => "other = nil\nother ||= got\nother ||= #{OTHER}\nother.#{CHANGE}\n",
  "a case" => "other = case one when 1 then got else #{OTHER} end\nother.#{CHANGE}\n",
  "a rescue" => "other = begin\n  got\nrescue StandardError\n  #{OTHER}\nend\nother.#{CHANGE}\n",
  "a list" => "[got, #{OTHER}].each(&:#{CHANGE})\n",
  "a list, first" => "[got, #{OTHER}].first.#{CHANGE}\n",
  "a passed one" => "spoil(one == 1 ? got : #{OTHER})\n",
  "a kept one" => "@kept = one == 1 ? got : #{OTHER}\n@kept.#{CHANGE}\n",
  "a multiple write" => "other, _ = (one == 1 ? got : #{OTHER}), 1\nother.#{CHANGE}\n",
  "a block that gives it" => "other = [1].map { one == 1 ? got : #{OTHER} }.first\nother.#{CHANGE}\n",
  "a method that gives it" => nil
}.freeze
pick = ENV["GIVEN"]&.split(",")&.map(&:to_i)
CASES = GIVEN.to_a.each_with_index.select { |_, i| pick.nil? || pick.include?(i) }.flat_map do |(given, (open, head, close)), _|
  JOINED.filter_map do |join, body|
    next unless body

    code = "#{open}#{body}got#{READ_KEY}#{close}"
    text = "class Q\n  def row = #{NEW}\n#{"  def spoil(all) = all.#{CHANGE}\n" if body.include?("spoil")}  def go#{head}\n    one = 1\n#{code.gsub(/^/, "    ")}\n  end\nend\n"
    ["#{given} | #{join}", text, "Q.new.go", "Q#go"]
  end
end.freeze
