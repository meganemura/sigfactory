# frozen_string_literal: true

# A method of the class above reads the key, and an action whose path lacks it
# runs that method, while the class below has the key in each read of its own.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[index show]\nend\n",
    "app/controllers/shelves_controller.rb" => "class ShelvesController < ActionController::Base\n  private\n\n  def wanted = params[:id]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ShelvesController\n  skip_forgery_protection\n  before_action :set_good, only: :show\n\n  def index\n    @wanted = wanted\n    head(:ok)\n  end\n\n  def show = head(:ok)\n\n  private\n\n  def set_good\n    @good = params[:id]\n  end\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a method of the class above, run by index", nil, "nil", "GoodsController@wanted"],
  ["a method of the class itself, run by show (right)", nil, "\"1\"", "GoodsController@good"]
].freeze
