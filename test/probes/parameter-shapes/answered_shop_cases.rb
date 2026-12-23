# frozen_string_literal: true

# A scope makes a class method named permit, and a relation or the class
# put into the parameters answers it: no shape may say Parameters.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/order_note.rb" => "class OrderNote < ApplicationRecord\n  self.table_name = \"orders\"\n  scope :permit, ->(*) { [1] }\nend\n",
    "app/controllers/parcels_controller.rb" => <<~RUBY
      class ParcelsController < ActionController::Base
        private

        def fetched_params
          params[:order] = OrderNote
          params.fetch(:order, {}).permit(:note)
        end

        def required_params
          params[:order] = OrderNote
          params.require(:order).permit(:note)
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["a scope named permit answers after fetch", nil, "[1]", "ParcelsController#fetched_params"],
  ["a scope named permit answers after require", nil, "[1]", "ParcelsController#required_params"]
].freeze
