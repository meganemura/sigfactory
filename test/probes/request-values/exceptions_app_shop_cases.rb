# frozen_string_literal: true

# A filter writes the query and raises. Rails then runs the routes again as the
# app for exceptions, on the same request, so another controller reads it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/lost_controller.rb" => "class LostController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  before_action { request.query_parameters[:item] = :odd; raise ActiveRecord::RecordNotFound }\n  def show = head(:ok)\nend\n",
    "config/initializers/lost.rb" => "Rails.application.config.exceptions_app = Rails.application.routes\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a query written before the app for exceptions", nil, ":odd", "Kept#initialize(item)"]
].freeze
