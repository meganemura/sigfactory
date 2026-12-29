# frozen_string_literal: true

require "minitest/autorun"
require_relative "gem_incoming"

class GemIncomingTest < Minitest::Test
  def test_only_indexed_gem_ruby
    file = "/runbox/gems/shop.rb"
    methods = {"f"=>[file,1,"f"],"g"=>0,"h"=>nil,"i"=>["/runbox/app/shop.rb",1,"i"]}
    assert_equal [file], Chain::GemIncoming.paths({"Shop"=>{"methods"=>methods,"own"=>methods}})
  end
end
