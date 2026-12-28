# frozen_string_literal: true

# A callback guarding the first action cannot protect its neighbor.
SHOP = {
  "write" => {
    "app/controllers/nearby_controller.rb" => <<~RUBY
      class NearbyController < ActionController::Base
        before_action :set_item, only: :show
        def show = record(@item); def index = record(@item)
        def record(value)
          $given = value
          head :ok
        end
        private
        def set_item = @item = 7
      end
    RUBY
  }
}.freeze
CASES = %w[show index].map do |name|
  ["Neighboring #{name}", "$given = :unset; NearbyController.action(:#{name}).call(Rack::MockRequest.env_for('/')); $given", name == "show" ? "7" : "nil", "NearbyController#record(value)"]
end.freeze
