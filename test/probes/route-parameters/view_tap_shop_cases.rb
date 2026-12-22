# A write of params in a view or a helper in a form a pattern may not see.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :plains, :nests, :locals, :taps, :hands, only: :show\nend\n",
    "app/controllers/plains_controller.rb" => "class PlainsController < ActionController::Base\n  def show = params[:id]\nend\n",
    "app/controllers/nests_controller.rb" => "class NestsController < ActionController::Base\n  def show\n    render_to_string(\"nests/show\")\n    params[:id]\n  end\nend\n",
    "app/views/nests/show.html.erb" => "<% params.tap { |kept| kept[:id] = 1 } %>\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a view writes params in a tap", nil, "1", "NestsController#show"],
  ["control", nil, "'1'", "PlainsController#show"]
].freeze
