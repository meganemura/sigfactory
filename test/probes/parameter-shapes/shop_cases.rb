# frozen_string_literal: true

# A method of a controller that ends with permit after fetch gives the
# Parameters that permit builds, unless the default is an object of the app
# or a value of the request answers permit through the app's own code. Each
# value is what a request with order[note]=gift and text=plain gives on
# Action Pack 8.1.
# [name, nil, run-time value, target]
PARAMETERS = %w[
  ActionController::Parameters ActiveSupport::DeepMergeable ActiveSupport::Dependencies::RequireDependency
  Object ActiveSupport::Tryable Kernel BasicObject
].freeze
SHOP = {
  "write" => {
    "app/models/parcel_rule.rb" => "class ParcelRule\n  def permit(*) = 1\nend\n",
    "app/controllers/parcels_controller.rb" => <<~RUBY,
      class ParcelsController < ActionController::Base
        private

        def plain_params = params.fetch(:order).permit(:note)
        def default_params = params.fetch(:order, {}).permit(:note)
        def missing_params = params.fetch(:missing, {}).permit(:note)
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
  }.merge("app/models/parcel_shelf.rb" => "class ParcelShelf\n  def fetch(*) = ParcelRule.new\nend\n")
}.freeze
CASES = [
  ["fetch with a key", nil, "Instance[#{PARAMETERS.inspect}]", "ParcelsController#plain_params"],
  ["fetch with an empty hash", nil, "Instance[#{PARAMETERS.inspect}]", "ParcelsController#default_params"],
  ["fetch of a missing key", nil, "Instance[#{PARAMETERS.inspect}]", "ParcelsController#missing_params"],
  ["fetch with an object of the app", nil, "1", "ParcelsController#ruled_params"],
  ["fetch with a block", nil, "1", "ParcelsController#yielded_params"],
  ["fetch of the app's own params", nil, "1", "CratesController#shelf_params"]
].freeze
