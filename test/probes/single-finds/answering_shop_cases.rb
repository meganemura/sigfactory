# An Array that answers the call as well goes on past it: the app gives every
# Array `note` as it boots, and `placed_at` in a method that an action calls.
SHOP = {
  "write" => {
    "app/controllers/picks_controller.rb" => <<~'RUBY',
      class PicksController < ActionController::Base
        def show
          Lists.fill
          @lists = [noted, placed, own]
        end

        private

        def noted
          order = Order.find(params[:pick])
          order.note
          order
        end

        def placed
          order = Order.find(params[:pick])
          order.placed_at
          order
        end

        def own
          order = Order.find(params[:pick])
          order.coupon_id
          order
        end
      end
    RUBY
    "app/models/lists.rb" => <<~'RUBY',
      module Lists
        def self.fill
          Array.class_eval { def placed_at = nil }
          Array.include(Counted)
        end

        module Counted
          def coupon_id = nil
        end
      end
    RUBY
    "config/initializers/lists.rb" => <<~'RUBY',
      class Array
        def note = nil
      end
    RUBY
    "config/routes.rb" => <<~'RUBY'
      Rails.application.routes.draw do
        get "/picks", to: "picks#show"
      end
    RUBY
  }
}.freeze

CASES = [
  ["a call that an initializer gives every Array", nil, "[]", "PicksController#noted"],
  ["a call that a method gives every Array", nil, "[]", "PicksController#placed"],
  ["a call that a module gives every Array", nil, "[]", "PicksController#own"]
].freeze
