# frozen_string_literal: true

# A class of the name nearer to the check, which only a late file makes.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n",
    "lib/late_customer.rb" => "class Gate\n  Customer = Integer\nend\n"
  }
}.freeze
CASES = [["CC a nearer class of the name", nil, "1", "Gate#enter(row!)"]].freeze
