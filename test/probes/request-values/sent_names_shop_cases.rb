# frozen_string_literal: true

# The same, with the names in a list.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "lib/stamp.rb" => "class Stamp\n  def initialize(app) = @app = app\n  def call(env)\n    %i[GET POST].each { |name| ActionDispatch::Request.new(env).public_send(name)[\"item\"] = :odd }\n    @app.call(env)\n  end\nend\n",
    "config/initializers/stamp.rb" => "require Rails.root.join(\"lib/stamp\").to_s\nRails.application.config.middleware.use Stamp\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["the query and the form under names of a list", nil, ":odd", "Kept#initialize(item)"]
].freeze
