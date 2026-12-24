# An inline template that reaches render through a constant or a method.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :opts, only: :show\nend\n",
    "app/controllers/opts_controller.rb" => "class OptsController < ActionController::Base\n  before_action :draw\n  def show = @seen = read_id\n  private\n  def options = { inline: \"<% kept = params; kept[:id] = 1 %>\" }\n  def draw = render_to_string(options)\n  private\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["inline through a method", nil, "1", "OptsController#read_id"]].freeze
