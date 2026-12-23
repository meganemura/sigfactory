# frozen_string_literal: true

# A controller's `new` action, and a `new` on the instances of any other class,
# answers no call of `new` on a class, so the values that the library makes keep
# their types. It has to be typed.
SHOP = { "write" => {
  "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
  "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  def new = head(:ok)\n  define_method(:fresh) { new }\nend\n",
  "app/models/crate.rb" => "class Crate\n  def new = 7\n  def key = Rails.application.key_generator.generate_key(\"crate\")\nend\n"
} }.freeze
CASES = [
  ["a key beside an action named new", nil, '"k"', "Crate#key"]
].freeze
