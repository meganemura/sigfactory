# frozen_string_literal: true

require "test_helper"
require "active_support"
require "active_support/core_ext/hash"
require "hegel"
require "sigfactory/refusals/shown_values"

# What the text shows of a value, held to what the same text gives when it
# runs.
class ShownValuesTest < Minitest::Test
  include Hegel::Syntax::Methods

  Shown = Sigfactory::ShownValues

  # What each `take(...)` of the text is given, in the order of the text.
  def shown(text)
    found = [] #: Array[Sigfactory::ShownValues::Shown]
    walk = lambda do |path|
      node = path.last
      if node.is_a?(Prism::CallNode) && node.name == :take
        found << Shown.of([*path, node.arguments, node.arguments.arguments.first]) { _1.name == :take }
      end
      node.compact_child_nodes.each { walk.(path + [_1]) }
    end
    walk.([Prism.parse(text).value])
    found
  end

  def keys(text) = shown(text).map { _1.keys.keys.sort }

  def names(text) = shown(text).map(&:names)

  def test_a_write_counts_only_where_its_value_reaches_the_read
    {
      "row = { a: 1 }\ntake(row)\nrow = { b: 1 }\ntake(row)" => [%w[a], %w[b]],
      "one { row = { a: 1 }; take(row) }\ntwo { row = { b: 1 }; take(row) }" => [%w[a], %w[b]],
      "one = -> { row = { a: 1 }; take(row) }\ntwo = -> { row = { b: 1 }; take(row) }" => [%w[a], %w[b]],
      "row = { a: 1 }\n[1].each { |_; row| row = { b: 1 }; take(row) }\ntake(row)" => [%w[b], %w[a]],
      "row = { a: 1 }\n[1].each { take(row); row = { b: 1 } }" => [%w[a b]],
      "row = { a: 1 }\nif text\n  row = { b: 1 }\n  take(row)\nelse\n  take(row)\nend\ntake(row)" => [%w[b], %w[a], %w[a b]],
      "if text\n  row = { a: 1 }\n  return take(row)\nend\nrow = { b: 1 } unless row\ntake(row)" => [%w[a], %w[b]],
      "row = { a: 1 }\nreturn if text\ntake(row)" => [%w[a]],
      "if text then row = { a: 1 } else raise \"none\" end\ntake(row)" => [%w[a]],
      "row = { a: 1 }\nbegin\n  row = { b: 1 }\n  work\nrescue\n  take(row)\nend\ntake(row)" => [%w[a b], %w[a b]],
      "row = { a: 1 }\nrow = { b: row[:a] }\ntake(row)" => [%w[b]],
      "row = { a: 1 }\nrow = row.merge(b: 1) if text\ntake(row)" => [%w[a b]],
      "row = { a: 1 }\nwhile text\n  take(row)\n  row = row.merge(b: 1)\nend" => [%w[a b]],
      "row = { a: 1 }\ndef show = take(row)" => [[]],
      "row, other = { a: 1 }, { b: 1 }\ntake(row)\ntake(other)" => [%w[a], %w[b]],
      "row, other = given\ntake(row)" => [[]],
      "take(row = { a: 1 })\nother = row = { b: 1 }\ntake(other)" => [%w[a], %w[b]]
    }.each { |text, expected| assert_equal expected, keys(text), text }
  end

  def test_a_change_adds_or_takes_what_it_names
    {
      "row = { a: 1, b: 1 }\nrow.delete(:b)\ntake(row)" => %w[a],
      "row = { a: 1, b: 1 }\nrow.delete(key)\ntake(row)" => [],
      "take({ a: 1, b: 1 }.except(:b))" => %w[a],
      "take({ a: 1, b: 1 }.slice(:b))" => %w[b],
      "take({ a: 1, b: 1 }.slice(*given))" => [],
      "take({ a: nil, b: 1 }.compact)" => %w[b],
      "row = { a: nil, b: 1 }\nrow.compact!\ntake(row)" => %w[b],
      "row = { a: 1 }\nrow.transform_values!(&:to_s)\ntake(row)" => %w[a],
      "row = { a: 1 }\nrow.transform_keys!(&:succ)\ntake(row)" => [],
      "row = { a: 1 }\nrow[:b] ||= 1\nrow.store(:c, 1)\nrow.update(d: 1)\nrow.merge!(e: 1)\ntake(row)" => %w[a b c d e],
      "row = {}\n%i[a b].each { |key| row[key] = 1 }\ntake(row)" => %w[a b],
      "rows = [{ a: 1 }]\nrows << { b: 1 }\nrows += [{ c: 1 }]\ntake(rows)" => %w[a b c],
      "row = { a: 1 } if text\nrow ||= { b: 1 }\ntake(row)" => %w[a b],
      "row = { a: 1 }\nrow ||= { b: 1 }\ntake(row)" => %w[a],
      "row = { a: 1 }\nrow.clear\ntake(row)" => [],
      "row = { a: 1 }\ntake(row)\nrow.clear" => %w[a],
      "take({ a: 1 } || { b: 1 })" => %w[a],
      "take(given || { b: 1 })" => %w[b],
      "take([1].map { |one| row = { a: one }; row })" => %w[a],
      "take(**{ a: 1 }, b: 1)" => %w[a b],
      "take(%w[a b].index_with { 1 })" => %w[a b],
      "take(\"customers.name\": 1, a: 1)" => %w[a]
    }.each { |text, expected| assert_equal [expected], keys(text), text }
  end

  def test_the_value_under_a_key_is_the_one_that_is_left
    {
      "take({ a: \"x\" }.merge(a: \"y\"))" => %w[y],
      "take({ a: \"x\" }.reverse_merge(a: \"y\"))" => %w[x],
      "take({ a: \"x\", **{ a: \"y\" } })" => %w[y],
      "row = { a: \"x\" }\nrow[:a] = \"y\"\ntake(row)" => %w[y],
      "row = { a: \"x\" }\nrow[:a] ||= \"y\"\ntake(row)" => %w[x],
      "row = { a: \"x\" }\nrow = { a: \"y\" } if text\ntake(row)" => %w[x y],
      "row = { a: \"X\" }\nrow.transform_values!(&:downcase)\ntake(row)" => [],
      "take({ a: \"X\" }.transform_values(&:downcase))" => [],
      "take({ a: \"X\".downcase })" => %w[x],
      "take({ a: %w[x y] })" => %w[x y],
      "take({ a: \"x\" }.merge({ a: \"y\" }) { |_, old, _| old })" => [],
      "row = { a: \"x\" }\nrow.update({ a: \"y\" }) { |_, old, _| old }\ntake(row)" => [],
      "row = { a: \"x\" }\nrow.merge!({ b: \"y\" }) { |_, old, _| old }\ntake(row)" => %w[x],
      "take({ a: text })" => []
    }.each { |text, expected| assert_equal [expected], shown(text).map { _1.keys.fetch("a").names }, text }
  end

  def test_the_names_a_text_spells
    {
      "take(\"PAID\".downcase)" => %w[paid],
      "state = \"PAID\"\nstate = state.downcase\ntake(state)" => %w[paid],
      "state = case text\nwhen 1 then \"a\"\nwhen 2 then :b\nelse \"c\"\nend\ntake(state)" => %w[a b c],
      "state = (work; \"a\") rescue \"b\"\ntake(state)" => %w[a b],
      "state = text && \"a\"\ntake(state)" => %w[a],
      "state ||= \"a\"\ntake(state)" => %w[a],
      "%w[a b].each { |state| take(state) }" => %w[a b],
      "%w[a b].each { take(_1) }" => %w[a b],
      "%w[a b].each { take(it) }" => %w[a b],
      "rows.each { |state| take(state) }" => [],
      "%w[a b].each { |state| state = \"c\"; take(state) }" => %w[c],
      "take(%w[A B].map(&:downcase))" => %w[a b],
      "take(%w[a b].first)" => %w[a],
      "take(%w[a b].sample)" => %w[a b],
      "take([\"a\", text])" => %w[a],
      "STATE = \"a\"\ntake(STATE)" => %w[a],
      "state = \"a\"\nstate << \"b\"\ntake(state)" => [],
      "take(\"a\".sub(\"a\", \"b\"))" => []
    }.each { |text, expected| assert_equal [expected], names(text), text }
  end

  def test_a_value_that_is_handed_on_may_change_where_the_text_does_not_show_it
    {
      "copy = row" => true, "work(row)" => true, "work({ of: row })" => true, "[row].each(&:clear)" => true, "@row = row" => true, "row.tap { _1.clear }" => true, "row.public_send(:clear)" => true,
      "row.merge!({}).delete(:a)" => true, "(row).delete(:a)" => true, "trim = -> { row.delete(:a) }" => true, "keep { row = { b: 1 } }" => true, "[1].lazy.map { row.delete(:a) }" => true, "yield row" => true,
      "row.size" => false, "work(row.size)" => false, "copy = row.dup" => false, "work(**row)" => false, "row.each { |name, value| work(name, value) }" => false, "work if row.key?(:a)" => false,
      "\"#{"\#{row}"}\"" => false, "[1].each { row }" => false, "work(row[:a])" => false, "row" => false, "take(row)" => false, "row.freeze" => false
    }.each { |step, expected| assert_equal expected, shown("row = { a: \"x\" }\n#{step}\ntake(row)").last.shared, step }
  end

  def test_what_a_value_holds_counts_where_it_is_handed_on
    {
      "row = { a: %w[x] }\nwork(row[:a])\ntake(row)" => true,
      "row = { a: %w[x] }\nrow[:a] << text\ntake(row)" => true,
      "row = { a: %w[x] }\nwork(row[:a].size)\ntake(row)" => false,
      "rows = [{ a: 1 }]\nrows.each { |row| row.delete(:a) }\ntake(rows)" => true,
      "rows = [{ a: 1 }]\nrows.first.delete(:a)\ntake(rows)" => true,
      "row = { a: 1 }\nrows = [row]\nrow.delete(:a)\ntake(rows)" => true,
      "row = { a: 1 }\nrows = [row.dup]\nrow.delete(:a)\ntake(rows)" => false,
      "rows = [{ a: 1 }]\nrows.each { |row| rows.first.delete(:a); take(row) }" => true,
      "row = { a: 1 }\ntake(row.merge(b: row.delete(:a)))" => true,
      "show = -> { take(row) }\nrow = { a: 1 }" => false,
      "row = { a: 1 }\nshow = -> { take(row) }\nrow = { b: 1 }" => true,
      "row = { a: 1 }\nshow = -> { row = { b: 1 }; take(row) }\nrow = { c: 1 }" => false,
      "state = \"x\"\nwork(state)\ntake(state)" => false,
      "state = \"x\".dup\nwork(state)\ntake(state)" => true,
      "ROW = { a: 1 }\ntake(ROW)" => true,
      "ROW = { a: 1 }.freeze\ntake(ROW)" => false,
      "work(row)\ntake(row)" => false
    }.each { |text, expected| assert_equal expected, shown(text).last.shared, text }
  end

  # Statements that change a Hash, and the ways that lead to them.
  STEPS = [
    "row = { a: \"r\" }", "row = { b: \"s\" }", "row = row.merge(c: \"t\")", "row = row.reverse_merge(c: \"u\", a: \"v\")", "row[:d] = \"w\"", "row[:d] ||= \"x\"", "row.delete(:a)",
    "row = other.dup", "other = { e: \"y\" }", "other = row.dup", "row, other = other.dup, row.dup", "row ||= { f: \"z\" }", "take(row, :line)", "take(row, :line)",
    "if text", "else", "[1, 2, 3].each do", "begin", "rescue Stop", "stop", "break", "end", "end"
  ].freeze

  # Steps that give the Hash another name, or run at another time than the
  # text says.
  OTHER_STEPS = [
    "copy = row", "copy = { of: row }", "other = row", "copy[:g] = \"k\"", "copy.delete(:a)", "copy.delete(:b)", "copy = row.merge(h: \"l\")", "change(row)", "row.tap { change(_1) }",
    "show = -> { take(row, :line) }", "show = -> { take(row, :line) }", "show.call", "show.call", "trim = -> { row.delete(:a) }", "trim = keep { row = { i: \"m\" } }", "trim.call", "trim.call", "take(copy, :line)",
    "take(row.merge(j: row.delete(:a)), :line)", "row &&= { k: \"n\" }", "for row in [{ l: \"o\" }] do", "end"
  ].freeze

  # The steps as a program: a step that has no place where it stands is left
  # out, and what is open at the end is closed.
  def program(steps)
    open = [] #: Array[String]
    lines = steps.filter_map do |step|
      case step
      when "if text", "begin", /\A\[/, /\Afor/ then open << step
      when "else" then open.last == "if text" ? open[-1] = "else" : next
      when "rescue Stop" then open.last == "begin" ? open[-1] = "rescue" : next
      when "end" then open.pop || next
      when "break" then next unless open.any?(/\A\[|\Afor/)

        next "break if text"
      end
      step
    end
    ["row = { a: \"p\" }", "other = { b: \"q\" }", "copy = {}", "show = trim = -> {}", *lines, *open.map { "end" }, "take(row, :line)"].each_with_index.map { |line, index| line.sub(":line", (index + 1).to_s) }.join("\n")
  end

  # Runs the text once, each `text` with the next bit.
  class Runner
    Stop = Class.new(StandardError)
    attr_reader :taken

    def initialize(bits, taken)
      @bits = bits
      @taken = taken
    end

    def text = (@bits.shift || false)
    def stop = (raise Stop if text)
    def take(row, line) = (@taken[line] ||= []) << row.transform_keys(&:to_s)

    def keep(&block) = block
    def change(row) = (row[:z] = row.delete(row.keys.first))

    # `text` in the program is the method above.
    def run(program)
      eval("Stop = ShownValuesTest::Runner::Stop unless defined?(Stop)\n#{program}", binding, "steps", 0) # rubocop:disable Security/Eval
    rescue Stop
      nil
    end
  end

  # In a loop and before a rescue, a way counts that no run may take: which
  # statement raises is not asked, nor how often a block runs.
  def test_the_keys_shown_are_the_keys_that_some_run_gives
    Hegel.test(test_cases: 400, seed: 11) do |tc|
      held_to_runs(tc.draw(arrays(sampled_from(STEPS), min_size: 1, max_size: 12))) { |one, at| refute one.shared, at }
    end
  end

  # A value that may have changed where the text does not show it says so.
  def test_a_value_that_other_code_may_have_changed_is_shared
    Hegel.test(test_cases: 400, seed: 12) do |tc|
      held_to_runs(tc.draw(arrays(sampled_from(STEPS + OTHER_STEPS), min_size: 1, max_size: 12)))
    end
  end

  def held_to_runs(steps)
    text = program(steps)
    taken = {} #: Hash[Integer, Array[Hash[String, String]]]
    (0...256).each { |bits| Runner.new(Array.new(8) { bits[_1] == 1 }, taken).run(text) }
    lines = text.lines.each_with_index.filter_map { |line, index| index + 1 if line.include?("take(") }
    lines.zip(shown(text)) do |line, one|
      rows = taken[line] || next
      yield one, "at #{line}:\n#{text}" if block_given?
      next if one.shared

      given = rows.flat_map(&:keys).uniq
      assert_empty given - one.keys.keys, "missed at #{line}:\n#{text}" if one.whole
      next if text.match?(/each|begin|^for/)

      assert_empty one.keys.keys - given, "too many at #{line}:\n#{text}"
      one.keys.each { |key, held| assert_empty held.names - rows.map { _1[key] }, "too many under #{key} at #{line}:\n#{text}" }
    end
  end
end
