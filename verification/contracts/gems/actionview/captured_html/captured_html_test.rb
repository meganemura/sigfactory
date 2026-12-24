# frozen_string_literal: true

# What the captured_html contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the types itself; the
# checker holds the uses its examples name; and it stops when no conformance
# ran or the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "captured_html"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class CapturedHtmlTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/action_view/helpers/capture_helper.rb" => { gem: "actionview-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::CapturedHtml::SEEN.transform_keys(&:to_sym)

  def test_the_signatures_stay_and_the_checker_holds_the_uses_of_the_examples
    text, report = written("captured_html", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_operator Contracts::CapturedHtml.probe(text, report.merge(written: true)), :>=, 1
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("captured_html", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    assert_raises(RuntimeError) { written("captured_html", text: BEFORE, sources: SOURCES, seen: SEEN.merge(sanitized: %w[buffer buffer String nil])) }
  end
end
