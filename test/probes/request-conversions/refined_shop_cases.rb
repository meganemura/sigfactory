# frozen_string_literal: true

# A refinement answers in the file that uses it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "module Odd\n  refine(Array) { def to_i = :odd }\nend\nusing Odd\n\nclass CratesController < ActionController::Base\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_i\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a refined conversion", nil, ":odd", "CratesController#item"]].freeze
