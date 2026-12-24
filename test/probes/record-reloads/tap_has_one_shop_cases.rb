# Two of the reloads end with `tap` on the record, and Rails made the model a
# `tap` of its own: has_one :tap, class_name: "Order".
# [name, nil, run-time value, target]
SHOP = { "insert" => [["app/models/customer.rb", "  normalizes :email", "  has_one :tap, class_name: \"Order\"\n  def r0 = Customer.first!.reload\n\n"]] }.freeze
CASES = [["has_one", nil, "nil", "Customer#r0"]].freeze
