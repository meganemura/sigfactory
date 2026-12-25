# frozen_string_literal: true

require "test_helper"

# The results that no element of a changed collection decides
# (Sigfactory::CalledEnds), from a text, the calls of a checker, and what
# signatures declare.
class CalledEndsTest < Minitest::Test
  DECLARED = <<~RBS
    class Array[unchecked out Elem] < Object
      def size: () -> Integer
      def first: () -> Elem?
      def +: (Array[Elem]) -> Array[Elem]
      def pick: () -> Elem | (Integer) -> Array[Elem]
      def tap: () { (self) -> void } -> self
    end
    class ::Batch
      def initialize: () -> void
      def rows: () -> ::Array[::Integer]
      def owner: () -> ::Batch?
      attr_reader name: ::String
      def wipe: () -> ::Integer
              | (::Integer) -> ::Integer
      def ask: (::Integer) -> ::Integer
             | (::String) -> ::String
      def hand: [T] (T) -> T
      def again: () -> self
      def odd: () -> untyped
      def letter: () -> (::Letter & ::Post)
      def mixed: () -> (::Letter & _Odd)
    end
    class ::Letter
      def sent: () -> ::Integer
    end
    module Kernel
      def raise: (*untyped) -> bot
    end
  RBS

  def declared = Sigfactory::DeclaredOverloads.new.read({ "sig/a.rbs" => DECLARED })

  # rows: [name, receiver's type, what it reached, what it gives, its kind], all on line 1.
  def stands?(body, said, rows: [], given: {}, returns: [], head: "batch")
    calls = rows.map do |name, on, reached, gives, kind|
      Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name:, kind: kind || "typed", receiver: on && "send", receiver_type: on, reached: [reached], arguments: [], keywords: {}, spread: nil, gives:)
    end
    node = Prism.parse("def go(#{head}); #{body}; end").value.statements.body.first
    row = Sigfactory::Results::Result.new(path: "a.rb", line: 1, owner: "::Shop", name: "go", singleton: false, body: said, body_text: nil, returns:)
    Sigfactory::CalledEnds.stands?(node, row, calls, { "batch" => ["::Batch"] }.merge(given), declared)
  end

  WIPE = ["wipe", "::Batch", "::Batch#wipe", "::Integer"].freeze
  ROWS = ["rows", "::Batch", "::Batch#rows", "::Array[::Integer]"].freeze

  def test_a_call_whose_method_declares_one_type_stands
    assert stands?("batch.wipe", "::Integer", rows: [WIPE])
    assert stands?("batch.rows.size", "::Integer", rows: [ROWS, ["size", "::Array[::Integer]", "::Array#size", "::Integer"]])
    assert stands?("batch.name", "::String", rows: [["name", "::Batch", "::Batch#name", "::String"]])
    assert stands?("batch.again.wipe", "::Integer", rows: [["again", "::Batch", "::Batch#again", "::Batch"], WIPE])
    assert stands?("batch.owner&.wipe", "::Integer | nil", rows: [["owner", "::Batch", "::Batch#owner", "::Batch | nil"], ["wipe", "(::Batch | nil)", "::Batch#wipe", "::Integer | nil"]])
    assert stands?("one = Batch.new; one.wipe", "::Integer", rows: [["new", "singleton(::Batch)", "::Batch#initialize", "::Batch"], WIPE])
    assert stands?("@batch.wipe", "::Integer", rows: [WIPE])
    assert stands?("batch.wipe(*all)", "::Integer", rows: [WIPE])
  end

  def test_a_local_holds_what_any_of_its_writes_gave
    owner = ["owner", "::Batch", "::Batch#owner", "(::Batch | nil)"]
    name = ["name", "::Batch", "::Batch#name", "::String"]
    kept = "one = batch.owner; one ||= batch.name if batch; one"
    assert stands?(kept, "::Batch | ::String | nil", rows: [owner, name])
    refute stands?(kept, "::Batch | nil", rows: [owner, name]), "the checker left a write out"
    refute stands?(kept, "::Batch | ::String | nil", rows: [owner]), "one write is not known"
    refute stands?("one = batch.owner; one, two = batch.rows; one", "::Batch | nil", rows: [owner, ROWS])
    refute stands?("one = batch.name; one += batch.owner; one", "::Batch | ::String | nil", rows: [owner, name])
    refute stands?("if batch; one = batch.name; end; one", "::String", rows: [name])
  end

  # The class of the list is declared, and what it holds is not known.
  # A mailer's action gives one value of two classes.
  def test_a_value_of_two_classes_stands
    assert stands?("rows << 1; batch.letter", "(::Post & ::Letter)", rows: [["letter", "::Batch", "::Batch#letter", "(::Letter & ::Post)"]])
    assert stands?("rows << 1; batch.letter if rows", "(::Post & ::Letter) | nil", rows: [["letter", "::Batch", "::Batch#letter", "(::Letter & ::Post)"]])
    refute stands?("rows << 1; batch.letter", "::Letter", rows: [["letter", "::Batch", "::Batch#letter", "(::Letter & ::Post)"]])
    # A call on it.
    assert stands?("rows << 1; batch.letter&.sent", "::Integer", rows: [["letter", "::Batch", "::Batch#letter", "(::Letter & ::Post)"], ["sent", "(::Letter & ::Post)", "::Letter#sent", "::Integer"]])
    %w[singleton(::Post) ::Post? untyped].each do |other|
      refute stands?("rows << 1; batch.letter", "(::Letter & #{other})", rows: [["letter", "::Batch", "::Batch#letter", "(::Letter & #{other})"]]), other
    end
    refute stands?("rows << 1; batch.mixed", "(::Letter & ::_Odd)", rows: [["mixed", "::Batch", "::Batch#mixed", "(::Letter & ::_Odd)"]])
  end

  def test_a_list_that_a_method_declares_stands_as_a_list
    assert stands?("batch.rows", "::Array[::Integer]", rows: [ROWS])
    assert stands?("batch.rows + [1]", "::Array[::Integer]", rows: [ROWS, ["+", "::Array[::Integer]", "::Array#+", "::Array[::Integer]"]])
  end

  def test_an_element_or_a_type_that_a_call_chooses_does_not
    refute stands?("batch.rows.first", "::Integer | nil", rows: [ROWS, ["first", "::Array[::Integer]", "::Array#first", "::Integer | nil"]])
    refute stands?("batch.rows.pick(*all)", "::Integer", rows: [ROWS, ["pick", "::Array[::Integer]", "::Array#pick", "::Integer"]])
    refute stands?("batch.ask(batch.rows.last)", "::Integer", rows: [["ask", "::Batch", "::Batch#ask", "::Integer"]])
    refute stands?("batch.hand(1)", "::Integer", rows: [["hand", "::Batch", "::Batch#hand", "::Integer"]])
    refute stands?("batch.odd", "untyped", rows: [["odd", "::Batch", "::Batch#odd", "untyped"]])
    refute stands?("batch.odd", "::Integer", rows: [["odd", "::Batch", "::Batch#odd", "::Integer"]]), "the checker and the signature differ"
  end

  # Which method runs is as sure as the class of the receiver.
  def test_a_receiver_that_may_be_an_element_does_not_stand
    first = ["first", "::Array[::Batch]", "::Array#first", "::Batch"]
    refute stands?("batch.rows.first.wipe", "::Integer", rows: [ROWS, first, WIPE])
    refute stands?("one = batch.rows.first; one.wipe", "::Integer", rows: [ROWS, first, WIPE])
    refute stands?("batch.rows.each { |one| return one.wipe }; 1", "::Integer", rows: [ROWS, WIPE], returns: ["::Integer"])
    refute stands?("batch = batch.rows.first; batch.wipe", "::Integer", rows: [ROWS, first, WIPE])
    refute stands?("batch.wipe", "::Integer", rows: [WIPE], given: { "batch" => ["untyped"] })
    refute stands?("batch.wipe", "::Integer", rows: [WIPE], given: { "batch" => ["::Shop"] })
    refute stands?("batch, = pair; batch.wipe", "::Integer", rows: [WIPE])
  end

  def test_a_call_that_the_checker_does_not_settle_does_not_stand
    refute stands?("batch.wipe", "::Integer", rows: [[*WIPE, "untyped"]])
    refute stands?("batch.wipe", "::Integer")
    refute stands?("batch.wipe { break 1.5 }", "::Integer", rows: [WIPE])
  end

  def test_each_way_out_counts
    raising = ["raise", nil, "::Kernel#raise", "bot"]
    assert stands?("batch ? batch.wipe : nil", "::Integer | nil", rows: [WIPE])
    assert stands?("batch ? batch.wipe : raise(\"no\")", "::Integer", rows: [WIPE, raising])
    assert stands?("batch ? Order : Line", "(singleton(::Order) | singleton(::Line))")
    assert stands?("batch.owner || batch.wipe", "::Batch | ::Integer", rows: [["owner", "::Batch", "::Batch#owner", "::Batch | nil"], WIPE])
    refute stands?("batch.owner && batch.wipe", "::Integer", rows: [["owner", "::Batch", "::Batch#owner", "::Batch | nil"], WIPE])
    assert stands?("batch.owner && batch.wipe", "::Integer | nil", rows: [["owner", "::Batch", "::Batch#owner", "::Batch | nil"], WIPE])
    assert stands?("return 1 unless batch; \"a\"", "::String", returns: ["1"])
  end

  # The checker leaves out an arm that it takes for unreachable, and an
  # element may be what it took it by.
  def test_an_arm_that_the_checker_left_out_does_not_stand
    refute stands?("batch.rows.last.is_a?(String) ? \"a\" : 1", "::Integer", rows: [ROWS])
    refute stands?("batch ? Order : Line", "singleton(::Order)")
    refute stands?("batch ? LIMIT : 1", "::Integer")
  end
end
