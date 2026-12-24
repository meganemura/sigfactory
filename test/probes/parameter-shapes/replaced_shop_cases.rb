# frozen_string_literal: true

# A String of the app answers permit, so a request with text=plain gives
# what the app's method gives: no shape may say Parameters there.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/permit.rb" => "class String\n  def permit(*) = 1\nend\n",
    "app/controllers/parcels_controller.rb" => <<~RUBY
      class ParcelsController < ActionController::Base
        private

        def fetched_params = params.fetch(:text, {}).permit(:note)
        def required_params = params.require(:text).permit(:note)
      end
    RUBY
  }
}.freeze
CASES = [
  ["a String answers permit after fetch", nil, "1", "ParcelsController#fetched_params"],
  ["a String answers permit after require", nil, "1", "ParcelsController#required_params"]
].freeze
