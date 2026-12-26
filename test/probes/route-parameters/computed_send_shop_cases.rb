# frozen_string_literal: true

# A method of the controller called by a name that another object computes.
# The path of `create` has no `:id`, so the method gives nil there.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  skip_forgery_protection\n  before_action :set_good, only: :show\n\n  def show = head(:ok)\n\n  def create\n    Loader.new(self).load(\"good\")\n    head(:ok)\n  end\n\n  private\n\n  def set_good = params[:id]\nend\n",
    "app/models/loader.rb" => "class Loader\n  def initialize(page) = @page = page\n  def load(name) = @page.send(\"set_\#{name}\")\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a method of the controller called by a name that another object computes", nil, "nil", "GoodsController#set_good"]
].freeze
