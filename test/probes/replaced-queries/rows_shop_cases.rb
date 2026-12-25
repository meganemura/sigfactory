# frozen_string_literal: true

# The rows that a query reads give other values than the database's.
SHOP = {
  "write" => {
    "config/initializers/sevens.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::Result.prepend(Module.new { def cast_values(*) = [:seven] }) }\n",
    "app/services/asking.rb" => "class Asking\n  def ids = Order.pluck(:id)\nend\n"
  }
}.freeze
CASES = [
  ["the values that a query plucks", nil, "[:seven]", "Asking#ids"]
].freeze
