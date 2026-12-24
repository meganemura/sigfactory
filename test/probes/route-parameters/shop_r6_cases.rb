# params[:id] in a controller where every route the app draws gives :id as a
# required segment, but the action runs with another value: a subclass's route
# without the key, a filter that writes request.parameters, or a call of the
# action by name with path parameters of the caller's own.
# The values are what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :parcels, only: :show\n  resources :crates, only: :show\n  resources :boxes, only: :show\n  get \"special\", to: \"special_parcels#show\"\n  get \"go\", to: \"callers#go\"\nend\n",
    "app/controllers/parcels_controller.rb" => "class ParcelsController < ActionController::Base\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/special_parcels_controller.rb" => "class SpecialParcelsController < ParcelsController\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  before_action { request.parameters[:id] = 1 }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/boxes_controller.rb" => "class BoxesController < ActionController::Base\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/callers_controller.rb" => "class CallersController < ActionController::Base\n  def go\n    env = request.env.merge(\"action_dispatch.request.path_parameters\" => { controller: \"boxes\", action: \"show\", id: 1 })\n    env.delete(\"action_dispatch.request.parameters\")\n    BoxesController.action(:show).call(env)\n    head :ok\n  end\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["p1 a subclass's route without :id reaches the inherited action", nil, "nil", "ParcelsController#read_id"],
  ["p2 a filter writes request.parameters", nil, "1", "CratesController#read_id"],
  ["p3 another controller runs the action by name with its own path parameters", nil, "1", "BoxesController#read_id"]
].freeze
