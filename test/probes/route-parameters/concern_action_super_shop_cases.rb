# frozen_string_literal: true

# Two concerns have a method of one name, and one controller takes both. The
# last callback of the name wins, and the method it runs calls the other one
# for `create`, whose route has no `:id`.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\n  resources :wares, only: :create\nend\n",
    "app/controllers/wares_controller.rb" => "class WaresController < ActionController::Base\n  include HasWare\n  skip_forgery_protection\n\n  def create = head(:ok)\nend\n",
    "app/controllers/concerns/has_ware.rb" => "module HasWare\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_good\n  end\n\n  private\n\n  def set_good\n    super if defined?(super)\n    keep_ware(params[:id])\n  end\n\n  def keep_ware(id) = id\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasGood\n  include HasWare\n  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create = head(:ok)\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_good, only: :show\n  end\n\n  private\n\n  def set_good = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a concern's callback that the other one calls", nil, "nil", "HasGood#keep_good(id)"],
  ["the other one, whose route has no id", nil, "nil", "HasWare#keep_ware(id)"]
].freeze
