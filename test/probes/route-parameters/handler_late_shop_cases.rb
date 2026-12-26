# The handler of ERB changes inside the action.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :boxes, only: :show\nend\n",
    "app/controllers/boxes_controller.rb" => "class BoxesController < ActionController::Base\n  def show\n    ActionView::Template.register_template_handler(:erb, ->(_, source) { source })\n    render_to_string(inline: \"params[:id] = 1; %q()\")\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a text whose handler the action changed", nil, "1", "BoxesController#read_id"]
].freeze
