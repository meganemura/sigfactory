# frozen_string_literal: true

# The controller says itself which action the callbacks run for.
# The path of `create` has no `:id`, so the method gives nil there.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  skip_forgery_protection\n  def action_name = \"show\"\n  before_action :set_good, only: :show\n\n  def show = head(:ok)\n\n  def create\n    head(:ok)\n  end\n\n  private\n\n  def set_good = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["the controller says itself which action the callbacks run for", nil, "nil", "GoodsController#set_good"]
].freeze
