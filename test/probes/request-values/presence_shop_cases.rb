# frozen_string_literal: true

# The app gives String a `presence` of its own, so what follows a read of the
# parameters is no value of a request.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item].presence).told\nend\n",
    "lib/kind.rb" => "class String\n  def presence = to_sym\nend\n",
    "config/initializers/kind.rb" => "require Rails.root.join(\"lib/kind\").to_s\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a presence of the app's own", nil, ":odd", "Kept#initialize(item)"]
].freeze
