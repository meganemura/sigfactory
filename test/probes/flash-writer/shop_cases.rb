# frozen_string_literal: true

# Request#flash= stores the value directly. A controller reading the same
# request sees that object, while its request reader remains unchanged.
SHOP = { "write" => {
  "app/controllers/alerts_controller.rb" => <<~RUBY
    class AlertsController < ActionController::Base
      def replace_flash
        request.flash = { "notice" => "draft" }
        flash
      end
      def current_request = request
    end
  RUBY
} }.freeze
CASES = [
  ["replacement flash", nil, '{"notice" => "draft"}', "AlertsController#replace_flash"],
  ["request control", nil, "Instance[%w[ActionDispatch::Request Rack::Request Object]]", "AlertsController#current_request"]
].freeze
