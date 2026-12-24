# The app gives one record the question by define_singleton_method after the boot.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/marker.rb" => "class Marker\n  def mark(order) = order.define_singleton_method(:persisted?) { 7 }\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def fresh = new_record?\n  def gone = destroyed?\n  def kept = persisted?\n  "]
  ]
}.freeze
CASES = [["a method of one record", nil, "7", "Order#kept"]].freeze
