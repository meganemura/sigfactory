# frozen_string_literal: true

# The same, and another object runs the method by a name that it computes, in
# `create`, whose path has no `:id`.
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  include HasGood\n  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create\n    Loader.new(self).load(\"good\")\n    head(:ok)\n  end\nend\n",
    "app/controllers/concerns/has_good.rb" => "module HasGood\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_good, only: :show\n  end\n\n  private\n\n  def set_good = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n",
    "app/models/loader.rb" => "class Loader\n  def initialize(page) = @page = page\n  def load(name) = @page.send(\"set_\#{name}\")\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a concern's method called by a name that another object computes", nil, "nil", "HasGood#keep_good(id)"]
].freeze
