# frozen_string_literal: true

# What TextEnds gives for a def whose ways out are all literals. Each text of
# the first table runs as written, and its value is of the type.
require "test_helper"
require "hegel"
require "sigfactory/ends/text_ends"

class TextEndsTest < Minitest::Test
  include Hegel::Syntax::Methods

  def type(body, given = "a = nil", defined = Set.new) = Sigfactory::TextEnds.of("def probe(#{given})\n  #{body}\nend\n", defined)[1]

  SETTLED = {
    '"a"' => "::String", '"a#{a}"' => "::String", "<<~TEXT\n    a \#{a}\n  TEXT" => "::String", ":a" => "::Symbol", "1" => "::Integer", "1.5" => "::Float", "/a/" => "::Regexp", "true" => "bool",
    "[a, 1]" => "::Array[untyped]", "{ a: a }" => "::Hash[untyped, untyped]", "[1].each { |x| x }\n  [2]" => "::Array[untyped]",
    "return false if a\n  true" => "bool", '"a" if a' => "::String | nil", "a ? 1 : \"b\"" => "::Integer | ::String", "unless a\n    [1]\n  end" => "::Array[untyped] | nil",
    "return 1, 2 if a\n  [3]" => "::Array[untyped]", "return if a\n  :b" => "::Symbol | nil", "return *a if a\n  []" => "::Array[untyped]", "raise \"a\" if a\n  1" => "::Integer", 
    "case a\n  when 1 then \"b\"\n  else :c\n  end" => "::String | ::Symbol", "case a\n  when 1 then 2\n  end" => "::Integer | nil", "case a\n  in nil then 2\n  end" => "::Integer",
    "Integer(a)\n  1\nrescue TypeError\n  \"b\"" => "::Integer | ::String", "Integer(a)\nrescue TypeError\n  1\nelse\n  :b" => "::Symbol | ::Integer", "1\nensure\n  2" => "::Integer",
    "(raise rescue 1)\n  2" => "::Integer", "@b = \"a\"" => "::String", "b = {}\n  b[:c] = \"d\"" => "::String", "return 1 if a\n  while a do end" => "::Integer | nil",
    "b = []\n  3.times { b << _1 }\n  b" => "::Array[untyped]", "b = +\"\" && \"\"\n  \"c\"" => "::String", "b = \"a\"\n  b += \"c\"\n  b" => "::String", "b = c = {}\n  c[1] = 2\n  c" => "::Hash[untyped, untyped]",
    "b = [1]\n  b += [2] if a\n  b |= [3]\n  b" => "::Array[untyped]", "b = 1\n  b = 2 if a\n  return b if a\n  b" => "::Integer", "b = []\n  [1].each { |x| return b if x == 1 }\n  b" => "::Array[untyped]",
    "def other = 1" => nil, "b = 1\n  def self.other = (b = :c)\n  b" => "::Integer", "send(:itself)\n  1" => "::Integer", "-> { return :late }\n  1" => "::Integer"
  }.freeze

  def test_the_type_of_the_ways_out
    SETTLED.each { |body, type| type ? assert_equal(type, type(body), body) : assert_nil(type(body), body) }
  end

  UNSETTLED = [
    "a", "a.to_s", "\"a\" + a", "nil", "", "raise a", "return 1 if a\n  raise a", "return a if a\n  1", "a || 1", "super", "yield", "a&.b = 1", "a if a", "b = 1\n  b = a if a\n  b", "b = 1 if a\n  b", "b = 1\n  b = \"c\" if a\n  b",
    "b = 1\n  b += 1.5\n  b", "b = \"c\"\n  b *= a\n  b += a\n  b, c = a\n  b", "b = []\n  [1].each { |b| return b }\n  b", "b = []\n  begin\n    a\n  rescue => b\n  end\n  b", "a = [] if a.nil?\n  a",
    "a.b\n  b = []\n  b\nrescue\n  b", "eval(\"return 1\")\n  :b", "binding.local_variable_set(:b, 1)\n  :b", "send(a, \"return 1\")\n  :b", "public_send(:binding)\n  :b", "lambda { return 1 }\n  :b",
    "b = 1\n  def (b = a).label = 1\n  b", "def (return a).label = 1\n  1", "b = 1\n  class << (b = a); end\n  b", "def (binding.local_variable_set(:b, 1)).label = 1\n  :b",
    "while a do break 1 end", "b = b\n  b", "case a\n  when 1 then a\n  else 1\n  end", "1\nensure\n  return a", "return b if a\n  b = 1\n  b", "a and 1", "!a", "1..2", "b = 1\n  a => b\n  b"
  ].freeze

  def test_a_way_out_that_the_text_does_not_settle
    UNSETTLED.each { |body| assert_nil type(body), body }
  end

  def test_an_operator_of_the_texts_may_give_anything
    assert_equal "::Array[untyped]", type("b = [1]\n  b += [2]\n  b")
    assert_nil type("b = [1]\n  b += [2]\n  b", "a", Set[:+])
  end

  def holds?(type, value)
    type.split(" | ").any? do |arm|
      case arm
      when "bool" then [true, false].include?(value)
      when "nil" then value.nil?
      else value.instance_of?(Object.const_get(arm[/\A::\w+/]))
      end
    end
  end

  GIVEN = [nil, 0, 1, "x", [2]].freeze

  def test_the_value_of_each_settled_body_is_of_the_type
    SETTLED.each do |body, type|
      next unless type

      GIVEN.each { |given| check(body, type, given) }
    end
  end

  def check(body, type, given)
    return if given && body.include?("while a")

    value = Class.new { class_eval("def probe(a = nil)\n  #{body}\nend\n") }.new.probe(given)
    assert holds?(type, value), "#{type} holds #{value.inspect} for #{given.inspect}\n#{body}"
  rescue RuntimeError, TypeError, ArgumentError, NoMatchingPatternError
    nil
  end

  # Bodies built from pieces that write a local, leave, and end, then run.
  VALUES = ["1", '"s"', "[a]", "{ b: a }", ":t", "true", "nil", "a", "b", "(b = 2)", "\"\#{b}\"", "[b, b]"].freeze
  LINES = [
    ->(x) { "b = #{x}" }, ->(x) { "b = #{x} if a" }, ->(x) { "b ||= #{x}" }, ->(x) { "b &&= #{x}" }, ->(x) { "return #{x} if a" }, ->(x) { "[1].each { return #{x} if a }" }, ->(x) { "b += #{x}" },
    ->(x) { "b << #{x}" }, ->(x) { "[#{x}].each { |c| b = c }" }, ->(x) { "[#{x}].each { |b| b }" }, ->(x) { "raise \"no\" if #{x}.nil?" }, ->(x) { "a, b = b, #{x}" }, ->(x) { "Integer(a) rescue b = #{x}" }
  ].freeze
  LASTS = [
    ->(x, _) { x }, ->(x, y) { "a ? #{x} : #{y}" }, ->(x, y) { "case a\nwhen 1 then #{x}\nelse #{y}\nend" }, ->(x, y) { "begin\nInteger(a)\n#{x}\nrescue TypeError, ArgumentError\n#{y}\nend" },
    ->(x, _) { "#{x} if a" }, ->(x, y) { "#{x}\nensure\n#{y}" }, ->(x, y) { "Integer(a)\n#{x}\nrescue TypeError, ArgumentError\n#{y}" }, ->(x, y) { "until b\nb = #{x}\nreturn #{y} if b.nil?\nend" },
    ->(x, y) { "case a\nin Integer then #{x}\nin String then #{y}\nend" }, ->(x, _) { "@c = #{x}" }
  ].freeze

  def test_a_def_that_runs_gives_a_value_of_the_type
    typed = 0
    before, $VERBOSE = $VERBOSE, nil
    Hegel.test(test_cases: 400) do |tc|
      lines = Array.new(tc.draw(integers(min_value: 0, max_value: 4))) { tc.draw(sampled_from(LINES)).call(tc.draw(sampled_from(VALUES))) }
      body = [*lines, tc.draw(sampled_from(LASTS)).call(tc.draw(sampled_from(VALUES)), tc.draw(sampled_from(VALUES)))].join("\n")
      found = Sigfactory::TextEnds.of("def probe(a = nil)\n#{body}\nend\n")[1] or next
      typed += 1
      owner = Class.new { class_eval("def probe(a = nil)\n#{body}\nend\n") }
      GIVEN.each do |given|
        value = begin
          owner.new.probe(given)
        rescue StandardError
          next
        end
        assert holds?(found, value), "#{found} holds #{value.inspect} for #{given.inspect}\n#{body}"
      end
    end
    assert_operator typed, :>, 40
  ensure
    $VERBOSE = before
  end

  def test_two_defs_on_a_line_say_nothing
    assert_empty Sigfactory::TextEnds.of("def a = 1; def b = :c\n")
  end
end
