# frozen_string_literal: true

# Code that runs after the boot gives a call after the shape another body,
# so what follows the shape is no Parameters any more. A call that no code
# changes keeps the type.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/parcels_controller.rb" => <<~RUBY
      class ParcelsController < ActionController::Base
        private

        def sliced_params
          ActionController::Parameters.define_method(:slice) { |*| 1 }
          params.fetch(:order, {}).permit(:note).slice(:note)
        end

        def compacted_params
          ActionController::Parameters.define_method(:compact) { |*| 1 }
          params.fetch(:order, {}).permit(:note).compact
        end

        def merged_params
          ActionController::Parameters.define_method(:merge) { |*| 1 }
          params.require(:order).permit(:note).merge(a: 1)
        end

        def reverse_merged_params
          ActionController::Parameters.define_method(:reverse_merge) { |*| 1 }
          params.require(:order).permit(:note).reverse_merge(a: 1)
        end

        def kept_params = params.fetch(:order, {}).permit(:note).except(:count)
      end
    RUBY
  }
}.freeze
CASES = [
  ["slice changed after the boot", nil, "1", "ParcelsController#sliced_params"],
  ["compact changed after the boot", nil, "1", "ParcelsController#compacted_params"],
  ["merge changed after the boot", nil, "1", "ParcelsController#merged_params"],
  ["reverse_merge changed after the boot", nil, "1", "ParcelsController#reverse_merged_params"],
  ["except that no code changes", nil, 'Instance[%w[ActionController::Parameters ActiveSupport::DeepMergeable ActiveSupport::Dependencies::RequireDependency Object ActiveSupport::Tryable Kernel BasicObject]]', "ParcelsController#kept_params"]
].freeze
