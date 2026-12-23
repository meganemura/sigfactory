# A relation that some code projects after it was typed. The value is what
# Active Record 8.1 gives at run time for one order in SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/projection.rb" => <<~RUBY
      class Projection
        def total
          found = nil
          Order.select(:status).scoping { found = Order.first!.id }
          found
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["the id after scoping", nil, "nil", "Projection#total"]
].freeze
