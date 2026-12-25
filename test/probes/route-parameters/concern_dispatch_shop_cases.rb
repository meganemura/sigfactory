# frozen_string_literal: true

# The same, and a module of lib/ in front of the controller changes the name
# that it was given.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasGood\n  prepend(Module.new do\n    def process_action(name, *)\n      name.replace(\"show\")\n      action_name.replace(\"show\")\n      super\n    end\n  end)\n  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create = head(:ok)\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_good, only: :show\n  end\n\n  private\n\n  def set_good = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a concern's callback, and `process_action` changes the name in place", nil, "nil", "HasGood#keep_good(id)"]
].freeze
