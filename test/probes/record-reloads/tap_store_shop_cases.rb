# Two of the reloads end with `tap` on the record, and Rails made the model a
# `tap` of its own: store :settings, accessors: [:tap].
# [name, nil, run-time value, target]
SHOP = { "insert" => [["app/models/customer.rb", "  normalizes :email", "  store :settings, accessors: [:tap]\n  def r0 = Customer.first!.reload\n\n"]] }.freeze
CASES = [["store", nil, "nil", "Customer#r0"]].freeze
