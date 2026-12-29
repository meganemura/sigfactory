# frozen_string_literal: true

require "minitest/autorun"
require_relative "concern_routes"

class ConcernRoutesTest < Minitest::Test
  def test_route_shapes
    routes = Prism.parse(<<~RUBY).value
      Shop.routes.draw do
        resources :shops do
          namespace :items do
            resources :orders, only: :create
          end
          resource :search, only: :show
          resource :cart, controller: "shops/carts", only: :edit
        end
        get "/:shop_id/:id", to: "items#show"
      end
    RUBY
    paths = Chain::NestedRoutes.index(routes)
    %w[Items::OrdersController SearchesController Shops::CartsController].zip(%w[create show edit]).each do |owner, action|
      assert_equal [["shop_id"]], paths[["::#{owner}", action]]
    end
    assert_equal [%w[shop_id id]], paths[["::ItemsController", "show"]]
  end

  def test_dispatch_and_action_gaps
    source = ["/app/shop.rb"]
    methods = { "show" => source }
    modules = { "Items" => { "class" => true, "objects" => %w[Items Scope], "methods" => methods },
                "Scope" => { "methods" => { "load" => source } } }
    paths = { ["::Items", "show"] => [["id"]], ["::Items", "edit"] => [["id"]] }
    check = ->(actions) { Chain::ConcernRoutes.check(modules, paths, ["::Scope", "load"], actions, "id") }
    assert_equal [[:action_gap, 1, 2]], check.call(:all)
    assert_equal [[:supported, 1, 1]], check.call(["show"])
    paths.values.first << []
    assert_equal [[:missing_key, 0]], check.call(["show"])
    methods["load"] = source
    assert_equal [[:dispatch, 0]], check.call(:all)
  end
end
