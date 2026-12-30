# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_replay"

class ProductReplayTest < Minitest::Test
  Row = Data.define(:owner,:name,:singleton,:method,:parameter,:type,:reason)
  Ledger = Data.define(:methods,:variables,:parameters)
  CALL = "m:::Shop#buy"
  FIELD = "v:::Shop@item"
  PARAM = "p:::Shop#buy(item)"
  ITEM = "::Item"

  def setup
    @call = Row.new("::Shop","buy",false,"buy","item",nil,"missing")
    @field = @call.with(name: "@item")
    @ledger = Ledger.new([@call],[@field],[@call])
    @replay = Chain::ProductReplay.new([CALL,FIELD,PARAM].to_h { |id| [id,ITEM] })
  end

  def test_conditional_overlay_only_reaches_writer
    writer = Class.new do
      def files_for(decisions,hypotheses: []) = [decisions,hypotheses]
    end
    writer.prepend(@replay.hook)
    overlay,options = writer.new.files_for(@ledger,hypotheses: [:one])
    assert_equal [:one],options
    assert_equal [ITEM]*3,overlay.to_h.values.flatten.map(&:type)
    assert_equal [nil]*3,@ledger.to_h.values.flatten.map(&:type)
    assert_equal [CALL,FIELD,PARAM],@replay.seen.keys
  end

  def test_wrong_owner_side_and_ambiguous_rows
    other = @ledger.with(methods: [@call.with(singleton: true),@call.with(owner: "::Other")],
      variables: [@field,@field],parameters: [@call.with(type: "::String")])
    assert_equal other,@replay.overlay(other)
    assert_equal [FIELD,PARAM],@replay.conflicts.keys
    assert_empty @replay.seen
  end

  def test_placeholders
    ["::Array[untyped]","::Object","top","void",[:decision,1]].each do |type|
      assert_raises(ArgumentError) { Chain::ProductReplay.new(CALL=>type) }
    end
  end
end
