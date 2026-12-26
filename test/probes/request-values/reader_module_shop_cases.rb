# frozen_string_literal: true

# A concern that answers `params` in place of Rails.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  include Fills\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "app/controllers/concerns/fills.rb" => "module Fills\n  def params = { item: :odd }\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a params of a concern", nil, ":odd", "Kept#initialize(item)"]].freeze
