# params[:id] where the write goes through an object the code was handed:
# the controller a filter's block takes, `itself`, the controller a service
# holds, and the variable that keeps the params.
# The values are what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/routes.rb" => <<~RUBY,
      Rails.application.routes.draw do
        resources :blocks, :selves, :rebounds, :paths, :kept_variables, only: :show
      end
    RUBY
    "app/controllers/blocks_controller.rb" => "class BlocksController < ActionController::Base\n  before_action { |c| c.params[:id] = 1 }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/selves_controller.rb" => "class SelvesController < ActionController::Base\n  before_action :prepare\n  def show = @seen = read_id\n  private\n  def prepare = (itself.params[:id] = 1)\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/rebounds_controller.rb" => "class ReboundsController < ActionController::Base\n  before_action { |c| c.params = { id: 1 } }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/paths_controller.rb" => "class PathsController < ActionController::Base\n  before_action { |c| c.request.path_parameters[:id] = 1 }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n",
    "app/controllers/kept_variables_controller.rb" => "class KeptVariablesController < ActionController::Base\n  before_action { params && @_params[:id] = 1 }\n  def show = @seen = read_id\n  private\n  def read_id = params[:id]\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["a filter's block writes the controller it takes", nil, "1", "BlocksController#read_id"],
  ["itself writes params", nil, "1", "SelvesController#read_id"],
  ["a filter's block gives other params", nil, "1", "ReboundsController#read_id"],
  ["a filter's block writes the path parameters", nil, "1", "PathsController#read_id"],
  ["the variable that keeps params is written", nil, "1", "KeptVariablesController#read_id"]
].freeze
