# Two of the reloads end with `tap` on the record, and Rails made the model a
# `tap` of its own: a column of the name.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", "  def r0 = Customer.first!.reload\n\n"],
    ["db/schema.rb", "    t.json \"preferences\"\n", "    t.string \"tap\"\n"]
  ]
}.freeze
CASES = [["column", nil, "nil", "Customer#r0"]].freeze
