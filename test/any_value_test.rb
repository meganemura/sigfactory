# frozen_string_literal: true

require "test_helper"
require "sigfactory/any_value"
require "sigfactory/interfaces"

# Which parameters take any value: each read of one is of a form that asks
# nothing an object may lack, in the method itself and in those it hands the
# value to.
class AnyValueTest < Minitest::Test
  EVERYONE = Object.new.public_methods.map(&:to_s) + %w[blank? present? presence try]

  # reached names what a call by a name reaches, as the checker says it.
  def any(source, reached = {})
    texts = { "q.rb" => source }
    targets = ->(_, call) { reached.fetch(call.name, []) }
    needs = Sigfactory::Needs.new(texts, targets)
    Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(name) { EVERYONE.include?(name) })
  end

  def takes?(body, reached = {}) = any("class Q\n  def m(x, y = nil)\n#{body}\n  end\nend\n", reached).takes?("::Q#m", 0)

  FREE = [
    "1", "x", "return x if y\n2", "x.to_s.strip", '"a #{x} b"', "x ? 1 : 2", "!x", "x.nil? || x.is_a?(String)", "[x, 1]", "{ a: x }", "y = x\ny.to_s",
    "x.presence || 1", "x.try(:name)", "x = x.to_s\nx.strip", "[1].each { x.to_s }", "case x\nwhen \"a\", 1 then 2\nend", "while x\n  break\nend", "x == 1",
    "x ||= 3", "begin\n  x.to_s\nrescue ArgumentError\n  x\nend", "defined?(x)", "-> { x.to_s }", "y.name(x.to_s)"
  ].freeze

  ASKS = [
    "x.name", "x&.name", "x.presence.name", "y = x\ny.name", "@x = x", "y.name(x)", "y.name([x])", "y.name(a: x)", "y.name(*x)", "y.name(&x)", "x.try { |v| v.name }",
    "x.then { |v| v.name }", "x.tap { |v| v.name }", "x.send(:name)", "x.class.name", "yield x", "super", "super(x)", "binding", "eval(\"x\")", "case x\nwhen y then 1\nend",
    "case x\nin { a: } then a\nend", "[1].map { x }", "a, b = x", "x += 1", "1..x", "y[x]", "y == x", "return x.name if y\n1", "x = x.name", "[1].each { x = x.to_s }\nx.name",
    "raise x", "if y\n  x = x.to_s\nend\nx.strip", "instance_exec(1) { 2 }", "\"\#{x.name}\"", "x.to_s(&x)", "Q.new(x)", "y.name = x", "y ||= x\ny.name", "[1].each { next x }"
  ].freeze

  def test_what_every_object_answers_asks_nothing
    assert_equal FREE, FREE.select { takes?(_1) }
  end

  def test_any_other_read_settles_nothing
    assert_equal [], ASKS.select { takes?(_1) }
  end

  def test_a_comparison_that_takes_any_object
    source = "class Q\n  def m(x, y) = y == x\n  def n(x, y) = y != x\nend\n"
    texts = { "q.rb" => source }
    targets = ->(_, _) { [] }
    needs = Sigfactory::Needs.new(texts, targets)
    found = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(_) { true }, equals: ->(path, call) { path == "q.rb" && call.name == :== })
    assert_equal [true, false], %w[m n].map { found.takes?("::Q##{_1}", 0) }
  end

  # The receiver's class says which `==` runs.
  def test_whose_comparison_takes_any_object
    call = ->(name, type, line, kind = "typed") { Sigfactory::Parameters::Call.new(**Sigfactory::Parameters::Call.members.to_h { [_1, nil] }, path: "q.rb", line:, name:, kind:, receiver_type: type, reached: [], arguments: [], keywords: {}) }
    types = ["::String", "(::String | nil)", "::Order", "\"a\"", "::Comparable", "(::String | ::Money)", "untyped"]
    calls = types.map.with_index(1) { |type, line| call.("!=", type, line, type == "untyped" ? type : "typed") }
    nodes = Prism.parse("y != x\n" * types.size).value.statements.body
    taken = ->(own) { Sigfactory::Interfaces.equals(calls, ["::Order"], ->(name) { own.include?(name) }).then { |equals| types.zip(nodes).select { |_, node| equals.call("q.rb", node) }.map(&:first) } }
    assert_equal types.first(4), taken.call([])
    assert_equal [], taken.call([:==])
    refute Sigfactory::Interfaces.equals([], [], ->(_) { false }).call("q.rb", nodes.first)
  end

  def test_a_method_that_hands_the_value_on_asks_what_the_other_asks
    source = <<~RUBY
      class Q
        def one(x) = two(1, x)
        def two(a, x) = three(b: x)
        def three(b:) = b.to_s
        def four(x) = five(x)
        def five(x) = x.name
        def round(x, n) = n.zero? ? x : again(x, n)
        def again(x, n) = round(x, n - 1)
        def lost(x) = gone(x)
        def twice(x) = two(x.to_s, five(x))
      end
    RUBY
    found = any(source, { two: ["::Q#two"], three: ["::Q#three"], five: ["::Q#five"], round: ["::Q#round"], again: ["::Q#again"] })
    names = %w[one two three four five round again lost twice]
    assert_equal %w[one two three round again], names.select { found.takes?("::Q##{_1}", _1 == "three" ? "b" : 0) }
    assert found.takes?("::Q#two", 1)
  end

  def test_every_def_of_a_method_has_to_take_it
    source = "class Q\n  def m(x) = x.to_s\nend\nclass Q\n  def m(x) = x.name\nend\n"
    refute any(source).takes?("::Q#m", 0)
    refute any(source).takes?("::Q#other", 0)
  end

  def test_a_default_may_hold_a_parameter_before_it
    refute any("class Q\n  def m(x, y = x) = y.name\nend\n").takes?("::Q#m", 0)
    refute any("class Q\n  def m(x, y = x.name) = 1\nend\n").takes?("::Q#m", 0)
    assert any("class Q\n  def m(x, y = x) = y.to_s\nend\n").takes?("::Q#m", 0)
  end
end
