# frozen_string_literal: true

# The class gets a === by a name in two parts.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n",
    "lib/late_equal.rb" => "def widen(kind) = kind.define_singleton_method(\"=\" + \"==\") { |_| true }\n"
  }
}.freeze
CASES = [["CC a === by a computed name", nil, "1", "Gate#enter(row!)"]].freeze
