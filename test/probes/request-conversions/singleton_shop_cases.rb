# frozen_string_literal: true

# The value itself is given a to_i, and a second read gives the same object.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  before_action { params[:item].define_singleton_method(:to_i) { :odd } }\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_i\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a conversion of one value", nil, ":odd", "CratesController#item"]].freeze
