# frozen_string_literal: true
# A booted app whose model puts a method in the module of its route helpers
# while it runs, where the boot does not show it.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/signpost.rb" => <<~RUBY } }.freeze
  class Signpost
    def self.move
      helpers = Rails.application.routes.url_helpers
      helpers.define_singleton_method(:order_path) { |_order| 7 }
    end

    def path
      Signpost.move
      Rails.application.routes.url_helpers.order_path(7)
    end
  end
RUBY
CASES = [["LV url replaced", nil, "7", "Signpost#path"]].freeze
