# frozen_string_literal: true

require "minitest/autorun"
require_relative "downstream_paths"

class DownstreamPathsTest < Minitest::Test
  def test_same_root_is_not_same_request
    paths = [["root",0],["root",1]]
    keys = ['review:["a",0,0]','review:["a",0,1]']
    assert_equal :same_request,Chain::DownstreamPaths.classify(Set["root"],paths,keys)
    keys[1] = 'review:["a",1,1]'
    assert_equal :different_request,Chain::DownstreamPaths.classify(Set["root"],paths,keys)
    paths[1] = [nil,:memo]
    assert_equal :other,Chain::DownstreamPaths.classify(Set["root"],paths,keys)
  end
end
