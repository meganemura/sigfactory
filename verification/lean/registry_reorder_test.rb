# frozen_string_literal: true

require_relative "../../test/test_helper"
require "hegel"
require_relative "selection"

class RegistryReorderTest < Minitest::Test
  include Hegel::Syntax::Methods
  include VerifiedGeneration

  def test_swapping_second_and_third_update_overloads_fails_at_registry_shape
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    files = writer.files
    key = "Comment#update"

    altered = files.transform_values do |text|
      next text unless text.match?(/^class ::Comment\b/)

      text.sub(/^(  def update: [^\n]+\n)( +\| \(\{ [^\n]+\n)( +\| [^\n]+\n)/) { "#{$1}#{$3}#{$2}" }
    end

    before_all = definitions(files, nil)
    after_all = definitions(altered, nil)
    before = before_all.fetch(key).fetch(0)
    after = after_all.fetch(key).fetch(0)

    # Keywords, record, hash, and the request parameters arm.
    assert_equal 4, before.size
    assert_equal [before[0], before[2], before[1], before[3]], after

    return_types = ->(arms) do
      arms.map { RBS::Parser.parse_method_type(_1, require_eof: true).type.return_type.to_s }
    end
    assert_equal return_types.call(before), return_types.call(after)
    assert_equal before_all.except(key), after_all.except(key)

    report = compare(writer)
    assert_includes report.fetch(:verified), key

    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryShape.checkAll"
    refute_includes error.message, "RegistryResults.checkOn"
    refute_includes error.message, "RecordEmission.checkOn"
    refute_includes error.message, "Emission.checks"
    refute_includes error.message, "RBS::ParsingError"
  end
end
