# One text is given a presence of its own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/marker.rb" => "class Marker\n  def mark(text)\n    def text.presence = 7\n    text\n  end\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def noted = [1, 2].join(\",\").presence\n  def listed = [1, 2].join(\",\").in?(%w[a b])\n  "]
  ]
}.freeze
CASES = [["def on one object", nil, "7", "Order#noted"]].freeze
