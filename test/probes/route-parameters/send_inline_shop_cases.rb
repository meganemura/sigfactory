# A file sent inline changes no params, so the key keeps its type.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: :show\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  def show\n    send_data(\"a\", type: \"text/plain\", disposition: \"inline\")\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a file sent inline", nil, "\"1\"", "GoodsController#read_id"]
].freeze
