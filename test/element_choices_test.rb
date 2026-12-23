# frozen_string_literal: true

require "test_helper"
require "sigfactory/element_choices"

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
  end

  def test_a_sure_choice_holds_nothing
    assert_equal [{}, Set.new, [[3, false]]], affected(call("pick", 3, "::Array[untyped]"), answer: false)
  end

  def test_a_call_outside_every_def_holds_the_lines_of_no_def
    reasons, lines, = affected(call("pick", 8, "::Array[untyped]"))

    assert_empty reasons
    assert_equal [1, 8, 9], lines.map(&:last).sort
  end
end
