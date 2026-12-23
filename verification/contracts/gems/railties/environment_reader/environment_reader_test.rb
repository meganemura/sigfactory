# frozen_string_literal: true

# What the environment_reader contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the types itself; the
# checker holds the uses its examples name; and it stops when no conformance
# ran or the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "environment_reader"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class EnvironmentReaderTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/rails.rb" => { gem: "railties-0.0.0", sha256: "f" * 64 } }.merge(
    %w[environment_inquirer string_inquirer core_ext/object/inclusion].to_h { |path| ["lib/active_support/#{path}.rb", { gem: "activesupport-0.0.0", sha256: "f" * 64 }] }
  ).freeze
  SEEN = Contracts::EnvironmentReader::SEEN.transform_keys(&:to_sym)

  def test_the_signatures_stay
    text, = written("environment_reader", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
  end

  def test_the_checker_holds_the_uses_of_the_examples
    text, report = written("environment_reader", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal 1, Contracts::EnvironmentReader.probe(text, report.merge(written: true))
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("environment_reader", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    assert_raises(RuntimeError) { written("environment_reader", text: BEFORE, sources: SOURCES, seen: SEEN.merge(own: [true, true])) }
  end
end
