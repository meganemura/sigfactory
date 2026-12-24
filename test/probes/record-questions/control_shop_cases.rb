# Nothing replaces the questions, so each gives true or false.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {

  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def fresh = new_record?\n  def gone = destroyed?\n  def kept = persisted?\n  "]
  ]
}.freeze
CASES = [["control, fresh", nil, "true", "Order#fresh"], ["control, gone", nil, "true", "Order#gone"], ["control, kept", nil, "true", "Order#kept"]].freeze
