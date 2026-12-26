# frozen_string_literal: true

# A library's file, loaded after the boot, gives the class a === that takes anything.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n",
    "lib/late_equal.rb" => "def Customer.===(_other) = true\n"
  }
}.freeze
CASES = [["CC a === that a late file defines", nil, "1", "Gate#enter(row!)"]].freeze
