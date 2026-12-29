# frozen_string_literal: true

require "minitest/autorun"
require_relative "path_finder"

class PathFinderTest < Minitest::Test
  def setup
    @tree = Prism.parse(<<~RUBY).value
      class ShopsController
        def show
          @shop = Shop.find(params[:id])
        end
      end
    RUBY
    @routes = Prism.parse("Shop.routes.draw do; resources :shops, only: [:show]; end").value
    @modules = {
      "ShopsController" => { "class" => true, "objects" => ["ShopsController"],
                             "methods" => { "show" => ["/app/shop.rb"] } },
      "Shop" => { "objects" => ["Shop", "ActiveRecord::Base"], "own" => {},
                  "itself" => %w[<Shop> ActiveRecord::Core::ClassMethods ActiveRecord::Querying] },
      "Shop::ActiveRecord_Relation" => { "objects" => ["ActiveRecord::FinderMethods"] }
    }
    %w[ActiveRecord::Core::ClassMethods ActiveRecord::Querying ActiveRecord::FinderMethods].each do |name|
      @modules[name] = { "methods" => { "find" => [] } }
    end
  end

  def measure
    scan = Chain::PathFinder.new
    scan.scan(@tree)
    scan.measure_finders(@tree, @routes, @modules, {})
  end

  def test_lookup
    assert_equal({ sites: { [:supported, :model] => 1 }, target_checks: { absent: 1 } }, measure)
    @modules["Shop"]["own"]["find"] = []
    assert_equal({ [:supported, :override] => 1 }, measure[:sites])
    @modules["Shop"]["own"].clear
    @modules.delete("ActiveRecord::Querying")
    assert_empty measure[:target_checks]
  end

  def test_action_gap
    @modules["ShopsController"]["methods"].clear
    assert_empty measure[:target_checks]
  end
end
