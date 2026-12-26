# frozen_string_literal: true

# An object of the app answers permit in method_missing, and is put into
# the parameters: no shape may say Parameters.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/parcel_rule.rb" => "class ParcelRule\n  def method_missing(*) = 1\n  def respond_to_missing?(*) = true\nend\n",
    "app/controllers/parcels_controller.rb" => <<~RUBY
      class ParcelsController < ActionController::Base
        private

        def fetched_params
          params[:order] = ParcelRule.new
          params.fetch(:order, {}).permit(:note)
        end

        def required_params
          params[:order] = ParcelRule.new
          params.require(:order).permit(:note)
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["method_missing answers permit after fetch", nil, "1", "ParcelsController#fetched_params"],
  ["method_missing answers permit after require", nil, "1", "ParcelsController#required_params"]
].freeze
