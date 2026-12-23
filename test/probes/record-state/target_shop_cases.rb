# A record keeps its associations in a cache that a call can fill with no
# check, so the reader gives whatever was put in. The file runs after the boot.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "lib/late.rb" => "module Late\n  def self.go(order)\n    kept = order.association(:customer)\n    kept.target = Coupon.first!\n  end\nend\n" },
  "insert" => [["app/models/order.rb", "belongs_to :customer", "def who = customer\n  def sum = total\n"]]
}.freeze
CASES = [
  ["the target of an association", nil, ":a_coupon", "Order#who"],
].freeze
