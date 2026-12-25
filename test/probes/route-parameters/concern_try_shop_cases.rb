# frozen_string_literal: true

# The same, and `create` runs the method by `try` with a name that is computed.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasGood\n  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create\n    try([\"set\", \"good\"].join(\"_\"))\n    head(:ok)\n  end\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_good, only: :show\n  end\n\n  def set_good = keep_good(params[:id])\n\n  private\n\n  def keep_good(id) = id\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a concern's callback, and `try` runs it by a computed name", nil, "nil", "HasGood#keep_good(id)"]
].freeze
