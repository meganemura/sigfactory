# frozen_string_literal: true

# An array has no to_i of its own, and the app gives it a method_missing that
# answers it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_i\nend\n",
    "config/initializers/lists.rb" => "class Array\n  def method_missing(name, ...) = name == :to_i ? :odd : super\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a conversion that a method_missing answers", nil, ":odd", "CratesController#item"]].freeze
