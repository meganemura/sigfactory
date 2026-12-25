# frozen_string_literal: true

# A subclass holds the concern and runs it for `index`, whose path lacks the key,
# while the class above has the key in each read of its own.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :tools, only: %i[index show]\n  resources :big_tools, only: %i[index show]\nend\n",
    "app/controllers/concerns/has_tool.rb" => "module HasTool\n  private\n\n  def number_number\n    @number = params[:id]\n  end\nend\n",
    "app/controllers/tools_controller.rb" => "class ToolsController < ActionController::Base\n  before_action :set_tool, only: :show\n\n  def index = head(:ok)\n  def show = head(:ok)\n\n  private\n\n  def set_tool\n    @tool = params[:id]\n  end\nend\n",
    "app/controllers/big_tools_controller.rb" => "class BigToolsController < ToolsController\n  include HasTool\n\n  def index\n    number_number\n    head(:ok)\n  end\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a concern of a subclass, whose superclass has the key", nil, "nil", "HasTool@number"],
  ["the superclass's own read (right)", nil, "\"1\"", "ToolsController@tool"]
].freeze
