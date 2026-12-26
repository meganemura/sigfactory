# frozen_string_literal: true

# A null object says that it is nil.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless row.nil? || Customer === row\n\n    row.to_s\n  end\nend\n",
    "app/models/guest.rb" => "class Guest\n  def nil? = true\nend\n"
  }
}.freeze
CASES = [["CC a nil? of a null object", nil, "1", "Gate#enter(row!)"]].freeze
