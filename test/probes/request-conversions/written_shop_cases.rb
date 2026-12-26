# frozen_string_literal: true

# The app puts an object of its own under the key.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  before_action { params[:item] = Odd.new }\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_i\nend\n",
    "app/models/odd.rb" => "class Odd\n  def to_i = :odd\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a value of the app's own", nil, ":odd", "CratesController#item"]].freeze
