# frozen_string_literal: true

require "minitest/autorun"
require_relative "ancestor_entries"

class AncestorEntriesTest < Minitest::Test
  def test_only_search_after_owner_and_preserve_gap
    modules = {"Shop"=>{"itself"=>["Wrapper","<Shop>","<Base>"],"own"=>{"sell"=>nil}},
               "Wrapper"=>{"methods"=>{"sell"=>nil}}}
    lookup = -> { Chain::AncestorEntries.lookup(modules,"p:::Shop#self.sell(x)") }
    assert_equal :gap,lookup.call
    modules["Base"] = {"own"=>{"sell"=>["/runbox/gems/base.rb"]}}
    assert_equal :gem,lookup.call
    modules["Base"]["own"]["sell"] = nil
    assert_equal :opaque,lookup.call
    modules["Base"]["own"].clear
    assert_equal :absent,lookup.call
  end
end
