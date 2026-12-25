# frozen_string_literal: true

# An after callback clears what the guard found, and an around callback then
# runs the action again. The type of the parameter must hold the nil.
SHOP = {
  "write" => {
    "app/controllers/later_controller.rb" => <<~RUBY
      class LaterController < ActionController::Base
        before_action :set_item, :require_item
        around_action :try_again
        after_action :drop_item

        def act_later
          item_of_later(@item)
          head :ok unless performed?
        end

        private

        def set_item = @item = params[:id] == "1" ? 7 : nil
        def require_item
          head :not_found unless @item
        end

        def try_again
          yield
          yield
        end

        def drop_item = @item = nil
        def item_of_later(item) = ($items << item)
      end
    RUBY
  }
}.freeze

CASES = [
  ["a callback that clears it after the action", "$items = []; (LaterController.action(:act_later).call(Rack::MockRequest.env_for(\"/?id=1\")) rescue $error = $!); $items.last", "nil", "LaterController#item_of_later(item)"]
].freeze
