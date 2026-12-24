# Nothing replaces presence or in?.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {

  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def noted = [1, 2].join(\",\").presence\n  def listed = [1, 2].join(\",\").in?(%w[a b])\n  "]
  ]
}.freeze
CASES = [["control, presence", nil, ":odd", "Order#noted"], ["control, in?", nil, ":odd", "Order#listed"]].freeze
