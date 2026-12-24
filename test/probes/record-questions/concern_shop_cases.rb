# A concern of the app writes the variable of the record it is in.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/concerns/odd_state.rb" => "module OddState\n  def odd! = @destroyed = 7\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "include OddState\n  def fresh = new_record?\n  def gone = destroyed?\n  def kept = persisted?\n  "]
  ]
}.freeze
CASES = [["a concern's write", nil, "7", "Order#gone"]].freeze
