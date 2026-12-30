# frozen_string_literal: true

# What the turbo_elements contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the types itself; the
# checker holds the uses its examples name; and it stops when no conformance
# ran or the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "turbo_elements"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class TurboElementsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "app/helpers/turbo/frames_helper.rb" => { gem: "turbo-rails-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::TurboElements::SEEN.transform_keys(&:to_sym)

  def test_the_signatures_stay_and_the_checker_holds_the_uses_of_the_examples
    text, report = written("turbo_elements", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_operator Contracts::TurboElements.probe(text, report.merge(written: true)), :>=, 1
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("turbo_elements", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    assert_raises(RuntimeError) { written("turbo_elements", text: BEFORE, sources: SOURCES, seen: SEEN.merge(source: "String")) }
  end

  # "buffer" is the conformance's word for an ActiveSupport::SafeBuffer.
  def test_the_shipped_types_hold_what_the_conformance_saw
    kinds = ->(given) { Array(given).map { _1.sub("buffer", "ActiveSupport::SafeBuffer") } }
    assert_shipped_type_holds "turbo_elements", "Turbo::FramesHelper#turbo_frame_tag", kinds.(SEEN[:frames])
    assert_shipped_type_holds "turbo_elements", "Turbo::Streams::ActionHelper#turbo_stream_action_tag", kinds.(SEEN[:actions])
    assert_shipped_type_holds "turbo_elements", "Turbo::Streams::ActionHelper#turbo_stream_refresh_tag", kinds.(SEEN[:refresh])
    assert_shipped_type_holds "turbo_elements", "Turbo::StreamsHelper#turbo_stream_from", kinds.(SEEN[:source])
  end
end
