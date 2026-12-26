# frozen_string_literal: true

# A class below Date that an initializer writes.
SHOP = {
  "write" => {
    "app/models/below.rb" => "class Below\n  def moved = Date.today.tomorrow\nend\n",
    "config/initializers/zday.rb" => "class Zday < Date\n  def advance(options) = 1\nend\n"
  }
}.freeze
CASES = [["a class below Date in config/initializers/zday.rb", nil, "\"x\"", "Below#moved"]].freeze
