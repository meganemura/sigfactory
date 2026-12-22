# frozen_string_literal: true

# What the contract gives the gem: the class of the block's argument, and
# the class whose new makes it. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "format_collectors"

class FormatCollectorsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_block_names_its_collector
    row, = Contracts::FormatCollectors.gives
    assert_equal ["ActionController::MimeResponds#respond_to", ["ActionController::MimeResponds::Collector"], true], row.values_at(:method, :makes, :closed)
    assert_match(/\{ \(::ActionController::MimeResponds::Collector\) -> untyped \}/, row.fetch(:type))
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("format_collectors", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::FormatCollectors::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
