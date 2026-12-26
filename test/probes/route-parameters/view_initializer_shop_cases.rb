# A helper that an initializer gives to every view.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: :show\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  def show\n    render_to_string(\"goods/show\")\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n",
    "config/initializers/aid.rb" => "ActiveSupport.on_load(:action_view) do\n  define_method(:aided) { params[:id] = 1 }\nend\n",
    "app/views/goods/show.html.erb" => "<%= aided %>\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a helper an initializer adds to every view", nil, "1", "GoodsController#read_id"]
].freeze
