# frozen_string_literal: true

# What the HTML results contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the types itself; the
# checker holds the uses its examples name; and it stops when no
# conformance ran or the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "html_results"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class HtmlResultsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "module ::OrdersHelper\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/action_view/helpers/tag_helper.rb" => { gem: "actionview-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::HtmlResults::SEEN.transform_keys(&:to_sym)
  def test_only_the_helpers_that_capture_without_arguments_use_an_empty_block_signature

    types = Contracts::HtmlResults::TYPES
    %w[content_tag link_to button_tag button_to].each do |name|
      assert_includes types.find { |key, _| key.end_with?("##{name}") }.last, "?{ () -> untyped }"
    end
    assert_includes types.fetch("#{Contracts::HtmlResults::BUILDER}#%{element}"), "?{ (untyped) -> untyped }"
  end

  def test_the_signatures_stay
    text, = written("html_results", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
  end

  def test_the_checker_holds_the_uses_of_the_examples
    text, report = written("html_results", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal 4, Contracts::HtmlResults.probe(text, report.merge(written: true))
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("html_results", text: BEFORE)
  end

  def test_a_link_that_gives_another_value_stops_the_run
    seen = SEEN.merge(link_to: %w[buffer String])
    assert_raises(RuntimeError) { written("html_results", text: BEFORE, sources: SOURCES, seen:) }
  end
end
