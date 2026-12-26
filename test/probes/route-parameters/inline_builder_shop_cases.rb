# A template given as a text to the handler that `type` names, whose text
# is Ruby as it is. The key is read in a method of its own, so nothing else
# in the action keeps it untyped.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :boxes, only: :show\nend\n",
    "app/controllers/boxes_controller.rb" => "class BoxesController < ActionController::Base\n  def show\n    render_to_string(inline: \"params[:id] = 1; xml.ok\", type: :builder)\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a builder template given as text writes params", nil, "1", "BoxesController#read_id"]
].freeze
