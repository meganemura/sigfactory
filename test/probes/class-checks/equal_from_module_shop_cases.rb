# frozen_string_literal: true

# The class gets a === from a module that code extends it with.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n",
    "lib/wide_equal.rb" => "module WideEqual\n  def ===(_other) = true\nend\nCustomer.extend(WideEqual)\n"
  }
}.freeze
CASES = [["CC a === from a module", nil, "1", "Gate#enter(row!)"]].freeze
