# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/element_choices"

# Which defs are held because an untyped part of an argument may choose the
# overload that a call in them takes.
class ElementChoicesTest < Minitest::Test
  SOURCE = <<~RUBY
    class Q
      def two(x)
        y = pick([x])
        y
      end
      def other = pick([1])
      def each = run { 1 }
      TOTAL = pick([x])
    end
  RUBY

  def call(name, line, type, node: "array", kind: "typed")
    Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind:, receiver: nil, receiver_type: nil, reached: ["::P##{name}"],
                                     arguments: type ? [[node, type]] : [], keywords: {}, spread: nil)
  end

  def affected(*calls, answer: true)
    asked = []
    choices = Sigfactory::ElementChoices.new({ "a.rb" => SOURCE }, ->(call, block) { asked << [call.line, block]; answer })
    [*choices.affected(calls), asked]
  end

  def test_missing_super_arguments_use_the_explicit_list_even_when_the_row_names_the_parent
    text = "def pick(x)\n  super(x, 1)\nend\ndef other\n  super(1)\nend\n"
    shapes = []
    choices = Sigfactory::ElementChoices.new({ "a.rb" => text }, ->(row, block) { shapes << [row.arguments.size, block]; true })
    reasons, = choices.affected([call("pick", 2, nil), call("other", 5, nil)])
    assert_equal [["a.rb", 1]], reasons.keys
    assert_equal [[2, nil]], shapes
  end

  def test_an_untyped_element_holds_the_def_and_its_lines
    reasons, lines, asked = affected(call("pick", 3, "::Array[untyped]"))

    assert_equal({ ["a.rb", 2] => "the elements of an argument choose what `pick` on line 3 returns" }, reasons)
    assert_equal [2, 3, 4, 5], lines.map(&:last).sort
    assert_equal [[3, false]], asked
  end

  def test_a_known_or_a_wholly_untyped_argument_asks_nothing
    [["::Array[::Integer]"], ["untyped"]].each { |type,| assert_equal [{}, Set.new, []], affected(call("pick", 6, type)) }
    assert_equal [{}, Set.new, []], affected(call("pick", 3, "::Array[untyped]", kind: "untyped"))
  end

  def test_a_block_and_a_hash_in_braces_are_asked_about
    assert_equal [[7, true]], affected(call("run", 7, nil)).last
    assert_equal [[6, false]], affected(call("pick", 6, "untyped", node: "hash")).last
    assert_equal [[6, false]], affected(call("pick", 6, "untyped", node: "block")).last
  end

  def test_a_spread_is_asked_about_unless_it_is_spelled
    asked = lambda do |arguments|
      row = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "pick", kind: "typed", receiver: nil, receiver_type: nil, reached: ["::P#pick"], arguments: [], keywords: {}, spread: "::Hash[::Symbol, ::Integer]")
      !Sigfactory::ElementChoices.new({ "a.rb" => "def go(o, x) = pick(#{arguments})\n" }, ->(_, _) { true }).affected([row]).first.empty?
    end
    ["**{ a: 1 }", "b: 2, **{ a: true }, **{ c: nil }"].each { refute asked.(_1), _1 }
    ["**o", "**{ a: 1 }, **o", "**{ **o }", "**{ a: x }", "**{ x => 1 }", "**{ \"\#{x}\": 1 }", "**(x ? { a: 1 } : { b: 1 })"].each { assert asked.(_1), _1 }
  end

  def test_two_calls_of_one_name_on_a_line_are_told_apart_by_their_arguments
    asked = []
    choices = Sigfactory::ElementChoices.new({ "a.rb" => "def go = Array.new(2) { Mutex.new }\n" }, ->(row, block) { asked << [row.arguments.size, block]; false })
    choices.affected([call("new", 1, "::Integer", node: "int"), call("new", 1, nil)])
    assert_equal [[1, true]], asked
  end

  def test_a_store_gives_its_right_side
    row = Sigfactory::Parameters::Call.new(path: "a.rb", line: 2, name: "[]=", kind: "typed", receiver: "lvar", receiver_type: "::Array[untyped]", reached: ["::Array#[]="],
                                           arguments: [["int", "::Integer"], ["array", "::Array[untyped]"]], keywords: {}, spread: nil)
    ["xs[0] = [x]", "xs.[]=(0, [x])"].zip([0, 1]) do |body, held|
      choices = Sigfactory::ElementChoices.new({ "a.rb" => "def go(xs, x)\n  #{body}\nend\n" }, ->(*) { true })
      assert_equal held, choices.affected([row]).first.size, body
    end
  end

  def test_a_sure_choice_holds_nothing
    assert_equal [{}, Set.new, [[3, false]]], affected(call("pick", 3, "::Array[untyped]"), answer: false)
  end

  def test_a_call_outside_every_def_holds_its_statement
    reasons, lines, = affected(call("pick", 8, "::Array[untyped]"))

    assert_empty reasons
    assert_equal [8], lines.map(&:last)
  end
end
