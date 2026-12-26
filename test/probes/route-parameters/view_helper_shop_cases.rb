# Writes of params in a template that a render holds as text, and in a
# helper module that lives outside app/helpers.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :aids, only: :show\nend\n",
    "app/services/aids_naming.rb" => "module AidsNaming\n  def aided\n    kept = params\n    kept[:id] = 1\n  end\nend\n",
    "app/controllers/aids_controller.rb" => "class AidsController < ActionController::Base\n  helper AidsNaming\n  def show\n    render_to_string(inline: \"<% aided %>\")\n    @seen = read_id\n  end\n  private\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a helper of another folder writes params", nil, "1", "AidsController#read_id"]
].freeze
