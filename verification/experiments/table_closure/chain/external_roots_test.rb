# frozen_string_literal: true

require "minitest/autorun"
require_relative "external_roots"

class ExternalRootsTest < Minitest::Test
  def test_version_and_owner
    token = "external:" + JSON.generate([["::Shop",false,"price"],nil])
    info = ["/bundle/gems/shop-1/lib/shop.rb",8,"price"]
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"price"=>info}}}
    first = Chain::ExternalRoots.origin(table,token)
    assert_equal :gem,first.first
    info[0] = "/bundle/gems/shop-2/lib/shop.rb"
    refute_equal first,Chain::ExternalRoots.origin(table,token)
    info[2] = "other"
    assert_equal [:unknown],Chain::ExternalRoots.origin(table,token)
  end
end
