# frozen_string_literal: true

require "test_helper"
require "sigfactory/signatures"

# What runs the public methods of a test's class: Minitest runs the tests by
# their names, with nothing passed, and calls no other method that no text
# names.
class TestClassParametersTest < Minitest::Test
  BY_NAME = "may run a public method by a name that the app's text does not hold"

  # Why a call that the checker does not read may reach each method.
  def held(superclass)
    outlines = Shop.outlines + Sigfactory::Outline.of("class ParcelTest < #{superclass}\n  def packed(size = 1) = size\n  def sent(size) = size\n  def test_all(size = 1) = size\nend\n")
    runs = outlines.last.defined_methods.map { Sigfactory::Facts::LibraryRun.new(name: _1.name, parameters: _1.parameters, place: nil) }
    writer = Sigfactory::Signatures::Writer.new(Shop.facts.with(library_runs: runs), Shop.declarations, outlines, [])
    writer.own_publics(every: true).select { _1.owner == "::ParcelTest" }.to_h { [_1.name, _1.open.to_s.include?(BY_NAME)] }
  end

  def test_the_methods_beside_the_tests
    %w[ActiveSupport::TestCase ActionDispatch::IntegrationTest ActionCable::Connection::TestCase ActionCable::Channel::TestCase Minitest::Test].each do |name|
      assert_equal({ "packed" => false, "sent" => false, "test_all" => true }, held(name), name)
    end
  end

  # A class that no list names may run any of them.
  def test_a_class_of_another_library
    assert_equal({ "packed" => true, "sent" => true, "test_all" => true }, held("Parcels::TestCase"))
  end
end
