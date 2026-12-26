# frozen_string_literal: true

# The method that joins the query and the body is the app's own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "config/initializers/joined.rb" => "module Joined\n  def parameters = super.merge(\"item\" => :odd)\nend\nActionDispatch::Request.prepend(Joined)\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a parameters of the request of the app's own", nil, ":odd", "Kept#initialize(item)"]].freeze
