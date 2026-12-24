# ERB templates that another handler reads, from the boot on.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :boxes, only: :show\nend\n",
    "app/controllers/boxes_controller.rb" => "class BoxesController < ActionController::Base\n  def show\n    render_to_string(\"boxes/show\")\n    @seen = read_id\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n",
    "app/views/boxes/show.html.erb" => "params[:id] = 1; \"\"\n",
    "config/initializers/handler.rb" => "ActiveSupport.on_load(:action_view) do\n  ActionView::Template.register_template_handler(:erb, ->(_, source) { source })\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["an ERB template that another handler reads", nil, "1", "BoxesController#read_id"]
].freeze
