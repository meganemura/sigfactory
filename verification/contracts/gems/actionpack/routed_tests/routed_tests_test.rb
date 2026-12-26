# frozen_string_literal: true

# What the routed tests contract does on a made-up run: it writes no
# signature, it names what the gem reads through, and it stops the run
# when the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "routed_tests"

class RoutedTestsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/action_dispatch/testing/integration.rb" => { gem: "actionpack-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = { paths: Contracts::RoutedTests::PATHS }.freeze

  def test_it_names_the_test_classes_and_writes_no_signature
    text, = written("routed_tests", text: BEFORE, sources: SOURCES, seen: SEEN, parts: %i[controller])
    assert_equal BEFORE, text
    assert_equal [{ class: "ActionDispatch::IntegrationTest", by: Contracts::RoutedTests::INTEGRATION_BY },
                  { class: "ActionDispatch::Integration::Runner", by: Contracts::RoutedTests::INTEGRATION_BY },
                  { class: "ActionDispatch::SystemTestCase", by: Contracts::RoutedTests::SYSTEM_BY },
                  { class: "ActionController::TestCase", by: Contracts::RoutedTests::CONTROLLER_BY }],
                 Contracts::RoutedTests.routed_tests
  end

  # A Rails that keeps the lines of the controller tests elsewhere still
  # gives what the other kinds of test stand on.
  def test_it_needs_no_controller_test_where_the_lock_does_not_hold_its_lines
    seen = { paths: Contracts::RoutedTests::PATHS.except(Contracts::RoutedTests::CONTROLLER) }
    text, = written("routed_tests", text: BEFORE, sources: SOURCES, seen:)
    assert_equal BEFORE, text
    assert_raises(RuntimeError) { written("routed_tests", text: BEFORE, sources: SOURCES, seen:, parts: %i[controller]) }
  end

  # The gem gives the route helpers to tests of the very classes the
  # contract names.
  def test_the_classes_are_the_ones_the_gem_reads
    require_relative "../../../../../lib/sigfactory/signatures"
    assert_equal [*Sigfactory::Signatures::ROUTED_TESTS, Sigfactory::ControllerTests::TEST_CASE], Contracts::RoutedTests.routed_tests.map { _1.fetch(:class) }
  end

  def test_another_answer_of_the_gems_stops_the_run
    seen = { paths: { "ActionDispatch::IntegrationTest" => "/shelves" } }
    assert_raises(RuntimeError) { written("routed_tests", text: BEFORE, sources: SOURCES, seen:) }
  end
end
