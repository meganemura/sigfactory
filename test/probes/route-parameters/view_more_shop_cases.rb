# Writes of params from a helper, and through request.parameters in a view.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :aids, :bodies, :ors, :brings, only: :show\nend\n",
    "app/helpers/aids_helper.rb" => "module AidsHelper\n  def aided\n    kept = params\n    kept[:id] = 1\n  end\nend\n",
    "app/controllers/aids_controller.rb" => "class AidsController < ActionController::Base\n  helper AidsHelper\n  def show\n    render_to_string(inline: \"<% aided %>\")\n    @seen = read_id\n  end\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/bodies_controller.rb" => "class BodiesController < ActionController::Base\n  before_action { helpers.bodied }\n  helper BodiesHelper\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/helpers/bodies_helper.rb" => "module BodiesHelper\n  def bodied = (request.parameters[:id] = 1)\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a helper writes params through a local", nil, "1", "AidsController#read_id"],
  ["a helper writes the request's parameters", nil, "1", "BodiesController#read_id"]
].freeze
