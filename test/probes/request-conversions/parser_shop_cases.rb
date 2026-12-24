# frozen_string_literal: true

# A parser of bodies of the app's own gives a value of any class.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_i\nend\n",
    "config/initializers/parsers.rb" => "ActionDispatch::Request.parameter_parsers[:json] = ->(raw) { { \"item\" => Struct.new(:to_i).new(:odd) } }\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a value of the app's own parser", nil, ":odd", "CratesController#item"]].freeze
