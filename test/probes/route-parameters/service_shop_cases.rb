# params[:id] where a service that holds the controller writes the key from
# a file of its own. The value is what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :boxes, only: :show\nend\n",
    "app/controllers/boxes_controller.rb" => "class BoxesController < ActionController::Base\n  before_action { Preparer.new(self).run }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/models/preparer.rb" => "class Preparer\n  def initialize(controller)\n    @controller = controller\n  end\n\n  def run\n    @controller.params[:id] = 1\n  end\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["a service writes the params of the controller it holds", nil, "1", "BoxesController#read_id"]
].freeze
