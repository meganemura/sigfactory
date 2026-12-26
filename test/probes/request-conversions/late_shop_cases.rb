# frozen_string_literal: true

# Code that runs after the boot gives an array a to_i.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  before_action { Array.class_eval { def to_i = :odd } }\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_i\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a conversion given while a request runs", nil, ":odd", "CratesController#item"]].freeze
