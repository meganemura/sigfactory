# frozen_string_literal: true

# What ordinary callers do with a method that ends in a list literal, read
# with two types for its result: the list of today (`Array[Integer | String]`)
# and a tuple (`[Integer, String]`). Every caller runs in Ruby too.
#
#   bundle exec ruby verification/tuple_results/callers.rb [steep|scarp] [NAMES]
#
#   NEW     runs in Ruby, and only the tuple makes a line: a new false finding
#   GONE    runs in Ruby, and only the list makes a line: the tuple's gain
#   MISSED  raises in Ruby, and only the list makes a line
#   FOUND   raises in Ruby, and only the tuple makes a line
#   FEWER   runs in Ruby, and the tuple makes fewer lines
#   both, quiet: the two types say the same
require "tmpdir"
require "open3"

Row = Struct.new(:total)

# name => [the body, the type of today, the tuple]
RESULTS = {
  pair: ['[1, "a"]', "Array[Integer | String]", "[Integer, String]"],
  maybe: ['flag ? [1, "a"] : nil', "Array[Integer | String]?", "[Integer, String]?"],
  found: ['flag ? [Row.new(3), nil] : [nil, "none"]', "Array[Row | String | nil]", "([Row, nil] | [nil, String])"],
  empty: ['flag ? [1, "a"] : []', "Array[Integer | String]", "([Integer, String] | [])"],
  triple: ['[1, "a", :b]', "Array[Integer | String | Symbol]", "[Integer, String, Symbol]"],
  half: ['["a", nil]', "Array[String | nil]", "[String, nil]"],
  held: ['["a", flag ? 1 : nil]', "Array[String | Integer | nil]", "[String, Integer?]"],
  same: ["[1, 2]", "Array[Integer]", "[Integer, Integer]"],
  words: ['%w[a b c]', "Array[String]", "[String, String, String]"],
  pairs: ['[[1, "a"], [2, "b"]]', "Array[Array[Integer | String]]", "Array[[Integer, String]]"],
  told: ['flag ? [:ok, Row.new(3)] : [:error, "none"]', "Array[Symbol | Row | String]", "([Symbol, Row] | [Symbol, String])"],
  early: ['(return [nil, "none"] unless flag); [Row.new(3), nil]', "Array[Row | String | nil]", "([Row, nil] | [nil, String])"],
  saved: ["begin\n[Integer(\"3\"), nil]\nrescue ArgumentError => e\n[nil, e.message]\nend", "Array[Integer | String | nil]", "([Integer, nil] | [nil, String])"],
  nested_one: ['[[1, "a"], :b]', "Array[Array[Integer | String] | Symbol]", "[[Integer, String], Symbol]"],
  unknown: ['[anything, "a"]', "Array[untyped]", "[untyped, String]"],
  reply: ['[200, { "a" => "b" }, ["ok"]]', "Array[Integer | Hash[String, String] | Array[String]]", "[Integer, Hash[String, String], Array[String]]"]
}.freeze

CALLERS = {
  # Taking it apart.
  two_names: "count, word = pair\ncount.odd? && word.upcase",
  one_name: "_, word = pair\nword.upcase",
  three_of_two: "count, word, more = pair\nmore.nil? && word.upcase && count.odd?",
  rest: "count, *words = pair\ncount.odd? && words.first.upcase",
  rest_first: "*counts, word = pair\nword.upcase && counts.first.odd?",
  rest_sum: "first, *more = triple\n[first, more.size].sum",
  nested: "(count, word), other = pair, 3\ncount.odd? && word.upcase && other.odd?",
  in_block: "pairs.map { |count, word| [count.odd?, word.upcase] }",
  in_block_one: "pairs.map { |one| one.last.upcase }",
  in_block_index: "pairs.each_with_index { |(count, word), at| [count.odd?, word.upcase, at.odd?] }",
  in_then: "pair.then { |count, word| [count.odd?, word.upcase] }",
  first_last: "[pair.first.odd?, pair.last.upcase]",
  by_index: "[pair[0].odd?, pair[1].upcase]",
  by_minus: "pair[-1].upcase",
  by_minus_first: "pair[-2].odd?",
  by_number: "at = [0, 1].first\npair[at].to_s",
  by_fetch: "[pair.fetch(0).odd?, pair.fetch(1).upcase]",
  by_dig: "pair.dig(1).upcase",
  by_at: "pair.at(1).upcase",
  by_range: "pair[0, 1].first.odd?",
  by_first_n: "pair.first(1).map(&:to_s)",
  by_values_at: "pair.values_at(0, 1).map(&:to_s)",
  by_case: "case pair\nin [Integer => count, String => word] then count.odd? && word.upcase\nend",
  by_arrow: "pair => [count, word]\ncount.odd? && word.upcase",
  splat_call: "takes(*pair)",
  splat_list: "[*pair, 3].size",
  splat_last: "[*pair, :b].last.to_sym",
  # When it may be nil or another list.
  maybe_names: "count, word = maybe\ncount.odd? && word.upcase if count && word",
  maybe_or: "count, word = maybe || [2, \"b\"]\ncount.odd? && word.upcase",
  maybe_return: "got = maybe or return\ncount, word = got\ncount.odd? && word.upcase",
  maybe_safe: "maybe&.last&.upcase",
  found_if: "row, error = found\nif error\n  error.upcase\nelse\n  row.total\nend",
  found_unless: "row, error = found\nreturn error.upcase unless row\nrow.total",
  found_safe: "row, = found\nrow&.total",
  found_or: "row, error = found\nrow ? row.total : error",
  found_first: "found.first&.total",
  found_compact: "found.compact.size",
  empty_names: "count, word = empty\ncount.odd? && word.upcase if count",
  empty_any: "empty.any? ? empty.last.to_s : 3",
  empty_test: "got = empty\ngot.empty? ? 3 : got.first.odd?",
  either: "got = [1].any? ? pair : [2, \"b\"]\ncount, word = got\ncount.odd? && word.upcase",
  either_list: "got = [1].any? ? pair : [3].map(&:to_s)\ngot.size",
  # Reading it as a list.
  each_one: "pair.each { |one| one.to_s }",
  map_one: "pair.map(&:to_s).join",
  joined: "pair.join(\",\") + half.join",
  compacted: "half.compact.map(&:upcase)",
  compacted_first: "half.compact.first.upcase",
  compacted_held: "held.compact.map(&:to_s)",
  filtered: "half.filter_map { |one| one&.upcase }",
  selected: "half.reject(&:nil?).size",
  plus: "(pair + [nil]).size",
  plus_same: "(same + [3]).sum",
  times: "(same * 2).sum",
  sums: "same.sum + same.max + same.min",
  sorted: "same.sort.first.odd?",
  included: "[pair.include?(3), pair.include?(nil), same.include?(\"a\")]",
  at_word: "words.index(\"b\").odd?",
  counted: "pair.size + pair.count + pair.length",
  zipped: "words.zip(same).to_h",
  to_hash: "pairs.to_h.fetch(1).upcase",
  hash_new: "Hash[pairs].fetch(1).upcase",
  sorted_pairs: "pairs.sort_by(&:last).map(&:first).sum",
  max_pair: "pairs.max_by { |count, _| count }.last.upcase",
  sum_pairs: "pairs.sum(&:first)",
  grouped: "pairs.group_by(&:first).transform_values { |ones| ones.map(&:last) }",
  transposed: "pairs.transpose.first.to_a.size",
  flat: "pairs.flatten.size + pairs.flat_map { |one| one }.size",
  folded: "pairs.each_with_object({}) { |(count, word), kept| kept[count] = word }.size",
  injected: "same.inject { |one, two| one + two }",
  sliced: "words.each_slice(2).map(&:first)",
  equal: "pair == [1, \"a\"] && (pair <=> pair)",
  is_list: "pair.is_a?(Array) ? pair.first.odd? : pair",
  when_list: "got = pair\ncase got\nwhen Array then got.first.odd?\nelse got\nend",
  when_union: "got = [1].any? ? pair : \"b\"\ncase got\nwhen Array then got.first.odd?\nelse got.upcase\nend",
  array_of: "Array(pair).size + pair.to_a.size",
  handed_list: "lists(pair) + lists(same)",
  handed_words: "joins(words)",
  frozen: "pair.freeze.last.upcase",
  copied: "pair.dup.last.upcase",
  reversed: "pair.reverse.first.to_s",
  reply_parts: "status, headers, body = reply\nstatus.odd? || headers.fetch(\"a\") + body.first",
  reply_index: "reply[2].first",
  # More ways to take it apart, and the methods of a tuple with arguments.
  words_first_n: "words.first(2).map(&:upcase)",
  words_last_n: "words.last(2).map(&:upcase)",
  same_first_n: "same.first(1).sum",
  fetch_default: "pair.fetch(0, 3).to_s",
  fetch_default_far: "words.fetch(5, \"d\").upcase",
  fetch_block: "words.fetch(5) { \"d\" }.upcase",
  fetch_number: "at = [0].first\nwords.fetch(at).upcase",
  index_two: "words[0, 2].to_a.map(&:upcase)",
  index_range: "words[1..].to_a.map(&:upcase)",
  index_far: "words[7].nil?",
  first_block_free: "words.first.upcase + words.last.upcase",
  told_if: "status, value = told\nstatus == :ok ? value.to_s : value.to_s",
  early_if: "row, error = early\nerror ? error.upcase : row&.total",
  saved_if: "count, error = saved\nreturn error.upcase if error\ncount&.odd?",
  nested_result: "(count, word), kind = nested_one\ncount.odd? && word.upcase && kind.to_proc",
  unknown_parts: "one, word = unknown\none.whatever\nword.upcase",
  ivar_targets: "@count, @word = pair\n@word.to_s",
  attr_targets: "self.count, self.word = pair\nword.to_s",
  hash_targets: "kept = {}\nkept[:a], kept[:b] = pair\nkept.size",
  nil_first: "count = word = nil\ncount, word = pair\ncount.to_s + word.to_s",
  zero_first: "count = 0\ncount, _ = pair\ncount.odd?",
  in_loop: "count = 0\n2.times { count, _ = pair }\ncount.odd?",
  or_write: "word = nil\nword ||= pair.last\nword.upcase",
  yields: "each_pair_of { |count, word| [count.odd?, word.upcase] }",
  formats: "format(\"%d %s\", *pair)",
  stores: "kept = {}\nkept.store(*pair)\nkept.size",
  one_to_hash: "[pair].to_h.fetch(1).upcase",
  made: "Row.new(*[pair.first]).total",
  mapped_calls: "[1, 2].map { pair }.map { |count, word| [count.odd?, word.upcase] }",
  mapped_to_hash: "[1, 2].map { |one| [one, pair.last] }.to_h.fetch(1).upcase",
  indexed: "pair.each_with_index.map { |one, at| [one.to_s, at.odd?] }",
  taken: "pair.take(1).size + pair.drop(1).size + pair.rotate.size + pair.uniq.size",
  minus: "[(pair - [1]).size, (pair & [1]).size, (pair | [nil]).size]",
  minus_other: "(pair - [:b]).size",
  sorted_by: "pair.sort_by(&:to_s).size + pair.min_by(&:to_s).to_s.size",
  parted: "pair.partition { |one| one.is_a?(Integer) }.first.size",
  cycled: "words.cycle.first(4).size + words.each_cons(2).to_a.size",
  assigned_twice: "got = other = pair\n[got.first.odd?, other.last.upcase]",
  when_value: "case pair\nwhen [1, \"a\"] then 1\nend",
  through_nil: "pair&.first&.odd?",
  handed_first_n: "firsts(words)",
  # Changing it.
  pushed: "got = pair\ngot << 3\ngot.size",
  pushed_other: "got = pair\ngot << :b\ngot.size",
  pushed_last: "got = pair\ngot << 3\ngot.last.odd?",
  pushed_last_wrong: "got = pair\ngot << 3\ngot.last.upcase",
  pushed_chain: "pair.push(3).last.odd?",
  pushed_chain_wrong: "pair.push(3).last.upcase",
  shifted: "got = pair\ngot.shift.to_s\ngot.first.upcase",
  shifted_wrong: "got = pair\ngot.shift.to_s\ngot.first.odd?",
  shifted_self: "got = pair\ngot.shift.odd?",
  popped: "got = pair\ngot.pop.upcase",
  unshifted: "got = pair\ngot.unshift(\"b\").first.upcase",
  unshifted_wrong: "got = pair\ngot.unshift(\"b\").first.odd?",
  set_same: "got = pair\ngot[0] += 1\ngot[0].odd?",
  set_other: "got = pair\ngot[0] = \"b\"\ngot[0].upcase",
  set_other_wrong: "got = pair\ngot[0] = \"b\"\ngot[0].odd?",
  set_far: "got = pair\ngot[2] = 3\ngot[2].odd?",
  reversed_in_place: "got = pair\ngot.reverse!\ngot.first.upcase",
  reversed_in_place_wrong: "got = pair\ngot.reverse!\ngot.first.odd?",
  mapped_in_place: "got = pair\ngot.map!(&:to_s)\ngot.first.upcase",
  words_grown: "got = words\ngot << \"d\"\ngot.last.upcase",
  words_shift: "got = words\ngot.shift.upcase + got.first.upcase",
  words_loop: "got = words\nwhile (one = got.shift) do one.upcase end",
  words_third: "got = words\ngot << \"d\"\ngot[3].upcase",
  words_set: "got = words\ngot[3] = \"d\"\ngot.size",
  same_concat: "got = same\ngot.concat([3])\ngot[2].odd?",
  kept: "@kept = pair\n@kept << 3\n@kept.last.to_s",
  kept_in_hash: "kept = { a: pair }\nkept[:a] = [2, \"b\"]\nkept[:a].last.upcase",
  kept_in_list: "kept = [pair]\nkept << [2, \"b\"]\nkept.map { |count, word| [count.odd?, word.upcase] }",
  kept_in_list_other: "kept = [pair]\nkept << [2, \"b\", 3]\nkept.map(&:size)",
  rewritten: "got = pair\ngot = [2, \"b\"]\ngot.last.to_s",
  rewritten_longer: "got = pair\ngot = got + [3]\ngot.size",
  rewritten_plus: "got = pair\ngot += [3]\ngot.size",
  rewritten_words: "got = words\ngot += [\"d\"]\ngot.size",
  rewritten_words_if: "got = words\ngot = got.reject { |one| one == \"a\" } if got.any?\ngot.size",
  rewritten_in_block: "got = words\n[1].each { got = got.drop(1) }\ngot.size",
  grown_elsewhere: "got = pair\ngrows(got)\ngot.last.odd?",
  grown_elsewhere_wrong: "got = pair\ngrows(got)\ngot.last.upcase",
  grown_in_block_wrong: "got = pairs\ngot.each { |one| one.unshift(\"z\") }\ngot.first.first.odd?",
  tapped_wrong: "pair.tap(&:reverse!).first.odd?",
  cleared_wrong: "got = pair\ngot.clear\ngot.first.odd?",
  deleted_wrong: "got = pair\ngot.delete(1)\ngot.first.odd?",
  sorted_wrong: "got = held\ngot.sort_by!(&:to_s)\ngot.first.upcase",
  aliased_wrong: "got = pair\nother = got\nother.rotate!\ngot.first.odd?",
  held_in_hash_wrong: "kept = { a: pair }\nkept[:a].rotate!\nkept[:a].first.odd?",
  returned_wrong: "turned.first.odd?",
  yielded_wrong: "got = pair\n[got].each(&:rotate!)\ngot.first.odd?",
  memo_default: "got = words\ngot = [] if got.size > 5\ngot.size"
}.freeze

checker = ARGV.first || "steep"
names = ARGV.drop(1).map(&:to_sym)
cases = names.empty? ? CALLERS : CALLERS.slice(*names)

# Each caller in Ruby.
subject = Object.new
SUPPORT = <<~RUBY
  def takes(count, word) = count.odd? && word.upcase
  def lists(list) = list.size
  def joins(words) = words.join
  def firsts(words) = words.first(2)
  def grows(list) = list << 3
  def turned = pair.tap { |one| one.reverse! }
  def anything = Class.new { def whatever = 1 }.new
  def each_pair_of = yield(pair)
  attr_accessor :count, :word
RUBY
results = RESULTS.map { |name, (body, _, _)| "def #{name}(flag = true) = #{body}\n" }.join
subject.singleton_class.class_eval(results + SUPPORT)
ran = cases.to_h do |name, body|
  subject.instance_eval("def run_it\n#{body}\nend")
  subject.run_it
  [name, "ok"]
rescue StandardError => e
  [name, "#{e.class}: #{e.message.lines.first.strip[0, 70]}"]
end

# The lines of a checker with each of the two types.
said = [1, 2].map do |which|
  Thread.new do
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/lib")
      Dir.mkdir("#{dir}/sig")
      File.write("#{dir}/Steepfile", "target(:lib) { check \"lib\"; signature \"sig\" }\n")
      text = +"class Callers\n#{results}#{SUPPORT}"
      place = {}
      cases.each do |name, body|
        from = text.lines.size + 1
        text << "def run_#{name}\n#{body}\nend\n"
        (from..text.lines.size).each { place[_1] = name }
      end
      File.write("#{dir}/lib/callers.rb", "#{text}end\n")
      File.write("#{dir}/sig/callers.rbs", <<~RBS)
        class Row
          attr_reader total: Integer
          def initialize: (Integer) -> void
        end
        class Callers
          @kept: untyped
        #{RESULTS.map { |name, types| "  def #{name}: (?bool flag) -> #{types[which]}" }.join("\n")}
          def takes: (Integer, String) -> untyped
          def lists: (Array[Integer | String]) -> Integer
          def joins: (Array[String]) -> String
          def firsts: (#{RESULTS.dig(:words, which)}) -> untyped
          def grows: (untyped) -> untyped
          def turned: () -> #{RESULTS.dig(:pair, which)}
          def anything: () -> untyped
          def each_pair_of: () { (#{RESULTS.dig(:pair, which)}) -> untyped } -> untyped
          attr_accessor count: Integer?
          attr_accessor word: String?
          @count: Integer?
          @word: String?
        #{cases.keys.map { "  def run_#{_1}: () -> untyped" }.join("\n")}
        end
      RBS
      log, = Open3.capture2e(checker, "check", chdir: dir)
      found = log.scan(%r{^lib/callers\.rb:(\d+:\d+): \[\w+\] (.*)$})
      abort log.lines.first(20).join if found.empty? && !log.match?(/No type error|no diagnostics/i)
      found.group_by { |at, _| place[at.to_i] }
    end
  end
end.map(&:value)

tally = Hash.new(0)
cases.each_key do |name|
  list, tuple = said.map { _1.fetch(name, []) }
  runs = ran[name] == "ok"
  fresh = tuple.reject { |at, _| list.any? { |other, _| other == at } }
  verdict = if !runs then { [true, true] => "both", [false, false] => "quiet", [true, false] => "MISSED", [false, true] => "FOUND" }[[list.any?, tuple.any?]]
            elsif fresh.any? then "NEW"
            elsif tuple.size < list.size then tuple.none? ? "GONE" : "FEWER"
            else tuple.any? ? "both" : "quiet"
            end
  tally[verdict] += 1
  shown = (fresh.any? ? fresh : tuple.any? ? tuple : list).map(&:last)
  puts "#{verdict.ljust(7)} #{name.to_s.ljust(24)} #{runs ? "" : "[#{ran[name]}] "}#{shown.first.to_s[0, 150]}"
end
puts "said without a caller: #{said.map { _1[nil] }.compact.flatten.first(3)}" if said.any? { _1.key?(nil) }
puts tally.sort.map { |verdict, count| "#{verdict} #{count}" }.join(", ")
