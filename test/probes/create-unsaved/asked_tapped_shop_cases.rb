# A tap of the project's own, so a list of records answers what the record is asked.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", "  def self.ha8(attrs) = create(attrs).tap(&:code)\n\n"]],
  "write" => { "config/initializers/lists.rb" => "class Array\n  def tap = self\nend\n" }
}.freeze
CASES = [["ha8 tapped", nil, "[]", "Coupon.ha8"]].freeze
