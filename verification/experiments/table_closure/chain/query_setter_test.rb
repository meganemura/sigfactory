# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_setter"

class QuerySetterTest < Minitest::Test
  def test_domains
    modules = {}
    %w[Shop Branch].each do |name|
      owner = "#{name}::GeneratedAssociationMethods"
      modules[name] = { "class" => true, "objects" => [name, owner, "ActiveRecord::Base"], "methods" => {} }
      modules[owner] = { "methods" => { "item=" => [] } }
    end
    both = Chain::QuerySetter.domain(modules, :item=)
    assert_equal [({ 2 => 3 }), 8, 2], Chain::QuerySetter.counts([both] * 3).last
    modules["Shop"]["methods"]["item="] = []
    shadow = Chain::QuerySetter.domain(modules, :item=)
    assert_equal :other, shadow["Shop"]
    assert_equal [{ 2 => 1, 1 => 1 }, 2, 1], Chain::QuerySetter.counts([both, shadow]).last
    assert_empty Chain::QuerySetter.domain(modules, :missing=)
  end
end
