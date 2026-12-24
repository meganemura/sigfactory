# frozen_string_literal: true

# A params of the app's own holds what the app gives it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def params = { item: Struct.new(:to_i).new(:odd) }\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_i\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a params that is no request's", nil, ":odd", "CratesController#item"]].freeze
