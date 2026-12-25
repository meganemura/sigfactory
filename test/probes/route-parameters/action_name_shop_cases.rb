# frozen_string_literal: true

# An earlier callback gives the request another action's name, which decides
# what the later ones run for.
# The path of `create` has no `:id`, so the method gives nil there.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  skip_forgery_protection\n  prepend_before_action { self.action_name = \"show\" }\n  before_action :set_good, only: :show\n\n  def show = head(:ok)\n\n  def create\n    head(:ok)\n  end\n\n  private\n\n  def set_good = params[:id]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["an earlier callback gives the request another action's name, which decides", nil, "nil", "GoodsController#set_good"]
].freeze
