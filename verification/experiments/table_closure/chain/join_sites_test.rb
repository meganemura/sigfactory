# frozen_string_literal: true

require "minitest/autorun"
require_relative "join_sites"

class JoinSitesTest < Minitest::Test
  def test_exit
    {"x || y"=>:tail,"return x if ok; y"=>:early,"x rescue y"=>:exception,
     "x; rescue; y"=>:non_statement}.each do |body,kind|
      node = Prism.parse("def item; #{body}; end").value.statements.body.first
      assert_equal kind,Chain::JoinSites.position(node)
    end
  end
end
