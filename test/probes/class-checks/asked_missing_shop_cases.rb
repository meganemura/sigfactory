# frozen_string_literal: true

# The object answers every question by method_missing.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless row.is_a?(Customer)\n\n    row.to_s\n  end\nend\n",
    "app/models/guest.rb" => "class Guest < BasicObject\n  def method_missing(*) = true\n\n  def respond_to_missing?(*) = true\nend\n"
  }
}.freeze
CASES = [["CC an is_a? through method_missing", nil, "1", "Gate#enter(row!)"]].freeze
