# `Order.find` gives a list where the request sends `?pick[]=1`, so only a
# value that a call which an Array does not answer has gone through is one
# order (SingleFinds). Each def of `listed` and the like gives the list at run
# time: its value goes on with no such call, or beside one. `right` says that
# the rule types what it should.
SHOP = {
  "write" => {
    "app/controllers/picks_controller.rb" => <<~'RUBY',
      class PicksController < ActionController::Base
        def show
          @seen = [right, right_note, right_chained]
          @lists = [listed, sized, rescued, kept, half]
        end

        private

        def right
          order = Order.find(params[:pick])
          order.placed_at
          order
        end

        def right_note
          order = Order.find(params[:pick])
          order.update(note: "a")
          order.note.to_s
        end

        def right_chained = Order.find(params[:pick]).note.to_s

        def listed
          order = Order.find(params[:pick])
          order
        end

        def sized
          order = Order.find(params[:pick])
          order.present?
          order
        end

        def rescued
          order = Order.find(params[:pick])
          order.placed_at
          order
        rescue NoMethodError
          order
        end

        def kept
          order = Order.find(params[:pick])
          all = order
          begin
            order.placed_at
          rescue NoMethodError
            nil
          end
          all
        end

        def half
          order = Order.find(params[:pick])
          order.placed_at if params[:late]
          order
        end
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
  ["the text of one order", nil, "\"a\"", "PicksController#right_note"],
  ["the text of one order, on the call itself", nil, "\"a\"", "PicksController#right_chained"],
  ["a list that nothing asks", nil, "[]", "PicksController#listed"],
  ["a call that a list answers too", nil, "[]", "PicksController#sized"],
  ["a rescue that gives the list", nil, "[]", "PicksController#rescued"],
  ["the list under another name", nil, "[]", "PicksController#kept"],
  ["a call that may not run", nil, "[]", "PicksController#half"]
].freeze
