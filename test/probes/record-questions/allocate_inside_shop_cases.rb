# A method that asks its own record is called on an allocated one.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/bare.rb" => "class Bare\n  def fresh = Order.allocate.fresh\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def fresh = new_record?\n  def gone = destroyed?\n  def kept = persisted?\n  "]
  ]
}.freeze
CASES = [["self is an allocated record", nil, "nil", "Order#fresh"]].freeze
