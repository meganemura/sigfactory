# frozen_string_literal: true

require "minitest/autorun"
require_relative "scope_joint"

class ScopeJointTest < Minitest::Test
  def classify(body, override = false)
    tree = Prism.parse("class Shop; scope :open_now, -> { #{body} }; end").value
    producer = Prism.parse("Shop.open_now").value.statements.body.first
    modules = {
      "Shop" => { "objects" => ["Shop", "ActiveRecord::Base"], "itself" => ["<Shop>"],
                  "own" => { "open_now" => ["/gems/active_record/scoping/named.rb", 1, "open_now"] } },
      "Shop::ActiveRecord_Relation" => { "objects" => %w[ActiveRecord::QueryMethods ActiveRecord::FinderMethods] },
      "ActiveRecord::QueryMethods" => { "methods" => { "where" => [] } },
      "ActiveRecord::FinderMethods" => { "methods" => { "find" => [] } }
    }
    modules["ActiveRecord::QueryMethods"]["methods"]["find"] = [] if override
    Chain::ScopeJoint.scope_kind(tree, producer, modules)
  end

  def test_filter_boundary
    assert_equal :filter, classify("where(open: true)")
    assert_equal :named, classify("Other.where(open: true)")
    assert_equal :named, classify("where(**opts)")
    assert_equal :named, classify("where(open: true); Other.all")
    assert_nil classify("where(open: true)", true)
  end
end
