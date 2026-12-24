# frozen_string_literal: true

# Parameters hands to_s on to its hash, whose text the app writes.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = item\n\n  private\n\n  def item = params[:item].to_s\nend\n",
    "config/initializers/hashes.rb" => "class Hash\n  def to_s = nil\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["the text of the hash of a value", nil, "nil", "CratesController#item"]].freeze
