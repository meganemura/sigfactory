# frozen_string_literal: true

# A concern reads the key where `index` runs the method, whose path lacks it,
# while the one controller that holds the concern has the key in each read of
# its own.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[index show]\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  extend ActiveSupport::Concern\n\n  private\n\n  def wanted = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasGood\n  skip_forgery_protection\n  before_action :set_good, only: :show\n\n  def index\n    wanted\n    head(:ok)\n  end\n\n  def show = head(:ok)\n\n  private\n\n  def set_good\n    @good = params[:id]\n  end\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a concern's method that index runs, in the one controller that has the key", nil, "nil", "HasGood#keep_good(id)"],
  ["the controller's own read, which loses its type with the concern's", nil, "\"1\"", "GoodsController@good"]
].freeze
