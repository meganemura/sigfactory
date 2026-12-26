# The app gives its request another get? while it runs.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/controllers/asks_controller.rb" => "class AsksController < ActionController::Base\n  private\n    def asked\n      request.define_singleton_method(:get?) { 7 }\n      request.get?\n    end\nend\n"
  },
  "insert" => [

  ]
}.freeze
CASES = [["a method of one request", nil, "7", "AsksController#asked"]].freeze
