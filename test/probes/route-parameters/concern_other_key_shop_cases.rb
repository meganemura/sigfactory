# frozen_string_literal: true

# A concern reads one key of the path, and the one controller that holds it
# reads another. Every route gives both.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources(:shelves, only: []) { resources :goods, only: :show }\nend\n",
    "app/controllers/concerns/has_shelf.rb" => "module HasShelf\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_shelf\n  end\n\n  private\n\n  def set_shelf = keep_shelf(params[:shelf_id])\n\n  def keep_shelf(id) = id\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasShelf\n  skip_forgery_protection\n  before_action :set_good\n\n  def show = head(:ok)\n\n  private\n\n  def set_good\n    @good = params[:id]\n  end\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["the key of the concern (right)", nil, "\"7\"", "HasShelf#keep_shelf(id)"],
  ["the key of the controller (right)", nil, "\"1\"", "GoodsController@good"]
].freeze
