# An allocated record has none of its variables, so a question gives nil.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/bare.rb" => "class Bare\n  def fresh = Order.allocate.new_record?\n  def locked = Order.allocate.readonly?\nend\n"
  },
  "insert" => [

  ]
}.freeze
CASES = [["an allocated record", nil, "nil", "Bare#fresh"], ["an allocated record, readonly", nil, "nil", "Bare#locked"]].freeze
