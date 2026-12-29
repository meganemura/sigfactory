# frozen_string_literal: true

require "minitest/autorun"
require_relative "family_grants"

class FamilyGrantsTest < Minitest::Test
  def test_paid_targets_and_granted_followers_are_not_extra_gains
    g = Chain::Graph.new
    g.add("m:price",:return,stop: :unknown)
    g.add("m:total",:return,source:"m:price")
    g.add("p:tax",:input,stop: :unknown)
    g.add("v:cost",:store,source:"m:total")
    g.add("v:cost",:store,source:"p:tax")
    args = [Chain::Minimum.new(g),g.rows.keys.to_set,Set["p:tax"]]
    assert_equal [Set["m:price","m:total"],Set["v:cost"],Set.new],Chain::FamilyGrants.split(*args,["m:"])
    args[2].clear
    assert_equal [Set["m:price","m:total"],Set.new,Set["p:tax","v:cost"]],Chain::FamilyGrants.split(*args,["m:"])
  end
end
