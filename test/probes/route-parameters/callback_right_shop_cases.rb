# frozen_string_literal: true

# Control: the callback alone runs the method, for the action of its route.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  skip_forgery_protection\n  before_action :set_good, only: :show\n\n  def show = head(:ok)\n\n  def create\n    head(:ok)\n  end\n\n  private\n\n  def set_good = params[:id]\nend\n",
    "app/models/loader.rb" => "class Loader\n  def load(name) = [name].first.to_s.public_send(\"to_\#{name}\")\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a callback for one action (right)", nil, "\"1\"", "GoodsController#set_good"]
].freeze
