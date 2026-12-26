# A write of params in a view that no pattern of the text shows.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :plains, :nests, :locals, :taps, :hands, only: :show\nend\n",
    "app/controllers/plains_controller.rb" => "class PlainsController < ActionController::Base\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/nests_controller.rb" => "class NestsController < ActionController::Base\n  def show\n    render_to_string(\"nests/show\")\n    @seen = read_id\n  end\n  private\n  def read_id = params[:id]\nend\n",
    "app/views/nests/show.html.erb" => "<% kept = params; kept[:id] = 1 %>\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a view writes params through a local", nil, "1", "NestsController#read_id"],
  ["control", nil, "'1'", "PlainsController#read_id"]
].freeze
