# frozen_string_literal: true

require "minitest/autorun"
require_relative "replay_delta"

class ReplayDeltaTest < Minitest::Test
  def test_inputs
    proof = Chain::ProductBaseline::Proof
    rows = {shop: proof.new(Set["::Shop"],nil,nil,nil),
      item: proof.new(Set["::Item",[:decision,1]],nil,nil,nil)}
    assert_equal({shop: "(::Shop)"},Chain::ReplayDelta.inputs(rows))
  end

  def test_only_new_named_answers_are_candidates
    ids = Set.new(1..8)
    original = ids.to_h { |id| [id,[:untyped,nil]] }
    trial = ids.to_h { |id| [id,[:typed,"::Shop"]] }
    trial[6] = [:typed,"::Object"]
    trial[7] = [:interface,nil]
    trial[8] = [:void,nil]
    options = {targets: ids,seeds: Set[1],paid: Set[2],reached: Set[1,3],named: ids - [5]}
    assert_equal %i[input paid already candidate outside excluded interface void],
      Chain::ReplayDelta.compare(original,original,trial,**options).values
    assert_raises(RuntimeError) { Chain::ReplayDelta.compare(original,trial,trial,**options) }
  end
end
