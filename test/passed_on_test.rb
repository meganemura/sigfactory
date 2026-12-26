# frozen_string_literal: true

require "test_helper"
require "sigfactory/diagnosis"
require "sigfactory/passed_on"

# A parameter that a body only hands on takes what the place takes, as the
# checker says it, or as the overloads of the callee do.
class PassedOnTest < Minitest::Test
  PassedOn = Sigfactory::PassedOn
  MARKED = "(::Sigfactory::_Needs_#{PassedOn::MARK} & ::Object)".freeze

  def passed_on(source, reached: {}, written: {}, said: [])
    methods = Sigfactory::Needs.new({ "q.rb" => source }, ->(_, _) { [] }).methods
    found = PassedOn.new(methods, ->(_, call) { reached.fetch(call.name, []) }, -> { written.transform_values { |all| all.map { RBS::Parser.parse_method_type(_1) } } })
    found.hear(said.map { |line, column, type| refusal(line, column, type) })
    [found, methods]
  end

  def refusal(line, column, type, passed: MARKED)
    Sigfactory::Diagnostic.new(path: "q.rb", line:, column:, severity: "error", id: "Ruby::ArgumentTypeMismatch", message: "Cannot pass a value of type `#{passed}` as an argument of type `#{type}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
  end

  def known(*keys, typed: Set.new, open: {})
    Sigfactory::Interfaces::Known.new(open:, families: keys.to_h { [_1, []] }, typed:, later: Set.new, makes: Set.new, everyone: nil, null: nil, falsy: nil)
  end

  # The parameters that the reading asks about.
  def marked(body, signature = "x, y = nil, k: 1", **)
    found, = passed_on("class Q\n  def m(#{signature})\n#{body}\n  end\nend\n")
    found.marked(known("::Q#m", **)).map(&:parameter)
  end

  def test_the_parameters_that_a_body_only_hands_on
    assert_equal %w[x], marked("keep(x)")
    assert_equal %w[x y k], marked("keep(x, y)\nkeep(k:)")
    assert_equal %w[x y], marked("keep(a: x)\nif rand > 1\n  keep(x)\nend\n[1].each { keep(y) }")
    assert_equal %w[x], marked("keep((1), x)")
    assert_equal %w[x], marked("keep(x || 1)")
    assert_equal %w[x], marked("keep(a: x || y || 1, b: y)\nkeep(x)")
  end

  def test_a_body_that_does_another_thing_with_the_value
    ["keep(1 || x)", "keep(x && 1)", "keep(x || x)", "keep(x || x.name)", "keep([x || 1])", "x || 1",
     "x", "keep(x)\nx", "keep(x.name)", "keep(x)\nx.name", "keep(\"\#{x}\")", "keep([x])", "keep(*x)", "keep(**x)", "keep(&x)", "keep(x) if x", "@x = x\nkeep(x)", "x = 1\nkeep(x)", "keep(x)\nsuper",
     "super(x)", "[1].each { |x| keep(x) }", "yield x", "keep(x => 1)", "keep(\"a\" => x)", "1", "keep(x, y = 1)"].each { |body| refute_includes marked(body), "x", body }
    assert_empty marked("keep(y)", "x = 1, y = x").grep("x")
    assert_empty marked("keep(x)", "x", typed: Set[["::Q", "m", "x"]])
    assert_empty marked("keep(x)", "x", open: { "::Q#m" => "replaced" })
  end

  def test_the_decision_that_marks_a_parameter_answers_what_every_object_does
    found, = passed_on("class Q\n  def self.m(x) = keep(x)\nend\n")
    decision = found.marked(known("::Q.m")).first
    assert_equal ["::Q", "self.m"], [decision.owner, decision.method]
    assert_equal MARKED, Sigfactory::Interfaces.type(decision, Sigfactory::Interfaces.names([decision]))
  end

  # What a call takes at its first place, and whether the body does nothing
  # else than to hand the value there.
  def taken(source, **)
    found, methods = passed_on(source, **)
    definition = methods.fetch("::Q#m").first
    call = definition.node.body.body.first
    [found.types("q.rb", call, [0, "k"]), found.only?(definition, :x)]
  end

  def test_the_checkers_word_for_what_a_place_takes
    source = "class Q\n  def m(x) = keep(x)\nend\n"
    assert_equal [[["::String", false]], true], taken(source, said: [[2, 18, "::String"]])
    assert_equal [[["::Integer | ::String", true]], true], taken(source, said: [[2, 18, "(::Integer | nil | ::String)"]])
    assert_equal [[["\"a\" | :b", false]], true], taken(source, said: [[2, 18, "(\"a\" | :b)"]])
    # What a list or a hash holds may stay open.
    assert_equal [[["::Array[untyped] | ::Hash[(::String | ::Symbol), untyped]", true]], true], taken(source, said: [[2, 18, "(::Array[untyped] | ::Hash[(::String | ::Symbol), untyped] | nil)"]])
    # It says another thing in another reading of the line, or no type.
    assert_equal [[], false], taken(source, said: [[2, 18, "::String"], [2, 18, "::Integer"]])
    assert_equal [[], false], taken(source, said: [[2, 1, "::String"]])
    ["untyped", "(::Array[untyped] | untyped)", "T(1)", "self", "^(::String) -> void", "{ name: ::String }", "nil"].each { |type| assert_equal [[], false], taken(source, said: [[2, 18, type]]), type }
    # A refusal of another value says nothing of this one.
    found, methods = passed_on(source)
    found.hear([refusal(2, 18, "::String", passed: "::Integer")])
    assert_empty found.types("q.rb", methods.fetch("::Q#m").first.node.body.body.first, [0])
  end

  def test_the_overloads_of_a_callee_that_the_checker_names_no_type_for
    source = "class Q\n  def m(x) = keep(k: x)\nend\n"
    keep = { "::Q.keep" => ["(?k: ::String?) -> void", "({ ?k: ::String? }) -> void"] }
    assert_equal [[["::String", true]], true], taken(source, reached: { keep: ["::Q.keep"] }, written: keep)
    # One overload says what it takes by itself, and an unknown one nothing.
    assert_equal [[], false], taken(source, reached: { keep: ["::Q.keep"] }, written: keep.transform_values { _1.first(1) })
    assert_equal [[], false], taken(source, reached: { keep: ["::Q.keep"] })
    # Two methods have to take the same.
    other = keep.merge("::R.keep" => ["(k: ::Integer) -> void", "(nil) -> void"])
    assert_equal [[], false], taken(source, reached: { keep: ["::Q.keep", "::R.keep"] }, written: other)
  end

  def test_a_value_that_goes_to_a_method_of_the_app_too
    source = "class Q\n  def m(x)\n    keep(x)\n    own(x)\n  end\n  def own(x) = nil\nend\n"
    assert_equal [[["::String", false]], true], taken(source, said: [[3, 9, "::String"]], reached: { own: ["::Q#own"] })
    # What a library's method gives may be the value itself.
    assert_equal [[["::String", false]], false], taken(source, said: [[3, 9, "::String"]], reached: { own: ["::Kernel#Array"] })
  end
end
