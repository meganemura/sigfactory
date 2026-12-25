# frozen_string_literal: true

# Ways one statement writes several names, and ways a block takes one value apart. One plain project a form; bin/probe holds the type to Ruby's value.
CASES = [] # rubocop:disable Style/MutableConstant
number = 0
# A body of a class, what runs, and the row to read.
form = lambda do |name, body, run, target|
  number += 1
  klass = "St#{number}"
  CASES << [name, "class #{klass}\n#{body.gsub(/^(?=.)/, "  ")}\nend\n", run.gsub("NEW", "#{klass}.new"), "#{klass}#{target}"]
end

# What reads the first of a pair.
ONE = {
  "|(k),|" => "[[[1, nil], 2]].map { |(k),| k }", "|((k))|" => "[[[1, nil], 2]].map { |((k))| k }", "|(k, *)|" => "[[1, nil]].map { |(k, *)| k }",
  "|(*k)|" => "[[1, nil]].map { |(*k)| k }", "|(*, k)|" => "[[1, \"a\"]].map { |(*, k)| k }", "|(a, b)|" => "[[1, \"a\"]].map { |(a, b)| b }", "|(k), z = 1|" => "[[[1, nil], 2]].map { |(k), z = 1| k }",
  "|(k), z:|" => "[[1, nil]].map { |(k), z: 1| k }", "|(k), &b|" => "[[1, nil]].map { |(k), &b| k }", "|((a, b))|" => "[[[1, \"a\"], nil]].map { |((a, b))| b }",
  "|(a, b)| with an index" => "[[1, \"a\"]].each_with_index.map { |(a, b)| b }", "|(a, b)| of two values" => "two { |(a, b)| return b }", "|(k)| of two values" => "two { |(k)| return k }",
  "|(a, b), i|" => "[[1, \"a\"]].each_with_index.map { |(a, b), i| b }", "a lambda" => "->((k)) { k }.call([1, nil])", "a lambda by lambda" => "lambda { |(k)| k }.call([1, nil])", "a proc" => "proc { |(k)| k }.call([1, nil])",
  "a lambda handed on" => "[[1, nil]].map(&->((k)) { k })", "do and end" => "[[1, nil]].map do |(k)|\n    k\n  end", "a comment between" => "[[1, nil]].map { | # one\n    (k)| k }", "a comment within" => "[[1, nil]].map { |( # one, two\n    k)| k }",
  "in a hash" => "{ a: 1 }.map { |(k)| k }", "in a find" => "[[1, nil]].find { |(k)| k == 1 }", "in a sort" => "[[2, nil], [1, nil]].min_by { |(k)| k }", "in a sum" => "[[1, nil]].sum { |(k)| k }", "in a to_h" => "[[:a, nil]].to_h { |(k)| [k, 1] }",
  "in a group" => "[[:a, nil]].group_by { |(k)| k }", "in a filter_map" => "[[1, nil]].filter_map { |(k)| k }", "in a then" => "[1, nil].then { |(k)| k }", "in an inject" => "[[1, nil]].inject([[2]]) { |(m), (k)| k }"
}.freeze
ONE.each { |name, code| form.(name, "def go\n  #{code}\nend\ndef two = yield([1, \"a\"], 2)", "NEW.go", "#go") }
{ "for (k)" => "for (k,) in [[1, nil]] do nil end\n  k", "for k," => "for k, in [[1, nil]] do nil end\n  k", "(k,) = " => "(k,) = [1, nil]\n  k", "(k,), z = " => "(k,), z = [1, nil], 2\n  k", "k, = " => "k, = [1, nil]\n  k",
  "a def of a pair" => "first([1, nil])" }.each { |name, code| form.(name, "def go\n  #{code}\nend\nprivate def first((k)) = k", "NEW.go", "#go") }

# What stores the list: @xs is read after `add` changed it.
STORED = {
  "a chain" => "@all = (@xs, @n = [1], 2)", "a value by a condition" => "@xs, @n = @m ? [[2], 1] : [[1], 2]", "a splat value" => "@xs, @n = *[[1], 2]",
  "in a modifier" => "(@xs, @n = [1], 2) unless @xs", "in a begin" => "@xs, @n = begin\n    [[1], 2]\n  end", "beside a call target" => "self.n, @xs = 2, [1]", "beside an index target" => "@h = {}\n  @h[:a], @xs = 2, [1]",
  "in a block" => "1.times { @xs, @n = [1], 2 }", "in a for" => "for @n, @xs in [[1, [1]]] do nil end", "by a block's parameters" => "[[1, [1]]].each { |n, xs| @xs = xs }", "by a pattern" => "[1, [1]] => [n, xs]\n  @xs = xs",
  "a local before" => "xs, n = [1], 2\n  @xs, @n = xs, n", "a local's pair" => "pair = [[1], 2]\n  @xs, @n = pair", "a hash's values" => "@xs, @n = { a: [1], b: [2] }.values_at(:a, :b)", "a rest of a rest" => "(@n, *@xs), @m = [0, 1], 2",
  "with ||" => "@xs, @n = @xs || [1], 2", "deep" => "((@xs, @a), @b), @c = [[[1], 2], 3], 4", "a rescue" => "@xs, @n = (raise rescue [1]), 2"
}.freeze
STORED.each do |name, code|
  body = "attr_writer :n\ndef initialize\n  #{code}\nend\ndef add(x) = @xs << x\ndef xs = @xs"
  form.("stored: #{name}", body, "b = NEW; b.add(\"a\"); b.xs", "#xs")
end

# What reaches the list by another name: @xs is stored plainly.
REACHED = {
  "a local" => "xs, n = @xs, 1\n  xs << x", "the second local" => "n, xs = 1, @xs\n  xs << x", "a local alone" => "xs, = [@xs]\n  xs << x", "a nested local" => "(xs, n), m = [@xs, 1], 2\n  xs << x", "a rest" => "n, *all = 1, @xs\n  all.first << x",
  "a method's pair" => "xs, n = pair\n  xs << x", "a block's pair" => "[[@xs, 1]].each { |xs, n| xs << x }", "a block's pair in parentheses" => "[[@xs, 1]].each { |(xs, n)| xs << x }", "one in parentheses" => "[[@xs, 1]].each { |(xs)| xs << x }",
  "an index target" => "h = {}\n  h[:a], n = @xs, 1\n  h[:a] << x", "a writer target" => "self.ys, n = @xs, 1\n  ys << x", "another variable" => "@ys, n = @xs, 1\n  @ys << x", "a swap" => "@zs = []\n  @xs, @zs = @zs, @xs\n  @zs << x\n  @xs, @zs = @zs, @xs",
  "a for" => "for xs, n in [[@xs, 1]] do xs << x end", "a pattern" => "[@xs, 1] => [xs, n]\n  xs << x", "a splat value" => "xs, n = *[@xs, 1]\n  xs << x", "a condition" => "xs, n = x ? [@xs, 1] : [[], 2]\n  xs << x", "a chain" => "all = xs, n = @xs, 1\n  all.first << x",
  "a local twice" => "xs, n = @xs, 1\n  ys, m = xs, 2\n  ys << x", "a block's local" => "1.times { xs, n = @xs, 1; xs << x }", "handed on" => "xs, n = @xs, 1\n  push(xs, x)", "a global" => "$st, n = @xs, 1\n  $st << x", "a class variable" => "@@st, n = @xs, 1\n  @@st << x"
}.freeze
REACHED.each do |name, code|
  body = "attr_accessor :ys\ndef initialize = @xs = [1]\ndef pair = [@xs, 1]\ndef push(list, x) = list << x\ndef add(x)\n  #{code}\n  nil\nend\ndef xs = @xs"
  form.("reached: #{name}", body, "b = NEW; b.add(\"a\"); b.xs", "#xs")
end

# A local whose type the checker reads wrongly, carried to a target on another line.
CARRIED = {
  "an index target" => "h = {}\n  n,\n    h[:a] = 1, y\n  @four = h[:a]", "a writer target" => "n,\n    self.ys = 1, y\n  @four = @ys", "a nested target" => "n, (m,\n    @four) = 1, [2, y]", "a rest target" => "n,\n    *@four = 1, y",
  "a value below" => "@four, n =\n    y, 1", "a value over lines" => "@four, n = [\n    y, 1\n  ]", "a target's receiver" => "n,\n    keep(y).ys = 1, 2", "an array's element" => "n,\n    @four = 1, [y]", "a for" => "for n,\n    @four in [[1, y]] do nil end", "a rescue" => "@four, n = (y || raise), 1"
}.freeze
CARRIED.each do |name, code|
  body = "attr_accessor :ys\ndef held = @four\ndef keep(value)\n  @four = value\n  self\nend\ndef go(list)\n  y = nil\n  list.each { |i| y = i }\n  #{code}\n  nil\nend"
  form.("carried: #{name}", body, "b = NEW; b.go([1]); b.held", "#held")
end
CASES.freeze
