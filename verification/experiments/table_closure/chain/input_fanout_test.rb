# frozen_string_literal: true

require "minitest/autorun"
require_relative "input_fanout"

class InputFanoutTest < Minitest::Test
  def test_joint_inputs_and_bound_against_every_subset
    a,b,c,d = (1..4).map { |i| [0,:entry,i] }
    needs = {x:[a],y:[a],z:[b],u:[a,b],v:[b,c],w:[c,d]}
    uses = Hash.new { |h,k| h[k] = Set.new }
    needs.each { |id,keys| keys.each { |key| uses[key] << id } }
    (0..needs.size).each do |n|
      groups,histogram,bound = Chain::InputFanout.audit(needs,uses,n)
      assert_equal({2=>1,1=>1},histogram)
      assert_equal Set[:u],groups[:solo_pool]
      assert_equal Set[:v],groups[:mixed_pool]
      assert_equal Set[:w],groups[:joint_pool]
      needs.keys.combination(n) do |ids|
        assert_operator bound,:<=,ids.flat_map { |id| needs[id] }.uniq.size
      end
    end
  end
end
