# frozen_string_literal: true

require "minitest/autorun"
require_relative "replay_dispatch"

class ReplayDispatchTest < Minitest::Test
  def setup
    @table = {"constants"=>[],"modules"=>{
      "Shop"=>{"objects"=>["Shop"],"methods"=>{"open?"=>0}},
      "Item"=>{"objects"=>["Item"],"methods"=>{"price"=>0}},
      "Integer"=>{"objects"=>["Integer"],"methods"=>{"round"=>0}}
    }}
  end

  def covered?(text,type,late: Set.new,signature: "::Integer")
    dispatch = Chain::ReplayDispatch.new(@table,late)
    dispatch.instance_variable_set(:@stable,{["Item","price"]=>signature})
    call = Prism.parse("def buy(item); #{text}; end").value.statements.body.first.body.body.first
    dispatch.covered?(call,"::Shop",type)
  end

  def test_known_and_unknown_alternatives
    assert covered?("open?","::Item")
    assert covered?("item&.price","::Item | nil")
    refute covered?("item.price","::Item | nil")
    refute covered?("item.price","::Item | untyped")
    refute covered?("item.price","::Item",late: Set[["Item","price"]])
  end

  def test_intermediate_result_requires_stable_signature
    assert covered?("item.price.round","::Item")
    refute covered?("item.price.round","::Item",signature: nil)
    refute covered?("item&.price.round","::Item | nil")
  end
end
