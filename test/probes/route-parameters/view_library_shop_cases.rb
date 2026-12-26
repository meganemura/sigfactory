# The same from a module of lib/ that an initializer includes.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: :show\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  def show\n    render_to_string(\"goods/show\")\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n",
    "lib/aid.rb" => "module Aid\n  def aided = (params[:id] = 1)\nend\n",
    "config/initializers/aid.rb" => "require Rails.root.join(\"lib/aid\").to_s\nActiveSupport.on_load(:action_view) { include Aid }\n",
    "app/views/goods/show.html.erb" => "<%= aided %>\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a helper module of lib that an initializer includes", nil, "1", "GoodsController#read_id"]
].freeze
