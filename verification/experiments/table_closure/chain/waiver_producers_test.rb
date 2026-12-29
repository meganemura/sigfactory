# frozen_string_literal: true

require "minitest/autorun"
require_relative "waiver_producers"

class WaiverProducersTest < Minitest::Test
  def test_missing_source_and_alias_are_unknown
    root = "external:" + JSON.generate([["::Shop",true,"cart"],nil])
    [nil,0,["/runbox/app/shop.rb",1,"basket"]].each do |info|
      modules = {"Shop"=>{"own"=>{"cart"=>info}}}
      assert_equal [:unknown,:unknown], Chain::WaiverProducers.inspect_root(root,modules,".",".")
    end
  end
end
