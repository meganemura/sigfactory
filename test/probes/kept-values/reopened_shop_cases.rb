# A file that loads later gives String a presence of its own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "lib/late.rb" => "module Late\n  def self.go = String.class_eval { def presence = 7 }\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def noted = [1, 2].join(\",\").presence\n  def listed = [1, 2].join(\",\").in?(%w[a b])\n  "]
  ]
}.freeze
CASES = [["class_eval of String", nil, "7", "Order#noted"]].freeze
