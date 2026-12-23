# frozen_string_literal: true

# What a listed read gives from a tuple, beside what the checker says it
# gives: the index in every spelling, a count, a default, and a read of what
# another read gave. For bin/probe. `a` is [3, 1.5] and `pair` is [2, -1].
INDEX = {
  "one" => "a[1]", "last" => "a[-1]", "past" => "a[2]", "before" => "a[-3]", "binary" => "a[0b1]", "float" => "a[1.9]", "sum" => "a[1 - 1]", "count" => "a[1, 1]", "none" => "a[1, 0]", "range" => "a[1..]", "range to" => "a[..0]", "range back" => "a[-1..]",
  "branch" => "a[n ? 0 : 1]", "group" => "a[(n; 1)]", "splat" => "a[*[1]]", "splat of two" => "a[*[0, 1]]", "and" => "a[n && 1 || 0]", "local" => "i = 1\na[i]", "local counted" => "i = 0\ni += 1\na[i]", "local branch" => "i = n ? 0 : 1\na[i]", "size" => "a[a.size - 1]",
  "at" => "a.at(1)", "at back" => "a.at(-1)", "at past" => "a.at(5)", "at float" => "a.at(1.9)", "dig" => "a.dig(1)", "dig past" => "a.dig(5)", "dig in" => "[a].dig(0, 1)", "dig splat" => "a.dig(*[1])",
  "fetch" => "a.fetch(1)", "fetch back" => "a.fetch(-1)", "fetch default" => "a.fetch(5, :none)", "fetch default nil" => "a.fetch(5, nil)", "fetch block" => "a.fetch(5) { |i| i.to_s }", "fetch by branch" => "a.fetch(n ? 0 : 1)",
  "first one" => "a.first(1)", "first two" => "a.first(2).last", "first none" => "a.first(0).first", "last one" => "a.last(1)", "first splat" => "a.first(*[1])", "values_at" => "a.values_at(1, 0).first", "values_at past" => "a.values_at(5).first", "slice" => "a.slice(1)", "slice count" => "a.slice(1, 1)",
  "reverse" => "a.reverse.first", "rotate" => "a.rotate.first", "rotate index" => "a.rotate[0]", "sort" => "a.sort.first", "drop" => "a.drop(1).first", "take" => "a.take(0).first", "dup" => "a.dup.first", "clone" => "a.clone[1]", "plus" => "([:x] + a).first", "plus after" => "(a + [:x]).last", "times" => "(a * 2)[2]", "minus" => "(a - [3]).first", "and list" => "(a & [1.5]).first",
  "compact" => "a.compact.last", "select" => "a.select { _1 < 2 }.first", "reject" => "a.reject { _1 > 2 }.first", "partition" => "a.partition { _1 < 2 }.first.first", "min" => "a.min", "max" => "a.max", "minmax" => "a.minmax.first", "sum of" => "a.sum", "find" => "a.find { _1 < 2 }", "find none" => "a.find { _1 > 9 }",
  "each_slice" => "a.each_slice(1).to_a.last.first", "each_with_index" => "a.each_with_index.to_a.last.first", "zip" => "a.zip([:x]).first.last", "zip short" => "a.zip([:x]).last.last", "to_h" => "[a].to_h[3]", "to_set" => "a.to_set.first", "inject" => "a.inject { |x, y| y }", "inject by" => "a.inject(:+)", "flatten" => "[a].flatten.last", "transpose" => "[a].transpose.last.first", "uniq" => "a.uniq.last",
  "spread" => "x, y = a\ny", "spread more" => "x, y, z = a\nz", "spread rest" => "x, *y = a\ny.first", "spread last" => "*x, y = a\ny", "spread mid" => "x, *y, z = a\nz", "spread one" => "x, = a\nx", "spread rest one" => "*x = a\nx.last", "spread nested" => "(x, y), z = a, 1\ny",
  "block" => "[a].map { |x, y| y }.first", "block more" => "[a].map { |x, y, z| z }.first", "block rest" => "[a].map { |x, *y| y.first }.first", "block one" => "[a].map { |x, | x }.first", "block whole" => "[a].map { |x| x }.first.last", "block numbered" => "[a].map { _2 }.first", "block it" => "[a].map { it.last }.first", "block index" => "[a].each_with_index.map { |(x, y), i| y }.first", "block memo" => "[a].each_with_object([]) { |(x, y), m| m << y }.first", "block inject" => "[a].inject(0) { |m, (x, y)| y }", "lambda" => "->((x, y)) { y }.call(a)",
  "pattern" => "a => [x, y]\ny", "pattern rest" => "a => [*, y]\ny", "pattern find" => "a => [*, Float => y, *]\ny", "pattern case" => "case a\nin [Integer, y] then y\nend", "branch of two" => "(n ? a : pair).last", "or" => "(n && a || pair).first", "swapped" => "x, y = a\nx, y = y, x\nx",
}.freeze
CASES = INDEX.flat_map do |name, body|
  text = "class Q\n  def run(n)\n    a = 7.5.divmod(2)\n    pair = 5.divmod(-3)\n#{body.gsub(/^/, "    ")}\n  end\nend\n"
  [[name, text, "Q.new.run(true)", "Q#run"], *(body.include?("n ") ? [["#{name}, other way", text, "Q.new.run(nil)", "Q#run"]] : [])]
end.freeze
