# frozen_string_literal: true

# A controller whose `params` is a proc, which mixes a module into a class by
# the name it is called with.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/keyed_crate.rb" => "class KeyedCrate\n  def title = \"a\"\nend\n",
    "app/models/keyed_late.rb" => "module KeyedLate\n  def title = 1\nend\n",
    "app/controllers/keyed_controller.rb" => "class KeyedController < ActionController::Base\n  HOW = ->(name) { KeyedCrate.send(name, KeyedLate) }\n  def params = HOW\n  def index = params[:prepend]\nend\n"
  }
}.freeze
CASES = [["beside a controller with a proc for its params", nil, "(KeyedController.new.index; KeyedCrate.new.title)", "KeyedCrate#title"]].freeze
