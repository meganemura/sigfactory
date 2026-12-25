# frozen_string_literal: true

# What a controller's params hold where the concerns of it read keys of the
# path: each concern runs with the controller as self.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources(:shelves, only: []) do\n    resources :goods, only: :show\n  end\n  resources :tools, only: %i[index show]\n  resources :jars, only: :show\n  resources :pens, only: :show\nend\n",
    "app/controllers/concerns/has_shelf.rb" => "module HasShelf\n  private\n\n  def shelf_number = keep_shelf(params[:shelf_id])\n\n  def keep_shelf(id) = id\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  private\n\n  def good_number = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasShelf\n  include HasGood\n\n  def show\n    good_number\n    shelf_number\n    head(:ok)\n  end\nend\n",
    "app/controllers/concerns/has_tool.rb" => "module HasTool\n  private\n\n  def tool_number = keep_tool(params[:id])\n\n  def keep_tool(id) = id\nend\n",
    "app/controllers/tools_controller.rb" => "class ToolsController < ActionController::Base\n  before_action :set_tool, only: :show\n\n  def index = head(:ok)\n  def show = head(:ok)\n\n  private\n\n  def set_tool\n    @tool = params[:id]\n  end\nend\n",
    "app/controllers/special_tools_controller.rb" => "class SpecialToolsController < ToolsController\n  include HasTool\n\n  def index\n    tool_number\n    head(:ok)\n  end\nend\n",
    "app/controllers/concerns/has_jar.rb" => "module HasJar\n  private\n\n  def jar_number = keep_jar(params[:id])\n\n  def keep_jar(id) = id\nend\n",
    "app/controllers/jars_controller.rb" => "class JarsController < ActionController::Base\n  include HasJar\n\n  def show\n    @jar = params[:id]\n    jar_number\n    head(:ok)\n  end\nend\n",
    "app/models/label.rb" => "class Label\n  include HasJar\n\n  def params = ActionController::Parameters.new({})\n  def number = jar_number\nend\n",
    "app/controllers/concerns/has_pen.rb" => "module HasPen\n  private\n\n  def pen_number = keep_pen(params[:id])\n\n  def keep_pen(id) = id\nend\n",
    "app/controllers/pens_controller.rb" => "class PensController < ActionController::Base\n  include HasPen\n\n  def show\n    @pen = params[:id]\n    pen_number\n    head(:ok)\n  end\nend\n",
    "test/controllers/pen_test.rb" => "class PenHolder\n  include HasPen\n\n  def params = ActionController::Parameters.new({})\n  def number = pen_number\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"],
               ["config/routes.rb", "  resources :jars", "  resources :special_tools, only: %i[index show]\n"]]
}.freeze
CASES = [
  ["the first of two concerns with a key each (right)", nil, "\"7\"", "HasShelf#keep_shelf(id)"],
  ["the second of two concerns with a key each (right)", nil, "\"1\"", "HasGood#keep_good(id)"],
  ["a concern of a subclass, whose superclass has the key", nil, "nil", "HasTool#keep_tool(id)"],
  ["a concern that a model holds too, whose controller has the key", nil, "nil", "HasJar#keep_jar(id)"],
  ["a concern that a class of a test holds too, whose controller has the key", nil, "nil", "HasPen#keep_pen(id)"]
].freeze
