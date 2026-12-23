# frozen_string_literal: true

require "test_helper"
require "sigfactory/interfaces"
require "sigfactory/parameters"

# The pure half of the parameters with an interface: how one is named and
# written, how the body goes on to read the parameter as untyped, and which
# lines of the checker take an interface away.
class InterfacesTest < Minitest::Test
  Interfaces = Sigfactory::Interfaces

  def decision(asks, passes: [], line: 1, parameter: "x", opened: true)
    Interfaces::Decision.new(owner: "::Q", method: "m", parameter:, asks:, passes:, path: "q.rb", line:, opened:, reason: nil)
  end

  def test_an_interface_is_named_after_its_methods
    sets = [["name"], %w[[] name], ["save!"], ["valid?"], ["total="], %w[a b c d e f], %w[a b c d g h], ["valid_p"]]
    assert_equal({ ["name"] => "_Needs_name", %w[[] name] => "_Needs_index_and_name", ["save!"] => "_Needs_save_bang", ["valid?"] => "_Needs_valid_p", ["total="] => "_Needs_total_set",
                   %w[a b c d e f] => "_Needs_a_and_b_and_c_and_d_and_2_more", %w[a b c d g h] => "_Needs_a_and_b_and_c_and_d_and_2_more_2", ["valid_p"] => "_Needs_valid_p_2" },
                 Interfaces.names([*sets, []].map { decision(_1) }))
  end

  def test_what_the_body_takes_beside_the_methods_is_in_the_type
    names = { ["name"] => "_Needs_name" }
    types = [[], ["nil"], ["false"], %w[nil false]].map { Interfaces.type(decision(["name"], passes: _1), names) }
    assert_equal ["::Sigfactory::_Needs_name", "::Sigfactory::_Needs_name?", "(::Sigfactory::_Needs_name | false)", "(::Sigfactory::_Needs_name | false)?"], types
    assert_nil Interfaces.type(decision([]), names)
  end

  # Whatever the methods are called, rbs reads the file.
  def test_every_name_is_written_as_rbs_reads_it
    asks = %w[[] []= + -@ =~ self class def name= empty? save! end !]
    text = Interfaces.declarations(Interfaces.names([decision(asks)]))
    _, _, declarations = RBS::Parser.parse_signature(text)
    assert_equal asks, declarations.first.members.first.members.map { _1.name.to_s }
    assert_nil Interfaces.declarations({})
  end

  def opened(text, line = 1, names = ["x"]) = Interfaces.opened(text, { line => names })

  def test_the_body_reads_the_parameter_as_untyped_and_nothing_moves
    assert_equal "def m(x); x = (_ = x)\n  x.a\nend\n", opened("def m(x)\n  x.a\nend\n")
    assert_equal "def m x; x = (_ = x) # why\n  x.a\nend\n", opened("def m x # why\n  x.a\nend\n")
    assert_equal "def m(x,\n      y); x = (_ = x); y = (_ = y)\n  x.a(y)\nend\n", opened("def m(x,\n      y)\n  x.a(y)\nend\n", 1, %w[x y])
    assert_equal "def m(x); x = (_ = x)\n  x.a\nrescue A, B => e; x = (_ = x)\n  x\nrescue; x = (_ = x)\n  x\nelse\n  1\nensure; x = (_ = x)\n  x\nend\n",
                 opened("def m(x)\n  x.a\nrescue A, B => e\n  x\nrescue\n  x\nelse\n  1\nensure\n  x\nend\n")
    assert_equal "# é\ndef m(x); x = (_ = x)\n  \"é\#{x.a}\"\nend\n", opened("# é\ndef m(x)\n  \"é\#{x.a}\"\nend\n", 2)
  end

  def test_a_def_with_no_room_is_read_as_written
    ["def m(x) = x.a\n", "def m(x) x.a end\n", "def m(x); x.a; end\n", "def m(x)\n  x.a\nrescue A then x\nend\n", "def m(x\n"].each { assert_equal _1, opened(_1) }
  end

  CALLER = <<~RUBY
    def one
      m(7)
      begin
        m(7)
      rescue
        1
      end
      m(7) rescue 1
      assert_raises { m(7) }
      m(
        7
      )
      [1].each { m(7) }
      later { m(7) }
    end
  RUBY

  def row(asks: ["name"], first: asks, later: false)
    Interfaces::Row.new(decision: decision(asks, line: 20), key: "::Q#m", last: 25, first:, later:)
  end

  def call(line) = Sigfactory::Parameters::Call.new(path: "c.rb", line:, name: "m", kind: "typed", receiver: nil, receiver_type: nil, reached: ["::Q#m"], arguments: [], keywords: {}, spread: nil)

  # The reason that a line of the checker gives to take the row away.
  def refuted(line:, column: 4, message: refusal, row: self.row, gone: false, path: "c.rb", doubted: Set.new, answers: [])
    calls = [2, 4, 8, 9, 10, 13, 14].flat_map { [call(_1), call(_1).with(path: "test/c.rb")] }
    lines = [Interfaces::Line.new(path:, line:, column:, message:, gone:)]
    Interfaces.refuted([row], lines, calls:, doubted:, texts: { "c.rb" => CALLER, "q.rb" => "", "test/c.rb" => CALLER }, makes: Set.new, may: ->(arm, name) { answers.include?([arm, name]) })[row]
  end

  def refusal(type = "::Integer", taken = "::Sigfactory::_Needs_name") = "Cannot pass a value of type `#{type}` as an argument of type `#{taken}`"

  def test_a_line_stays_where_the_call_surely_ends_in_an_exception
    assert_nil refuted(line: 2)
    assert_nil refuted(line: 2, message: refusal("(bool | nil)", "(::Sigfactory::_Needs_name | false)"))
    # Which of the two is missing is not said, and both are asked first.
    assert_nil refuted(line: 2, message: refusal("::Card", "::Sigfactory::_Needs_name_and_size"), row: row(asks: %w[name size]))
    # For nil it is known, so one is enough.
    assert_nil refuted(line: 2, message: refusal("nil", "::Sigfactory::_Needs_name_and_size"), row: row(asks: %w[name size], first: %w[size]), answers: [%w[nil name]])
    # The argument stands on another line than the call that takes it.
    assert_nil refuted(line: 11)
    assert_nil refuted(line: 13, column: 15)
  end

  def test_any_other_line_takes_the_interface_away
    may = "the value passed at c.rb:2 may have what the body asks for, though its type does not show it"
    assert_equal may, refuted(line: 2, answers: [["::Integer", "name"]])
    assert_equal may, refuted(line: 2, message: refusal("(::Integer | nil)"), answers: [["nil", "name"]])
    # The checker may refuse one arm alone.
    assert_equal may, refuted(line: 2, message: refusal("(::Card | nil)"))
    assert_equal may, refuted(line: 2, row: row(first: []))
    assert_equal may, refuted(line: 2, message: refusal("::Card", "::Sigfactory::_Needs_name_and_size"), row: row(asks: %w[name size], first: %w[name]))
    assert_equal may, refuted(line: 2, row: row(later: true))
    assert_equal may, refuted(line: 2, doubted: Set[["c.rb", 2]])
    # In a test, such a line is there on purpose.
    assert_equal may.sub("c.rb", "test/c.rb"), refuted(path: "test/c.rb", line: 2)
    # An exception that the caller takes may be what it is after.
    [[4, 6], [8, 4], [9, 20], [14, 12]].each { |line, column| assert_match(/\Athe value passed at c.rb:#{line} /, refuted(line:, column:)) }
    assert_equal "the checker does not say what the call at c.rb:6 reaches", refuted(line: 6)
    # What the body makes of it, or the caller, is read in another way.
    other = "The method cannot be called"
    assert_equal "the checker reads q.rb:22 in another way with it", refuted(path: "q.rb", line: 22, message: other)
    assert_equal "the checker reads c.rb:2 in another way with it", refuted(line: 2, message: other)
    assert_equal "the checker reads c.rb:2 in another way with it", refuted(line: 2, gone: true)
    # A line that no row is near takes them all.
    assert_equal "the checker reads q.rb:1 in another way with it", refuted(path: "q.rb", line: 1, message: other)
  end

  # The checker counts a column in characters, and Prism in bytes.
  def test_the_guard_of_a_call_is_found_by_its_character
    text = "def one = (\"あああ\"; m(7); (m(8) rescue 1))\n"
    [["m(7)", false], ["m(8)", true]].each do |call, guarded|
      assert_equal [[1], guarded], Interfaces.around(text, 1, text.index(call) + 2, []), call
    end
  end

  def test_an_ensure_that_may_leave_is_a_guard
    { "x = 1" => false, "log" => true, "Kernel.throw :done" => true, "return 1" => true, "yield" => true }.each do |last, guarded|
      assert_equal [[2], guarded], Interfaces.around("def one\n  m(7)\nensure\n  #{last}\nend\n", 2, 4, []), last
    end
  end

  def test_a_new_that_the_class_writes_itself_makes_no_object
    calls = [call(2).with(name: "new", reached: ["::A.new"]), call(4).with(name: "new", reached: ["::B.new"])]
    known = Interfaces::Known.new(open: {}, families: {}, typed: Set.new, everyone: nil, null: nil, falsy: nil, later: Set.new, makes: Set["::A"])
    found = Interfaces.targets(calls, Set.new, known)
    reached = Prism.parse("\nA.new(x)\n\nB.new(x)\n").value.statements.body.map { found.call("c.rb", _1) }
    assert_equal [["::A#initialize"], ["::B.new"]], reached
  end

  def test_a_call_on_an_interface_reaches_nothing_the_app_defines
    asked = call(2).with(receiver: "lvar", receiver_type: "::Sigfactory::_Needs_name", reached: ["::Sigfactory::_Needs_name#name"])
    handed = call(4).with(arguments: [["lvar", "(::Sigfactory::_Needs_name | nil)"], ["int", "::Integer"]], keywords: { "to" => "::Sigfactory::_Needs_name", "of" => "::String" })
    found = Interfaces.unsettled([asked, handed, call(8)])
    assert_equal [asked.with(kind: "untyped", receiver_type: "untyped", reached: []),
                  handed.with(arguments: [%w[lvar untyped], ["int", "::Integer"]], keywords: { "to" => "untyped", "of" => "::String" }), call(8)], found
  end

  def loose(text, names) = Interfaces.loose({ "a.rb" => text }).then { |given| names.select { given.call(_1) } }

  def test_a_name_that_an_object_may_answer_on_its_own_is_loose
    text = "class A\n  def plain = 1\n  attr_accessor :read\n  class << self\n    def opened = 1\n  end\nend\nmodule M\n  def mixed = 1\nend\nx = A.new\ndef x.single = 1\nclass << x\n  attr_writer :given\nend\nrefine(A) { def refined = 1 }\n"
    assert_equal %w[opened mixed single given= refined], loose(text, %w[plain read opened mixed single given= refined])
    # A name that no text shows may be any.
    ["x.define_singleton_method(name) { 1 }\n", "x.extend(M)\n", "eval(text)\n"].each { assert_equal %w[any], loose(_1, %w[any]), _1 }
    # A prepend brings what its module holds, which is read there.
    assert_empty loose("module M\n  def a = 1\nend\nthing.prepend(M)\n", %w[b])
  end
end
