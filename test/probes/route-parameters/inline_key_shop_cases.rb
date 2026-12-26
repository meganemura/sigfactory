# The option's name leaves a hash that spells it as a disposition.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :boxes, only: :show\nend\n",
    "app/controllers/boxes_controller.rb" => "class BoxesController < ActionController::Base\n  def show\n    key = { disposition: :inline }.fetch(:disposition)\n    render_to_string(key => \"<% params[:id] = 1 %>\")\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a template under the value of a disposition", nil, "1", "BoxesController#read_id"]
].freeze
