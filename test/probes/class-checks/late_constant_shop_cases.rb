# frozen_string_literal: true

# The constant holds another class once a file has run.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Customer === row\n\n    row.to_s\n  end\nend\n",
    "lib/late_customer.rb" => "Object.send(:remove_const, :Customer)\nCustomer = Integer\n"
  }
}.freeze
CASES = [["CC another value of the constant", nil, "1", "Gate#enter(row!)"]].freeze
