# frozen_string_literal: true

require "minitest/autorun"
require_relative "relation"

class RelationTest < Minitest::Test
  def setup
    @modules = {}
    %w[Shop Sale].each do |name|
      @modules[name] = { "class" => true, "objects" => [name, "ActiveRecord::Base"],
                         "itself" => ["<#{name}>", "ActiveRecord::Querying"], "own" => {} }
      @modules["#{name}::ActiveRecord_Relation"] = {
        "objects" => ["ActiveRecord::Relation", "ActiveRecord::FinderMethods", "ActiveRecord::QueryMethods"]
      }
    end
    @modules["ActiveRecord::Relation"] = { "methods" => {} }
    @modules["ActiveRecord::Querying"] = { "methods" => { "where" => 0 } }
    @modules["ActiveRecord::FinderMethods"] = { "methods" => { "first" => 0 } }
    @modules["ActiveRecord::QueryMethods"] = { "methods" => { "where" => 0 } }
  end

  def scan(modes = [])
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def item = Shop.where(active: true).first
        def choose = ready ? Shop.where(active: true).first : Sale.where(active: true).first
        def limit = Shop.where(active: true).first(2)
        def empty = Shop.where.first
        def indirect(x) = x.where(active: true).first
      end
    RUBY
    trial = Chain::Relation.new(@modules).initialize_mode([:branch] + modes)
    trial.scan(tree)
    trial.build
    trial.close({})
  end

  def test_model_or_nil
    table = scan
    assert_equal ["m:::Shop#item"], table.keys
    assert_equal "::Shop | nil", table.values.first.type
    assert_equal "::Sale | ::Shop | nil", scan([:union]).fetch("m:::Shop#choose").type
  end

  def test_overrides_and_missing_entries
    @modules["Shop"]["own"]["where"] = 0
    assert_empty scan
    @modules["Shop"]["own"].clear
    @modules["Shop::ActiveRecord_Relation"]["objects"].unshift("Missing")
    assert_empty scan
  end
end
