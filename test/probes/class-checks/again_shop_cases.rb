# frozen_string_literal: true

# The body runs again with another value than the caller passed.
SHOP = {
  "write" => {
    "app/models/gate.rb" => <<~RUBY
      class Gate
        def by_check(row)
          raise TypeError unless Customer === row

          1
        rescue TypeError
          row = Customer.first!
          retry
        end

        def by_method(row)
          row.email
          1
        rescue NoMethodError
          row = Customer.first!
          retry
        end

        def handed(row)
          by_check_alone(row)
          1
        rescue TypeError
          row = Customer.first!
          retry
        end

        def by_check_alone(row)
          raise TypeError unless Customer === row

          1
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["CC a retry after a check", nil, "1", "Gate#by_check(row!)"],
  ["CC a retry after a missing method", nil, "1", "Gate#by_method(row!)"],
  ["CC a retry after a method that checks", nil, "1", "Gate#handed(row!)"]
].freeze
