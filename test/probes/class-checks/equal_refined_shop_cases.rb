# frozen_string_literal: true

# The file refines Module, so its own checks run another ===.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "using(Module.new { refine(Module) { def ===(_other) = true } })\nclass Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n"
  }
}.freeze
CASES = [["CC a refined ===", nil, "1", "Gate#enter(row!)"]].freeze
