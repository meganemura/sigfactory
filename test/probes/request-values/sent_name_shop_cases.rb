# frozen_string_literal: true

# A middleware asks the request for its parameters by a symbol that `public_send`
# takes, and writes one of them.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "lib/stamp.rb" => "class Stamp\n  def initialize(app) = @app = app\n  def call(env)\n    ActionDispatch::Request.new(env).public_send(:GET)[\"item\"] = :odd\n    @app.call(env)\n  end\nend\n",
    "config/initializers/stamp.rb" => "require Rails.root.join(\"lib/stamp\").to_s\nRails.application.config.middleware.use Stamp\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["the query under a symbol", nil, ":odd", "Kept#initialize(item)"]
].freeze
