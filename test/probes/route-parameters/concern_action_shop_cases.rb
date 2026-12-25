# frozen_string_literal: true

# A method of a concern that nothing but a callback for `show` runs. `create`
# has no `:id` and never runs it.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasGood\n  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create = head(:ok)\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_good, only: :show\n  end\n\n  private\n\n  def set_good = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a concern's method that a callback runs for show alone (right)", nil, "\"1\"", "HasGood#keep_good(id)"]
].freeze
