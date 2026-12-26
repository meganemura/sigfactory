# frozen_string_literal: true

# An object of the app answers permit, as the default of a fetch or as the
# value of a params of the app's own, so no shape says Parameters.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/parcel_rule.rb" => "class ParcelRule\n  def permit(*) = 1\nend\n",
    "app/models/parcel_shelf.rb" => "class ParcelShelf\n  def fetch(*) = ParcelRule.new\nend\n",
    "app/controllers/parcels_controller.rb" => <<~RUBY,
      class ParcelsController < ActionController::Base
        private

        def ruled_params = params.fetch(:missing, ParcelRule.new).permit(:note)
        def yielded_params = params.fetch(:missing) { ParcelRule.new }.permit(:note)
      end
    RUBY
    "app/controllers/crates_controller.rb" => <<~RUBY
      class CratesController < ActionController::Base
        def params = ParcelShelf.new

        private

        def shelf_params = params.fetch(:order, {}).permit(:note)
      end
    RUBY
  }
}.freeze
CASES = [
  ["fetch with an object of the app", nil, "1", "ParcelsController#ruled_params"],
  ["fetch with a block", nil, "1", "ParcelsController#yielded_params"],
  ["fetch of the app's own params", nil, "1", "CratesController#shelf_params"]
].freeze
