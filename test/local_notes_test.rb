# frozen_string_literal: true

require "test_helper"

# Where a def says that a local is untyped, and which defs cannot say it.
class LocalNotesTest < Minitest::Test
  N = Sigfactory::LocalNotes

  def test_the_note_ends_the_first_statement_that_nothing_follows
    assert_equal({ 2 => { 3 => %w[x untyped] } }, places(<<~RUBY, "x"))
      class A
        def one(items)
          x = nil
          items.each { |i| x = i }
          x
        end
      end
    RUBY
  end

  def test_a_line_with_a_comment_a_heredoc_or_an_open_block_takes_none
    assert_equal({ 1 => { 9 => %w[x untyped] } }, places(<<~RUBY, "x"))
      def one(items)
        x = nil # the last one
        text = <<~TEXT
          a
        TEXT
        items.each do |i|
          x = i
          text << i
        end
        [text, x]
      end
    RUBY
  end

  def test_two_locals_take_two_lines
    assert_equal({ 1 => { 2 => %w[x untyped], 4 => %w[y untyped] } }, places(<<~RUBY, "y", "x"))
      def one(items)
        x = nil

        y = nil
        items.each { |i| x, y = i }
        [x, y]
      end
    RUBY
    assert_equal({ 1 => { 2 => %w[x untyped], 1 => %w[y untyped] } }, places("def one(items)\n  [1].each { |i| x, y = i }\nend\n", "x", "y"))
    assert_equal({}, places("def one(items) # Reads.\n  [1].each { |i| x, y = i }\nend\n", "x", "y"))
  end

  def test_statements_on_one_line_take_one_note_at_its_end
    assert_equal({ 1 => { 2 => %w[x untyped] } }, places("def one\n  x = 1; y = 2\n  x\nend\n", "x"))
    assert_equal({ 1 => { 4 => %w[x untyped] } }, places("def one\n  x = 1; [1].each do\n    x = 2\n  end\n  x\nend\n", "x"))
  end

  def test_a_def_on_one_line_takes_none
    assert_equal({}, places("def one = [1].each { x = 1 }\n", "x"))
    assert_equal({}, places("def one; x = 1; x; end\n", "x"))
    assert_equal({}, places("def one\n  x = 1; x end\n", "x", "y"))
    assert_equal({ 1 => { 1 => %w[x untyped] } }, places("def one; x = 1\n  x end\n", "x"))
    assert_equal({}, places("def one; end; def two\n  x = 1\n  x\nend\n", "x"))
  end

  # The checker reads the body of a def with an ensure as the ensure's.
  def test_a_rescue_takes_the_note_in_the_body_and_an_ensure_in_its_last_line
    assert_equal({ 1 => { 2 => %w[x untyped] } }, places("def one\n  x = 1\n  x\nrescue\n  x\nend\n", "x"))
    assert_equal({ 1 => { 6 => %w[x untyped] } }, places("def one\n  x = 1\n  x\nensure\n  puts 1\n  puts 2\nend\n", "x"))
    assert_equal({ 1 => { 1 => %w[x untyped] } }, places("def one\n  x = 1\n  x\nensure\nend\n", "x"))
    assert_equal({ 1 => { 3 => %w[x untyped] } }, places("def one(\n  a, b\n)\nrescue\n  x = 1\nend\n", "x"))
  end

  def test_a_block_s_parameter_and_the_def_s_block_keep_the_checker_s_type
    ["[1].each { |x| x = 2 }", "[1].each { |(a, x)| x = a }", "[1].each { |a, *x| a.each { x = 1 } }", "[1].each { |a, b: 1, x: 2| x += 1 }", "[1].each { |a; x| x = 1 }", "->(x) { x ||= 2 }", "[1].each { |a = (x = 1), x| a }"].each do |code|
      assert_equal({}, places("def one\n  #{code}\n  1\nend\n", "x"), code)
      assert_equal({}, places("def one\n  #{code}\n  1\nend\n", loose: ["x"]), code)
    end
    assert_equal({}, places("def one(&x)\n  x = 1\n  x\nend\n", "x"))
    assert_equal({ 1 => { 2 => %w[x untyped] } }, places("def one(x, y = 1, *z, k:, **o, &)\n  x = 1\n  x\nend\n", "x"))
  end

  # Such a parameter is a local of its own, and holds what the checker says.
  def test_a_block_s_parameter_that_nothing_writes_leaves_the_def_s_local_its_note
    ["[1].each { |x| x }", "[1].each { |x| [2].each { |x| x } }", "[1].each { |x| foo(x) { |y| y = x } }"].each do |code|
      assert_equal([1], places("def one\n  x = 1\n  #{code}\n  1\nend\n", "x").keys, code)
    end
  end

  def test_a_write_in_a_condition_keeps_the_type_of_its_value
    ["if (x = 1) then 2 end", "2 if x = 1", "while x = nil do end", "(x = 1) && 2", "1 && (x = 1)", "nil || x = 2", "(x = 1)&.to_s", "!(x = 1)", "(x = 1).nil?",
     "Integer === (x = 1)", "case x = 1\n  when 1 then 2\n  end", "case\n  when x = 1 then 2\n  end", "(x, y = [1, 2]) ? y : 1", "if [1].any? { x = _1 } then 2 end"].each do |code|
      assert_equal({}, places("def one\n  #{code}\n  1\nend\n", "x"), code)
      assert_equal({}, places("def one\n  #{code}\n  1\nend\n", loose: ["x"]), code)
    end
  end

  # The checker keeps what the test says past a write it does not follow. A
  # local with no such write may be tested.
  def test_a_test_of_the_class_or_of_nil_leaves_the_def_out
    ["x.is_a?(Integer)", "x.kind_of?(Integer)", "x&.instance_of?(Integer)", "x.nil?", "(x).nil?", "Integer === x", "case x\n  when 1 then 2\n  end", "case x\n  in 1 then 2\n  end", "x in Integer",
     "x => Integer"].each do |code|
      assert_equal({}, places("def one\n  x = 1\n  #{code}\n  1\nend\n", "x"), code)
      assert_equal([1], places("def one\n  x = 1\n  #{code}\n  1\nend\n", loose: ["x"]).keys, code)
    end
    ["x ? 1 : 2", "x && 1", "!x", "x == 1", "x > 1", "x.empty?", "x&.size", "foo(x).nil?", "1 if x"].each do |code|
      assert_equal([1], places("def one\n  x = 1\n  #{code}\n  1\nend\n", "x").keys, code)
    end
  end

  def test_the_local_of_a_rescue_or_a_for_is_exact_where_nothing_there_writes_it
    assert_equal([1], places("def one\n  begin\n    foo\n  rescue A => x\n    x\n  rescue => x\n    x\n  end\n  1\nend\n", "x").keys)
    assert_equal({}, places("def one\n  begin\n    foo\n  rescue => x\n    bar { x = 1 }\n    x\n  end\n  1\nend\n", "x"))
    assert_equal({}, places("def one\n  x = nil\n  late = -> { x = 1 }\n  begin\n    foo\n  rescue => x\n    late.call\n    x\n  end\n  1\nend\n", "x"))
    assert_equal([1], places("def one\n  for x in [1] do x end\n  x = 2\n  1\nend\n", "x").keys)
    assert_equal({}, places("def one\n  for x in [1] do x = 2 end\n  1\nend\n", "x"))
    assert_equal({}, places("def one\n  begin\n    foo\n  rescue\n    x = 2\n    late = -> { x = 1 }\n  end\n  for x in [1]\n    late.call\n  end\n  1\nend\n", "x"))
  end

  def test_a_name_no_annotation_can_say_binding_and_an_author_s_note_leave_the_def_out
    assert_equal({}, places("def one\n  _x = 1\n  _x\nend\n", "_x"))
    assert_equal({}, places("def one\n  xé = 1\n  xé\nend\n", loose: ["xé"]))
    assert_equal({}, places("def one\n  x = 1\n  binding.local_variable_set(:x, 2)\n  x\nend\n", "x"))
    assert_equal({}, places("def one\n  # @type var x: Integer\n  x = 1\n  x\nend\n", "x"))
    assert_equal({}, places("def one(a = (x = 1))\n  x\n  x\nend\n", "*"))
    assert_equal({}, places("def one(\n", "x"))
  end

  def test_a_local_written_first_in_the_def_takes_the_type_of_its_writes
    typed = ->(text) { N.places(text, { 1 => N::Wanted.new(unfollowed: Set[:x], loose: Set.new, types: { x: "::Integer | nil" }) }).fetch(1).values.first.last }
    assert_equal "::Integer | nil", typed.("def one\n  y = 2\n  x = nil\n  [1].each { |i| x = i }\n  x\nend\n")
    [
      "def one\n  x = nil if two\n  [1].each { |i| x = i }\n  x\nend\n",
      "def one\n  [1].each { x = 3 }\n  x = nil\n  [1].each { |i| x = i }\n  x\nend\n",
      "def one\n  x = x\n  [1].each { |i| x = i }\n  x\nend\n",
      "def one\n  y = (x = nil)\n  [1].each { |i| x = i }\n  x\nend\n",
      "def one\n  x = nil\n  [1].each { |i| x = i }\n  [2].each { |x| x }\n  x\nend\n",
      "def one\n  x = nil\n  [1].each { |i| x = i }\n  [2].each { |i; x| x }\n  x\nend\n",
      "def one(x)\n  x = nil\n  [1].each { |i| x = i }\n  x\nend\n",
      "def one\n  two\n  x = nil\n  [1].each { |i| x = i }\n  x\nrescue\n  x\nend\n"
    ].each { |text| assert_equal "untyped", typed.(text), text }
  end

  def test_a_note_holds_from_the_round_that_read_it
    rounds = N::Rounds.new({ "a.rb" => "def one\n  x = 1\n  y = 2\n  [x, y]\nend\n" })
    x = wanted("x")
    both = wanted("x", "y")
    assert_empty rounds.take({ ["a.rb", 1] => x })
    assert_equal({ "a.rb" => { 2 => %w[x untyped] } }, rounds.notes)
    assert_equal [["a.rb", 1]], rounds.take({ ["a.rb", 1] => x }, rounds.notes).to_a
    # The text held no note on y yet.
    assert_empty rounds.take({ ["a.rb", 1] => both }, rounds.notes)
    assert_equal [["a.rb", 1]], rounds.take({ ["a.rb", 1] => both }, rounds.notes).to_a
    # A note that the checker did not read holds nothing.
    assert_empty rounds.take({ ["a.rb", 1] => both }, { "a.rb" => { 2 => %w[x untyped] } })
  end

  def test_a_local_that_comes_back_keeps_its_note
    rounds = N::Rounds.new({ "a.rb" => "def one\n  x = 1\n  y = 2\n  [x, y]\nend\n" })
    x = wanted("x")
    rounds.take({ ["a.rb", 1] => x })
    rounds.take({})
    assert_empty rounds.notes
    rounds.take({ ["a.rb", 1] => x })
    rounds.take({})
    assert_equal({ "a.rb" => { 2 => %w[x untyped] } }, rounds.notes)
  end

  def test_a_note_goes_once_when_it_may_hide_a_type
    rounds = N::Rounds.new({ "a.rb" => "def one\n  x = 1\n  y = 2\n  [x, y]\nend\n" })
    both = wanted("x", "y")
    refute rounds.free([["a.rb", 1, :x]]), "there is no note"
    rounds.take({ ["a.rb", 1] => both })
    assert rounds.free([["a.rb", 1, :x]])
    assert_equal({ "a.rb" => { 2 => %w[y untyped] } }, rounds.notes)
    rounds.take({ ["a.rb", 1] => both })
    refute rounds.free([["a.rb", 1, :x]]), "it came back"
    assert rounds.free([["a.rb", 1, :x], ["a.rb", 1, :y]])
    assert_equal({ "a.rb" => { 2 => %w[x untyped] } }, rounds.notes)
  end

  def test_the_note_is_a_comment_at_the_end_of_its_line
    assert_equal "def a\n  x = 1 # @type var x: untyped\n  x\nend", Sigfactory::Implements.locals("def a\n  x = 1\n  x\nend", { 2 => %w[x untyped] })
  end

  private

  def wanted(*unfollowed, loose: []) = N::Wanted.new(unfollowed: unfollowed.to_set(&:to_sym), loose: loose.to_set(&:to_sym), types: {})

  def places(text, *unfollowed, loose: [])
    line = text.lines.index { _1.include?("def one") } + 1
    N.places(text, { line => wanted(*unfollowed, loose: loose) })
  end
end
