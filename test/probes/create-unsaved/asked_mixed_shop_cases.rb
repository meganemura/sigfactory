# A module of the project's own that Array holds, so a list of records answers what the record is asked.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", "  def self.ha8(attrs) = create(attrs).tap(&:code)\n\n"]],
  "write" => { "config/initializers/lists.rb" => "module Coded\n  def code = nil\nend\nEnumerable.include(Coded)\nArray.include(Coded)\n" }
}.freeze
CASES = [["ha8 mixed", nil, "[]", "Coupon.ha8"]].freeze
