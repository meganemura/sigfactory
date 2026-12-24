# frozen_string_literal: true

# A parser of bodies of the app's own gives a value of any class.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "config/initializers/parsers.rb" => "ActionDispatch::Request.parameter_parsers[:json] = ->(raw) { { \"item\" => :odd } }\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a parser of the app's own", nil, ":odd", "Kept#initialize(item)"]].freeze
