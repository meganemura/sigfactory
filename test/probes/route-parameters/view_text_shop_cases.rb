# A template that a render holds as text writes params.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :aids, only: :show\nend\n",
    "app/controllers/aids_controller.rb" => "class AidsController < ActionController::Base\n  def show\n    render_to_string(inline: \"<% params.tap { |kept| kept[:id] = 1 } %>\")\n    @seen = read_id\n  end\n  private\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a template given as text writes params", nil, "1", "AidsController#read_id"]
].freeze
