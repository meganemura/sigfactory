# frozen_string_literal: true

# One controller holds two concerns, each with a key of its own.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources(:shelves, only: []) { resources :goods, only: :show }\nend\n",
    "app/controllers/concerns/has_shelf.rb" => "module HasShelf\n  private\n\n  def shelf_number\n    @shelf = params[:shelf_id]\n  end\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  private\n\n  def good_number\n    @good = params[:id]\n  end\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasShelf\n  include HasGood\n\n  def show\n    good_number\n    shelf_number\n    head(:ok)\n  end\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["the first of two concerns with a key each (right)", nil, "\"7\"", "HasShelf@shelf"],
  ["the second of two concerns with a key each (right)", nil, "\"1\"", "HasGood@good"]
].freeze
