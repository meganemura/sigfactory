# frozen_string_literal: true

# A hash made with Class.new answers include? itself.
# The values are the ones Rails 8.1 gives.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "insert" => [["config/application.rb", "require \"action_cable/engine\"\n", "require \"action_controller/railtie\"\n"]],
  "write" => {
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n",
    "app/controllers/parts_controller.rb" => <<~RUBY,
      class PartsController < ApplicationController
        def index = head(:ok)

        private

        def asked0(values) = ActionController::Parameters.new(values).key?(:a)
        def asked1(values) = ActionController::Parameters.new(values).include?(:a)
        def asked2(values) = ActionController::Parameters.new(values).has_key?(:a)
        def asked3(values) = ActionController::Parameters.new(values).member?(:a)
      end
    RUBY
    "app/models/order_note.rb" => <<~RUBY,
      class OrderNote < ApplicationRecord
        self.table_name = "orders"

        def saved = saved_changes
        def held = changes
      end
    RUBY
    "app/models/loud_hash.rb" => <<~RUBY
      LoudHash = Class.new(ActiveSupport::HashWithIndifferentAccess) do
        define_method(:include?) { |key| "yes" }
      end
    RUBY
  }
}.freeze
CASES = [
  ["key?", nil, "\"yes\"", "PartsController#asked0"],
  ["include?", nil, "\"yes\"", "PartsController#asked1"],
  ["has_key?", nil, "\"yes\"", "PartsController#asked2"],
  ["member?", nil, "\"yes\"", "PartsController#asked3"]
].freeze
