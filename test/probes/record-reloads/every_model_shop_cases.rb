# A module that a library or an initializer mixes into Active Record's base
# stands behind the module that a model of its own has, and ahead of Active
# Record's.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_reloads.rb" => "module EveryReload\n  def reload(*) = (super; :odd)\nend\nActiveSupport.on_load(:active_record) { include EveryReload }\n"
  },
  "insert" => [["app/models/customer.rb", "  normalizes :email", "  def r0 = Coupon.first!.reload\n\n"]]
}.freeze
CASES = [["a reload on every model", nil, ":odd", "Customer#r0"]].freeze
