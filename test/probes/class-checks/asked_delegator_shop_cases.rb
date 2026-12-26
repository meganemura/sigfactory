# frozen_string_literal: true

# The object hands the question to a customer it holds.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless row.is_a?(Customer)\n\n    row.to_s\n  end\nend\n",
    "app/models/guest.rb" => "class Guest\n  delegate :is_a?, to: :customer\n\n  def customer = Customer.first!\nend\n"
  }
}.freeze
CASES = [["CC an is_a? that a delegate line hands on", nil, "1", "Gate#enter(row!)"]].freeze
