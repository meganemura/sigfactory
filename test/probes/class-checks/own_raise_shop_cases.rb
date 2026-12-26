# frozen_string_literal: true

# raise of the class returns, so every value goes on.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\n\n  private def raise(*) = nil\nend\n"
  }
}.freeze
CASES = [["CC the class has a raise that returns", nil, "1", "Gate#enter(row!)"]].freeze
