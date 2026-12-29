# frozen_string_literal: true

require "minitest/autorun"
require_relative "allocation_joint"

class AllocationJointTest < Minitest::Test
  def test_incomparable_minima
    tables = { [] => {}, [:new] => { x: true }, [:path] => {},
               [:creation, :path] => { x: true }, [:new, :path] => { x: true } }
    assert_equal [[:new], [:creation, :path]], Chain::AllocationJoint.minima(tables, :x)
    assert_empty Chain::AllocationJoint.minima(tables, :missing)
  end

  def test_three_sources
    tree = Prism.parse(<<~RUBY).value
      class ShopsController
        def new
          @shop = Shop.new
        end
        def create
          @shop = Shop.create!(attributes)
        end
        def show
          @shop = Shop.find(params[:id])
        end
      end
    RUBY
    routes = Prism.parse("Shop.routes.draw do; resources :shops; end").value
    chain = %w[ActiveRecord::Inheritance::ClassMethods ActiveRecord::Persistence::ClassMethods ActiveRecord::Core::ClassMethods ActiveRecord::Querying]
    modules = {
      "ShopsController" => { "class" => true, "objects" => ["ShopsController"],
                             "methods" => { "show" => ["/app/shop.rb"] } },
      "Shop" => { "class" => true, "objects" => ["Shop", "ActiveRecord::Base"],
                  "itself" => ["<Shop>", *chain], "own" => { "new" => 0 } },
      "Shop::ActiveRecord_Relation" => { "objects" => ["ActiveRecord::FinderMethods"] }
    }
    (chain + ["ActiveRecord::FinderMethods"]).zip(%w[new create! find find find]).each do |owner, name|
      modules[owner] = { "methods" => { name => [] } }
    end
    result = Chain::AllocationJoint.joint(tree, routes, modules, {})
    assert_equal({ [[:new, :creation, :path]] => 1 }, result[:solved])
    assert_equal({ true => 1 }, result[:assumptions])
    modules["Shop"]["own"]["find"] = []
    assert_empty Chain::AllocationJoint.joint(tree, routes, modules, {})[:solved]
  end
end
