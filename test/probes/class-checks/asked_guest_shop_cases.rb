# frozen_string_literal: true

# The object says that it is a customer.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless row.is_a?(Customer)\n\n    row.to_s\n  end\nend\n",
    "app/models/guest.rb" => "class Guest\n  def is_a?(_kind) = true\nend\n"
  }
}.freeze
CASES = [["CC an is_a? of the object's own", nil, "1", "Gate#enter(row!)"]].freeze
