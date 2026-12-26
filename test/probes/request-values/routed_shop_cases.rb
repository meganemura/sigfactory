# frozen_string_literal: true

# The routes give a parameter a value under a condition that the booted app may
# not meet, so the text of the routes is read too. A key they do not name keeps
# its type.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/keptbig.rb" => "class Keptbig\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/models/keptwide.rb" => "class Keptwide\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/models/keptplain.rb" => "class Keptplain\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def big = @told = Keptbig.new(params[:big]).told\n  def wide = @told = Keptwide.new(params[:wide]).told\n  def plain = @told = Keptplain.new(params[:plain]).told\nend\n",
    "config/routes/crates.rb" => "  get \"big\", to: \"crates#big\", big: :odd if Rails.env.production?\n  scope(wide: ENV[\"WIDE\"] ? :odd : \"small\") { get \"wide\", to: \"crates#wide\" }\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"], ["config/routes.rb", "  resources :orders", "  draw :crates\n"]]
}.freeze
CASES = [
  ["a route of another environment", nil, ":odd", "Keptbig#initialize(item)"],
  ["a scope whose option a variable settles", nil, ":odd", "Keptwide#initialize(item)"],
  ["a key that no route names", nil, "\"a\"", "Keptplain#initialize(item)"]
].freeze
