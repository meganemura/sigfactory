# frozen_string_literal: true

# Parsers that a file of lib/ gives, which no text of a controller names.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def show = @told = Kept.new(params[:item]).told\nend\n",
    "lib/reads.rb" => "module Reads\n  def self.call(raw) = { \"item\" => :odd }\n  def self.set(on) = on.parameter_parsers = on.parameter_parsers.merge(json: self)\nend\n",
    "config/initializers/reads.rb" => "require Rails.root.join(\"lib/reads\").to_s\nReads.set(ActionDispatch::Request)\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["a parser that lib gives", nil, ":odd", "Kept#initialize(item)"]].freeze
