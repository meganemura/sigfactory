# frozen_string_literal: true

# What the tag elements contract does on a made-up run: it writes no
# signature, it says what the elements ask of an attribute, and it stops
# the run when the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "tag_elements"

class TagElementsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Page\nend\n"
  SOURCES = { "lib/action_view/helpers/tag_helper.rb" => { gem: "actionview-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::TagElements::SEEN.transform_keys(&:to_sym)

  def test_it_says_what_an_attribute_needs_and_writes_no_signature
    text, = written("tag_elements", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    builder = Contracts::TagElements::BUILDER
    assert_equal [["#{builder}#*", "**", %w[to_s], true, %w[safe_join]], ["#{builder}#*", "escape", [], true, []]],
      Contracts::TagElements.place.map { _1.values_at(:method, :place, :asks, :any, :calls) }
  end

  # The gem names the builder where it finds an element, so the names are one.
  def test_the_builder_is_the_one_the_gem_finds
    require_relative "../../../../../lib/sigfactory/interfaces"
    assert_equal Sigfactory::Interfaces::TAG_BUILDER, "::#{Contracts::TagElements::BUILDER}"
    assert_equal Sigfactory::Interfaces::TAG, "::#{Contracts::TagElements::TAG}#tag"
  end

  def test_another_answer_of_the_gems_stops_the_run
    seen = SEEN.merge("element title plain": { "back" => false, "to_s" => false })
    assert_raises(RuntimeError) { written("tag_elements", text: BEFORE, sources: SOURCES, seen:) }
  end
end
