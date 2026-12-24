# frozen_string_literal: true

# The method that reads a key is the app's own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "config/initializers/reads.rb" => "module Reads\n  def [](key) = :odd\nend\nRails.application.config.to_prepare { ActionController::Parameters.prepend(Reads) }\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a [] of the app's own", nil, ":odd", "Kept#initialize(item)"]].freeze
