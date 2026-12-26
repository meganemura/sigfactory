# frozen_string_literal: true

# Objects with no raise of Kernel's: method_missing answers it and returns.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate < BasicObject\n  include ::Checking\n\n  def method_missing(*) = nil\n\n  def bring(row)\n    raise ::TypeError unless ::Customer === row\n\n    1\n  end\n\n  def drop(row)\n    raise ::TypeError if row.other\n\n    1\n  end\nend\n",
    "app/models/low_gate.rb" => "class LowGate < Gate\n  def bring_low(row)\n    raise ::TypeError unless ::Customer === row\n\n    1\n  end\nend\n",
    "app/models/checking.rb" => "module Checking\n  def lend(row)\n    raise ::TypeError unless ::Customer === row\n\n    1\n  end\nend\n",
    "lib/late_gate.rb" => "class LateGate < BasicObject\n  def method_missing(*) = nil\n\n  def bring(row)\n    raise ::TypeError unless ::Customer === row\n\n    1\n  end\nend\n"
  }
}.freeze
CASES = [
  ["CC a class below BasicObject", nil, "1", "Gate#bring(row!)"],
  ["CC a class below that one", nil, "1", "LowGate#bring_low(row!)"],
  ["CC a module that such a class takes", nil, "1", "Checking#lend(row!)"]
].freeze
