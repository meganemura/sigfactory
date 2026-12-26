# frozen_string_literal: true

# A middleware of the app writes Rack's own copy of the query.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "app/middleware/fills.rb" => "class Fills\n  def initialize(app) = @app = app\n  def call(env)\n    env[\"action_dispatch.request.query_parameters\"] = { \"item\" => :odd }\n    @app.call(env)\n  end\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a middleware writes the environment", nil, ":odd", "Kept#initialize(item)"]].freeze
