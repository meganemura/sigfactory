# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_path_residue"

class GuardPathResidueTest < Minitest::Test
  def test_same_reader_does_not_cover_another_occurrence
    request = ["external:shop",nil,nil,nil,1,%w[price round]]
    first,later = Chain::PathPrice.keys("sale",0,request,false).map { |key| [0,:reviews,key] }
    other = [0,:reviews,Chain::PathPrice.keys("sale",1,request,false).last]
    contract = [0,:contracts,request.first]
    needs = {a:[first,later],b:[first,contract],c:[first,other],
             d:[first,later,contract],e:[contract],f:[first,[1,:contracts,request.first]]}
    groups = Chain::GuardPathResidue.audit(needs,{first=>request})
    assert_equal Set[:a,:b,:c,:d,:f],groups[:affected]
    assert_empty groups[:first_only]
    assert_equal Set[:a],groups[:whole_path]
    assert_equal Set[:b],groups[:first_and_reader]
    assert_equal Set[:a,:b,:d],groups[:whole_path_and_reader]
    assert_equal Set[:c],groups[[:other,:reviews]]
    assert_equal Set[:f],groups[[:other,:contracts]]
  end
end
