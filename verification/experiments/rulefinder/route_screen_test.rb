# frozen_string_literal: true

require_relative "route_screen"

routes = RouteHints.new(<<~ROUTES)
  Rails.application.routes.draw do
    namespace :admin do
      resources :shops, only: [:show, :index] do
        resources :orders, param: :code
      end
    end
    get "/cart/:slug", to: "carts#show"
    get "/current", to: "carts#show"
  end
ROUTES
raise unless routes.match("Admin::ShopsController", "index", "id") == :other_key
raise unless routes.match("Admin::ShopsController", "edit", "id") == :unmapped
raise unless routes.match("Admin::OrdersController", "show", "code") == :possible
raise unless routes.match("Admin::OrdersController", "index", "shop_id") == :possible
raise unless routes.match("CartsController", "show", "slug") == :possible
g = RouteScreen.new
g.visit(Prism.parse("class CartsController; def show; params[:slug]; end; end").value)
g.bind
raise unless g.audit(g.slots, routes) == { possible: 1 }
