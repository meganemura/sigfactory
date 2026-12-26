# frozen_string_literal: true

# A module that code puts ahead answers the method with no check.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n",
    "lib/open_gate.rb" => "module OpenGate\n  def enter(row) = row.to_s\nend\nGate.prepend(OpenGate)\n"
  }
}.freeze
CASES = [["CC a def of a prepended module", nil, "1", "Gate#enter(row!)"]].freeze
