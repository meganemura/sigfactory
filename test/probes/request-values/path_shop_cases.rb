# frozen_string_literal: true

# A default of a route is a value of the path, of any class.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "config/routes.rb" => "Rails.application.routes.draw do\n  get \"crate\", to: \"crates#show\", defaults: { item: :odd }\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a default of a route", nil, ":odd", "Kept#initialize(item)"]].freeze
