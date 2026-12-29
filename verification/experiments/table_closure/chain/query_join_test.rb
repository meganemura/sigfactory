# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_join"

class QueryJoinTest < Minitest::Test
  def setup
    @reader = "Shop::GeneratedAssociationMethods"
    @modules = {
      "Shop" => { "class" => true, "objects" => ["Shop", @reader, "ActiveRecord::Base"], "methods" => {} },
      @reader => { "methods" => { "items" => [] } },
      "Item" => { "objects" => ["Item", "ActiveRecord::Base"] },
      "ActiveRecord::FinderMethods" => { "methods" => { "find_by" => [] } }
    }
    %w[Associations_CollectionProxy AssociationRelation].each do |suffix|
      @modules["Item::ActiveRecord_#{suffix}"] = { "objects" => ["ActiveRecord::FinderMethods"] }
    end
  end

  def association(args = 'class_name: "Item"')
    tree = Prism.parse("class Shop; has_many :items, #{args}; end").value
    Chain::QueryJoin.association(tree, [@reader, :items], @modules)
  end

  def test_static_target
    assert_equal "::Item | nil", association
    assert_nil association('class_name: target')
    assert_nil association('class_name: "Item", through: :other')
    assert_nil association('class_name: "Item", **options')
    assert_nil association('class_name: "Item"; has_one :items')
    @modules.delete("Item::ActiveRecord_AssociationRelation")
    assert_nil association
  end

  def test_subclass_override
    @modules["Branch"] = { "class" => true, "objects" => ["Branch", "Shop", @reader], "methods" => { "items" => [] } }
    assert_nil association
  end
end
