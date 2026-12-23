# A record keeps its columns in a set that a call can write past the cast, so
# the reader gives whatever was put in. The file runs after the boot.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "lib/late.rb" => "module Late\n  def self.go(order)\n    order.instance_variables.grep(/attr/).each { |name| order.instance_variable_get(name).write_cast_value(\"total\", :odd) }\n  end\nend\n" },
  "insert" => [["app/models/order.rb", "belongs_to :customer", "def who = customer\n  def sum = total\n"]]
}.freeze
CASES = [["a value past the cast", nil, ":odd", "Order#sum"]].freeze
