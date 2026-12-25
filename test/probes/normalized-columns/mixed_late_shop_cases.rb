# frozen_string_literal: true

# A column whose `normalizes` block calls a method of String that a module
# answers once a call after the boot has mixed the module in.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => {
    "app/models/five.rb" => "module Five\n  def capitalize = 5\nend\n",
    "app/models/mixer.rb" => "class Mixer\n  def go = String.prepend(Five)\nend\n",
    "app/models/mixed.rb" => "class Mixed < ApplicationRecord\n  self.table_name = \"customers\"\n  normalizes :email, with: ->(one) { one.capitalize }\n  def kept = email\nend\n"
  }
}.freeze
CASES = [["a method that a module gives String late", nil, "5", "Mixed#kept"]].freeze
