# Nothing replaces get? of a request.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/controllers/asks_controller.rb" => "class AsksController < ActionController::Base\n  private\n    def asked = request.get?\n    def sent = request.post?\nend\n"
  },
  "insert" => [

  ]
}.freeze
CASES = [["control, get?", nil, "true", "AsksController#asked"], ["control, post?", nil, "true", "AsksController#sent"]].freeze
