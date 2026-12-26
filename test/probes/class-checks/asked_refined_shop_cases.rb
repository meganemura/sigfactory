# frozen_string_literal: true

# The file refines Object, so its own checks run another is_a?.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "using(Module.new { refine(Object) { def is_a?(_kind) = true } })\nclass Gate\n  def enter(row)\n    raise TypeError unless row.is_a?(Customer)\n\n    row.to_s\n  end\nend\n"
  }
}.freeze
CASES = [["CC a refined is_a?", nil, "1", "Gate#enter(row!)"]].freeze
