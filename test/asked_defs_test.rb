# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/checker/asked_defs"

# The text Steep reads when it is asked about a few refused calls: every
# line and column is where it was, and only a def with no such call is blank.
class AskedDefsTest < Minitest::Test
  include Hegel::Syntax::Methods

  # Each def is its lines, with a mark in what a cut takes away.
  PIECES = [
    "def plain(a)\n  INSIDE + a\nend\n",
    "def bare\n  INSIDE\nend\n",
    "def quiet; INSIDE; end\n",
    "private def said(a, k: {}) INSIDE end\n",
    "def long(a,\n         b = 1)\n  INSIDE\nrescue\n  b\nensure\n  a\nend\n",
    "def no_parens a, b\n  INSIDE\nend\n",
    "def letters; \"あい\#{INSIDE}\"; end; puts 1\n",
    "def text\n  call(<<~A, <<~B)\n    INSIDE\n  A\n    あ \#{INSIDE}\n  B\nend\n",
    "def self.outer\n  define_method(:x) { INSIDE }\nend\n",
    "def windows\r\n  INSIDE\r\nend\r\n"
  ].freeze
  # What no cut touches.
  KEPT = ["x = KEPT\n", "def short = KEPT\n", "def empty\nend\n", "scope :a, -> { KEPT }\n", "# KEPT end\n"].freeze

  def test_a_cut_moves_nothing_and_takes_only_the_defs_with_no_asked_line
    Hegel.test(test_cases: 200, seed: 20) do |tc|
      pieces = Array.new(tc.draw(integers(min_value: 1, max_value: 6))) { tc.draw(sampled_from(PIECES + KEPT)) }
      asked = pieces.map { tc.draw(booleans) }
      line = 2
      lines = pieces.zip(asked).filter_map do |piece, one|
        first = line
        line += piece.count("\n")
        tc.draw(integers(min_value: first, max_value: line - 1)) if one
      end
      cut = Sigfactory::AskedDefs.only("class Shop\n#{pieces.join}end\n", lines)
      assert Prism.parse_success?(cut), cut
      rows = cut.lines
      assert_equal ["class Shop\n", "end\n"], [rows.shift, rows.pop]
      pieces.zip(asked).each do |piece, one|
        after = rows.shift(piece.count("\n")).join
        if one || KEPT.include?(piece)
          assert_equal piece, after
        else
          refute_includes after, "INSIDE"
          assert_equal piece.lines.map(&:size), after.lines.map(&:size)
        end
      end
    end
  end

  # The two defs are checked apart, so one inside the other goes too.
  def test_a_def_inside_an_asked_one_is_cut_on_its_own
    text = "def outer\n  one\n  def inner\n    two\n  end\nend\n"
    assert_equal text.sub("two", "   "), Sigfactory::AskedDefs.only(text, [2])
    assert_equal text, Sigfactory::AskedDefs.only(text, [4])
  end

  def test_a_cut_must_not_separate_a_heredoc_from_its_body
    header = "def probe(name = <<~A)\nitem = 1\nA\n  name\nend\n"
    assert_equal header, Sigfactory::AskedDefs.only(header, [])

    ["<<~TXT", "<<~'TXT'", "<<~`TXT`"].product(["price = input", 'price = #{input}'], ["\n", "\r\n"]).each do |opening, body, newline|
      text = ["def off; #{opening}; end", body, "TXT", "cost(price)", "def unrelated; INSIDE; end", ""].join(newline)
      assert Prism.parse_success?(text)
      cut = Sigfactory::AskedDefs.only(text, [4])
      assert_equal text.lines.take(4), cut.lines.take(4)
      refute_includes cut, "INSIDE"
    end
  end

  # A heredoc opened before the def has its text inside it, and a text with
  # such a comment says what counts for other lines.
  def test_a_text_it_is_not_sure_of_stays_whole
    ["call <<~A, def one\n  text\nA\n  1\nend\n", "def one\n  1 # steep:ignore\nend\n", "def one\n  (\nend\n", "def one\n  '\xff'\nend\n"].each do |text|
      assert_equal text, Sigfactory::AskedDefs.only(text, [])
    end
  end
end
