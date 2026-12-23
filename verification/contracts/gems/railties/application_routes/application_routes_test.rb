# frozen_string_literal: true

# What the application_routes contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the types itself; the
# checker holds the uses its examples name; and it stops when no conformance
# ran or the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "application_routes"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class ApplicationRoutesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::ParcelsController\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/rails/engine.rb" => { gem: "railties-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::ApplicationRoutes::SEEN.transform_keys(&:to_sym)

  def test_the_signatures_stay
    text, = written("application_routes", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
  end

  def test_the_checker_holds_the_uses_of_the_examples
    text, report = written("application_routes", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal 1, Contracts::ApplicationRoutes.probe(text, report.merge(written: true))
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("application_routes", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    assert_raises(RuntimeError) { written("application_routes", text: BEFORE, sources: SOURCES, seen: SEEN.merge(path: "Integer")) }
  end
end
