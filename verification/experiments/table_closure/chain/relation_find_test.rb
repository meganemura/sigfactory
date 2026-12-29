# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_return"

class RelationFindTest < Minitest::Test
  def setup
    producers = { "where" => [], "preload" => [] }
    @modules = {
      "Shop" => { "class" => true, "objects" => ["Shop", "ActiveRecord::Base"],
                  "itself" => ["<Shop>", "ActiveRecord::Querying"], "own" => {} },
      "Shop::ActiveRecord_Relation" => { "objects" => %w[ActiveRecord::Relation ActiveRecord::QueryMethods ActiveRecord::FinderMethods] },
      "ActiveRecord::Relation" => { "methods" => {} },
      "ActiveRecord::QueryMethods" => { "methods" => producers },
      "ActiveRecord::Querying" => { "methods" => producers },
      "ActiveRecord::FinderMethods" => { "methods" => { "find_by" => [] } }
    }
  end

  def classify(source)
    Chain::RelationFind.classify(Prism.parse(source).value.statements.body.first, @modules)
  end

  def test_producers
    assert_equal [:where, "::Shop | nil"], classify("Shop.where(open: true).find_by(id: id)")
    assert_equal [:preload, "::Shop | nil"], classify("::Shop.preload(:items).find_by(id: id)")
    %w[where where(*args) where(**args) preload].each do |expr|
      assert_equal :arguments, classify("Shop.#{expr}.find_by(id: id)")
    end
    assert_equal :arguments, classify("Shop.where(open: true).find_by(**args)")
    assert_equal :complex, classify("Shop.preload(:items)&.find_by(id: id)")
    assert_equal :indirect, classify("Shop.find_by(id: id)")
  end

  def test_overrides
    source = "Shop.preload(:items).find_by(id: id)"
    @modules["Shop"]["own"]["preload"] = []
    assert_equal :lookup, classify(source)
    @modules["Shop"]["own"].clear
    @modules["ActiveRecord::Relation"]["methods"]["find_by"] = []
    assert_equal :lookup, classify(source)
  end

  def tails(body)
    scan = Chain::QueryReturn.new
    scan.scan(Prism.parse("class Shop; def load; #{body}; end; def save; @item = load; end; end").value)
    scan.build
    scan.measure_returns(@modules, {})
  end

  def test_return_to_field
    query = "Shop.preload(:items).find_by(id: id)"
    assert_equal({ preload: 1 }, tails(query)[:origins])
    assert_equal({ absent: 1 }, tails(query)[:followers])
    assert_equal({ local_preload: 1 }, tails("x = #{query}; x")[:origins])
    assert_empty tails("x = #{query}; x ||= Shop.find(ids); x")[:origins]
    assert_empty tails("return false if closed; #{query}")[:origins]
    assert_empty tails("x = #{query}; binding; x")[:origins]
  end
end
