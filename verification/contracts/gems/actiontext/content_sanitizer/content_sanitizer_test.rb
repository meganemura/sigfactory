# frozen_string_literal: true

# What the content_sanitizer contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the type itself; the
# checker holds the uses its examples name; and it stops when no conformance
# ran or the conformance saw another class.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "content_sanitizer"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class ContentSanitizerTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = {
    "app/helpers/action_text/content_helper.rb" => { gem: "actiontext-0.0.0", sha256: "f" * 64 },
    "lib/active_support/core_ext/module/attribute_accessors.rb" => { gem: "activesupport-0.0.0", sha256: "f" * 64 },
    "lib/rails/html/sanitizer.rb" => { gem: "rails-html-sanitizer-0.0.0", sha256: "f" * 64 }
  }.freeze
  SEEN = Contracts::ContentSanitizer::SEEN.transform_keys(&:to_sym)

  def test_the_signatures_stay
    text, = written("content_sanitizer", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
  end

  def test_the_checker_holds_the_uses_of_the_examples
    text, report = written("content_sanitizer", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal 1, Contracts::ContentSanitizer.probe(text, report.merge(written: true))
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("content_sanitizer", text: BEFORE)
  end

  def test_another_class_stops_the_run
    assert_raises(RuntimeError) { written("content_sanitizer", text: BEFORE, sources: SOURCES, seen: SEEN.merge(classes: %w[Loofah Loofah Loofah])) }
  end
end
