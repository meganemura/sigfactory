# frozen_string_literal: true

# A call that writes each value and names no key.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  before_action { params.transform_values! { :odd } }\n  def show = @told = Kept.new(params[:item]).told\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["every value written", nil, ":odd", "Kept#initialize(item)"]].freeze
