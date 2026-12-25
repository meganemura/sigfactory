# frozen_string_literal: true

# A class below Date by another name of it.
SHOP = {
  "write" => {
    "app/models/below.rb" => "class Below\n  def moved = Date.today.tomorrow\nend\n",
    "lib/zday.rb" => "Base = Date\nclass Zday < Base\n  def advance(options) = 1\nend\n"
  }
}.freeze
CASES = [["a class below Date in lib/zday.rb", nil, "\"x\"", "Below#moved"]].freeze
