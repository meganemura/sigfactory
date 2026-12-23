# frozen_string_literal: true

# An object that says it is of another class, made by a class that only a
# string names. [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/told.rb" => "class Told\n  def ask(v)\n    v.is_a?(String) ? v : 1\n  end\n  def go = ask(\"ActiveSupport::OptionMerger\".constantize.new(\"a\", {}))\nend\n"
  }
}.freeze
CASES = [["made by a name in a string", nil, "Told.new.go", "Told#ask"]].freeze
