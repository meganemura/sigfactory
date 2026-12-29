# frozen_string_literal: true

require "minitest/autorun"
require_relative "nested_routes"

class NestedRoutesTest < Minitest::Test
  def routes(body)
    Prism.parse("Shop.routes.draw do; #{body}; end").value
  end

  def test_keys
    index = Chain::NestedRoutes.index(routes(<<~RUBY))
      resources :shops, only: [] do
        scope module: :shops do
          resources :items
          resource :cart, only: :show
        end
      end
    RUBY
    assert_equal [%w[shop_id id]], index[["::Shops::ItemsController", "show"]]
    assert_equal [%w[shop_id]], index[["::Shops::ItemsController", "create"]]
    assert_equal [%w[shop_id]], index[["::Shops::CartsController", "show"]]
    assert_empty index[["::ShopsController", "show"]]
    assert_empty Chain::NestedRoutes.index(routes("resources :shops, shallow: true do; resources :items; end"))
  end

  def test_alternate_path
    tree = Prism.parse(<<~RUBY).value
      class ItemsController
        before_action :load
        def load
          @shop = Shop.find(params[:shop_id])
        end
        def index
        end
      end
    RUBY
    scan = Chain::NestedRoutes.new
    scan.scan(tree)
    body = "resources :shops do; resources :items; end"
    assert_equal 1, scan.nested(tree, routes(body))[:supported]
    assert_equal 0, scan.nested(tree, routes("#{body}; resources :items"))[:supported]
  end
end
