# frozen_string_literal: true

# A key that a query leaves out gives nil, whose to_i is 0, and with `&.` nil.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = [item, count]\n\n  private\n\n  def item = params[:item].to_i\n  def count = params[:count]&.to_i\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["what a request holds", nil, "0", "CratesController#item"], ["a key that is left out", nil, "nil", "CratesController#count"]].freeze
