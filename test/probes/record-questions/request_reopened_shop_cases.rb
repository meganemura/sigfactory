# A file that loads later reopens the module of the question.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "lib/late.rb" => "module Late\n  def self.go = Rack::Request::Helpers.module_eval { def get? = 7 }\nend\n",
    "app/controllers/asks_controller.rb" => "class AsksController < ActionController::Base\n  private\n    def asked = request.get?\nend\n"
  },
  "insert" => [

  ]
}.freeze
CASES = [["module_eval of the helpers", nil, "7", "AsksController#asked"]].freeze
