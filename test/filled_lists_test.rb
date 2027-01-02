# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/filled_lists"

# Which lists that start empty get a note, what it says, and when it goes.
class FilledListsTest < Minitest::Test
  F = Sigfactory::FilledLists

  def source(body, def_line: "def go")
    "class Shelf\n  #{def_line}\n#{body.gsub(/^(?=.)/, "    ")}\n  end\nend\n"
  end

  def names(body, **) = F.of("a.rb", source(body, **)).map { _1.write.name }

  def call(line, *types, name: "<<", spread: nil)
    Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: "typed", receiver: "lvar", receiver_type: "::Array[untyped]", reached: ["::Array##{name}"],
                                     arguments: types.map { ["send", _1] }, keywords: {}, spread:)
  end

  # The notes after each round, for the calls of each.
  def notes(body, *rounds, doubted: [], taken: {})
    filled = F.new({ "a.rb" => source(body) })
    rounds.each_with_index.map do |calls, round|
      filled.read(calls, ->(_) { doubted.include?(round) }, taken)
      filled.lines.fetch("a.rb", {})
    end
  end

  def test_a_local_that_one_statement_sets_before_anything_names_it
    assert_equal [:rows], names("rows = []\nrows << 1\nrows")
    assert_equal [:rows], names("rows = []\n3.times { rows.push(1) }\nrows")
    assert_equal %i[rows more], names("rows = []\nmore = []\nrows << 1\nmore << 2")
  end

  def test_a_list_that_the_rule_leaves_alone
    { "nothing goes in" => "rows = []\nrows",
      "another write" => "rows = []\nrows << 1\nrows = []",
      "a write in a block" => "rows = []\nrows << 1\n3.times { rows = nil }",
      "a write under a condition" => "if ready\n  rows = []\n  rows << 1\nend",
      "named before" => "3.times { rows&.first }\nrows ||= nil\nrows = []\nrows << 1",
      "a block's own name" => "rows = []\nrows << 1\n[[2]].each { |rows| rows << 3 }",
      "a place past the end" => "rows = []\nrows << 1\nrows[3] = 2",
      "a place past the end, by insert" => "rows = []\nrows << 1\nrows.insert(3, 2)",
      "the author's own note" => "rows = [] # @type var rows: Array[Integer]\nrows << 1",
      "code that reads the frame" => "rows = []\nrows << 1\nbinding" }.each { |why, body| assert_empty names(body), why }
  end

  def test_the_note_says_what_every_store_was_given
    body = "rows = []\nrows << 1\nrows << 2\nrows"
    assert_equal [{ 3 => ["rows", "::Array[::Integer]"] }], notes(body, [call(4, "::Integer"), call(5, "::Integer")])
    assert_equal [{ 3 => ["rows", "::Array[::Integer | ::String]"] }], notes(body, [call(4, "::Integer"), call(5, "\"b\"")])
    assert_equal [{ 3 => ["rows", "::Array[::Integer | nil]"] }], notes(body, [call(4, "::Integer"), call(5, "nil")])
  end

  def test_a_store_that_says_too_little_gives_no_note
    body = "rows = []\nrows << 1\nrows << 2\nrows"
    ["untyped", "::Hash[::Symbol, untyped]", "void", "top", "self", "instance"].each do |type|
      assert_equal [{}], notes(body, [call(4, "::Integer"), call(5, type)]), type
    end
    assert_equal [{}], notes(body, [call(4, "::Integer")]), "the checker said nothing of one"
    assert_equal [{}], notes(body, [call(4, "::Integer"), call(5, spread: "::Array[::Integer]")]), "a splat"
    assert_equal [{}], notes(body, [call(4, "::Integer"), call(4, "::String"), call(5, "::Integer")]), "two calls that a line and a name do not tell apart"
  end

  def test_a_doubt_takes_the_note_away_for_good
    body = "rows = []\nrows << 1\nrows"
    given = [call(4, "::Integer")]
    note = { 3 => ["rows", "::Array[::Integer]"] }
    # The doubt of the first round is the one that every such list has: no
    # check has read a note yet.
    assert_equal [note, {}, {}], notes(body, given, given, given, doubted: [0, 1])
  end

  def test_a_store_that_gains_another_type_gets_a_new_note
    body = "rows = []\nrows << 1\nrows"
    notes = notes(body, [call(4, "::Integer")], [call(4, "::String")], [call(4, "::String")], doubted: [1])
    assert_equal [["rows", "::Array[::Integer]"], nil, nil], notes.map { _1[3] }, "the types of the round that doubted it"
    notes = notes(body, [call(4, "::Integer")], [call(4, "::String")])
    assert_equal ["rows", "::Array[::String]"], notes.last[3]
  end

  def test_a_list_whose_types_never_settle_gets_no_more_notes
    body = "rows = []\nrows << 1\nrows"
    rounds = Array.new(12) { |i| [call(4, "::Row#{i}")] }
    assert_empty notes(body, *rounds, doubted: (0...12).to_a).last
  end

  def test_a_note_takes_a_line_that_no_other_note_has
    body = "rows = []\nrows << 1\nrows"
    given = [call(4, "::Integer")]
    assert_equal [4], notes(body, given, taken: { "a.rb" => { 3 => ["other", "untyped"] } }).first.keys
    assert_equal [3], notes(body, given, taken: { "a.rb" => { 3 => ["rows", "untyped"] } }).first.keys
  end

  # The caller checks again as long as the notes change.
  def test_the_answer_is_whether_the_notes_changed
    filled = F.new({ "a.rb" => source("rows = []\nrows << 1\nrows") })
    given = [call(4, "::Integer")]
    none = ->(_) { false }
    assert_equal [true, false, false], Array.new(3) { filled.read(given, none, {}) }
    assert_equal true, filled.read(given, ->(_) { true }, {})
    assert_empty filled.noted
    assert_equal false, F.new({ "a.rb" => "def go = 1\n" }).read(given, none, {})
  end

  def test_the_writes_that_a_note_speaks_of
    filled = F.new({ "a.rb" => source("rows = []\nrows << 1\nrows") })
    assert_empty filled.noted
    filled.read([call(4, "::Integer")], ->(_) { false }, {})
    assert_equal Set[["a.rb", 3, 4]], filled.noted
  end

  def test_a_def_with_too_few_free_lines_gets_no_note
    assert_equal [{}], notes("rows = []\nrows << 1\nrows", [call(4, "::Integer")], taken: { "a.rb" => { 3 => %w[a untyped], 4 => %w[b untyped], 5 => %w[c untyped], 2 => %w[d untyped] } })
  end

  def test_a_text_that_does_not_parse_has_no_lists
    assert_empty F.of("a.rb", "class Shelf\n  def go\n    rows = []\n    rows << 1\n")
  end

  def test_a_note_of_another_rule_on_the_same_name_makes_way
    filled = F.new({ "a.rb" => source("rows = []\nrows << 1\nrows") })
    filled.read([call(4, "::Integer")], ->(_) { true }, {})
    others = { "a.rb" => { 4 => ["more", "::Array[untyped]"], 5 => ["rows", "::Array[untyped]"], 9 => ["rows", "untyped"] }, "b.rb" => { 2 => ["rows", "untyped"] } }
    merged = filled.with(others)
    assert_equal({ 4 => ["more", "::Array[untyped]"], 3 => ["rows", "::Array[::Integer]"], 9 => ["rows", "untyped"] }, merged["a.rb"])
    assert_equal others["b.rb"], merged["b.rb"]
  end
end
