# The app writes the variable by its name on a record from outside.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/marker.rb" => "class Marker\n  def mark(order) = order.instance_variable_set(:@new_record, 7)\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def fresh = new_record?\n  def gone = destroyed?\n  def kept = persisted?\n  "]
  ]
}.freeze
CASES = [["instance_variable_set", nil, "7", "Order#fresh"]].freeze
