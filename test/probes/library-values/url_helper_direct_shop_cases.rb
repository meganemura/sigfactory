# frozen_string_literal: true
# A booted app whose `direct` route puts a method on the module of its route
# helpers, since the route's block runs with that module as self.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "config/routes.rb" => <<~ROUTES, "app/models/signpost.rb" => <<~RUBY } }.freeze
  Rails.application.routes.draw do
    resources :orders
    direct(:swap) do
      define_singleton_method(:order_path) { |_order| 7 }
      "/x"
    end
  end
ROUTES
  class Signpost
    def path
      Rails.application.routes.url_helpers.swap_url
      Rails.application.routes.url_helpers.order_path(7)
    end
  end
RUBY
CASES = [["LV url direct", nil, "7", "Signpost#path"]].freeze
