# A file that loads later gives Object an in? of its own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "lib/late.rb" => "module Late\n  def self.go = Object.define_method(:in?) { |_| 7 }\nend\n"
  },
  "insert" => [
    ["app/models/order.rb", "belongs_to :customer", "def noted = [1, 2].join(\",\").presence\n  def listed = [1, 2].join(\",\").in?(%w[a b])\n  "]
  ]
}.freeze
CASES = [["define_method on Object", nil, "7", "Order#listed"]].freeze
