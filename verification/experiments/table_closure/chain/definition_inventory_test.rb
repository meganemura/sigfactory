# frozen_string_literal: true

require "minitest/autorun"
require_relative "definition_inventory"

class DefinitionInventoryTest < Minitest::Test
  def test_candidates_are_not_runtime_events
    scan = Chain::DefinitionInventory.new
    scan.scan(Prism.parse("def self.run; klass.define_method(name,handler); end; Rails.env.test?").value,"shop.rb")
    assert_equal 1,scan.items[:singleton].size
    assert_equal 1,scan.items[:deferred].size
    assert_equal 1,scan.items[:environment].size
  end
end
