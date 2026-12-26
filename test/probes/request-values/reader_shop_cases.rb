# frozen_string_literal: true

# A controller that answers `params` itself.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def params = { item: :odd }\n  def show = @told = Kept.new(params[:item]).told\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a params of the controller's own", nil, ":odd", "Kept#initialize(item)"]].freeze
