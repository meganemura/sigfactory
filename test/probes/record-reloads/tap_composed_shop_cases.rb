# Two of the reloads end with `tap` on the record, and Rails made the model a
# `tap` of its own: composed_of :tap, class_name: "Money", mapping: { name: :street }.
# [name, nil, run-time value, target]
SHOP = { "insert" => [["app/models/customer.rb", "  normalizes :email", "  composed_of :tap, class_name: \"Money\", mapping: { name: :street }\n  def r0 = Customer.first!.reload\n\n"]] }.freeze
CASES = [["composed", nil, ":odd", "Customer#r0"]].freeze
