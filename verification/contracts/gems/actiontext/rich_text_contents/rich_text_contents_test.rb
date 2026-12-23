# frozen_string_literal: true

# What the rich_text_contents contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the types itself, and it
# stops when no conformance ran or the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "rich_text_contents"

class RichTextContentsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Letter\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/action_text/serialization.rb" => { gem: "actiontext-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::RichTextContents::SEEN

  def test_the_signatures_stay
    text, = written("rich_text_contents", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("rich_text_contents", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    assert_raises(RuntimeError) { written("rich_text_contents", text: BEFORE, sources: SOURCES, seen: { rows: SEEN[:rows].merge("text" => %w[NilClass Integer]) }) }
  end
end
