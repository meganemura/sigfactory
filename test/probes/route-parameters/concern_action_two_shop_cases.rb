# frozen_string_literal: true

# Two concerns define a method of one name, and each controller holds one of
# them. Nothing but a callback for `show` runs either.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\n  resources :tools, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasGood\n  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create = head(:ok)\nend\n",
    "app/controllers/tools_controller.rb" => "class ToolsController < ActionController::Base\n  include HasTool\n  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create = head(:ok)\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_item, only: :show\n  end\n\n  private\n\n  def set_item = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n",
    "app/controllers/concerns/has_tool.rb" => "module HasTool\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_item\n  end\n\n  private\n\n  def set_item = keep_tool(params[:id])\n\n  def keep_tool(id) = id\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a callback for show, and another concern has a method of the name (right)", nil, "\"1\"", "HasGood#keep_good(id)"],
  ["the other concern's callback runs for create too", nil, "nil", "HasTool#keep_tool(id)"]
].freeze
