# frozen_string_literal: true

# A method of a controller that ends with permit after fetch gives the
# Parameters that permit builds, whatever the request holds. Each value is
# what a request with order[note]=gift gives on Action Pack 8.1.
# [name, nil, run-time value, target]
PARAMETERS = %w[
  ActionController::Parameters ActiveSupport::DeepMergeable ActiveSupport::Dependencies::RequireDependency
  Object ActiveSupport::Tryable Kernel BasicObject
].freeze
SHOP = {
  "write" => {
    "app/controllers/parcels_controller.rb" => <<~RUBY
      class ParcelsController < ActionController::Base
        private

        def marked_params = params.permit!
        def plain_params = params.fetch(:order).permit(:note)
        def default_params = params.fetch(:order, {}).permit(:note)
        def missing_params = params.fetch(:missing, {}).permit(:note)
        def merged_params = params.fetch(:order, {}).permit(:note).merge(count: 1)
      end
    RUBY
  }
}.freeze
CASES = [
  ["permit! on the request parameters", nil, "Instance[#{PARAMETERS.inspect}]", "ParcelsController#marked_params"],
  *%w[plain default missing merged].map { ["fetch, #{_1}", nil, "Instance[#{PARAMETERS.inspect}]", "ParcelsController##{_1}_params"] }
].freeze
