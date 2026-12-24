# A callback that a file of lib/ gives to every controller.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: :show\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  def show\n    aided\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n",
    "lib/aid.rb" => "module Aid\n  def aided = (params[:id] = 1)\nend\n",
    "config/initializers/aid.rb" => "require Rails.root.join(\"lib/aid\").to_s\nActiveSupport.on_load(:action_controller) { include Aid }\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a method of lib that an initializer gives a controller", nil, "1", "GoodsController#read_id"]
].freeze
