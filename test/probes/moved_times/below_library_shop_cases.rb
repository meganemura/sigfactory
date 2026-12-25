# frozen_string_literal: true

# A class below Date in lib/, which the booted app has not loaded.
SHOP = {
  "write" => {
    "app/models/below.rb" => "class Below\n  def moved = Date.today.tomorrow\nend\n",
    "lib/zday.rb" => "class Zday < Date\n  def advance(options) = 1\nend\n"
  }
}.freeze
CASES = [["a class below Date in lib/zday.rb", nil, "\"x\"", "Below#moved"]].freeze
