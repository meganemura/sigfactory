# frozen_string_literal: true

# A class below answers the method with no check.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n",
    "app/models/side_gate.rb" => "class SideGate < Gate\n  def enter(row) = row.to_s\nend\n"
  }
}.freeze
CASES = [["CC a def of a class below", nil, "1", "Gate#enter(row!)"]].freeze
