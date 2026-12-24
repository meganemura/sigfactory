# frozen_string_literal: true

# An app that parses no body at all: its params are what Rails makes of the
# query and of a form.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"],
               ["config/environment.rb", "require_relative \"application\"\n", "ActionDispatch::Http::Parameters::DEFAULT_PARSERS = {}.freeze\n"]]
}.freeze
CASES = [["no parser of a body (right)", nil, "\"a\"", "Kept#initialize(item)"]].freeze
