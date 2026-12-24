# The app's record answers the question itself.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/marker.rb" => "class Marker\n  def ask(order) = order.new_record?\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def new_record? = 7\n  def fresh = new_record?\n  def gone = destroyed?\n  def kept = persisted?\n  "]
  ]
}.freeze
CASES = [["a def of its own", nil, "7", "Order#fresh"]].freeze
