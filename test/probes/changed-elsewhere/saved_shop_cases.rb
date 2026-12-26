# A save of one record runs a callback that clears an association of another
# one, between the test of that association and its next read.
# The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/clearing.rb" => <<~RUBY,
      class Clearing
        def self.on(order)
          Coupon.before_save { order.customer = nil; throw :abort }
          nil
        end
      end
    RUBY
    "app/models/visit.rb" => <<~RUBY
      class Visit
        def last
          order = Order.new(customer: Customer.new(name: "buyer"))
          Clearing.on(order)
          return "none" unless order.customer
          Coupon.new.save
          order.customer
        end

        def branch
          order = Order.new(customer: Customer.new(name: "buyer"))
          Clearing.on(order)
          if order.customer
            Coupon.new.save
            order.customer
          else
            "none"
          end
        end

        def both
          order = Order.new(customer: Customer.new(name: "buyer"))
          Clearing.on(order)
          order.customer && Coupon.new.save.nil? || order.customer
        end

        def handed
          order = Order.new(customer: Customer.new(name: "buyer"))
          Clearing.on(order)
          return "none" unless order.customer
          Coupon.new.save
          keep(order.customer)
        end

        def stored
          order = Order.new(customer: Customer.new(name: "buyer"))
          Clearing.on(order)
          return "none" unless order.customer
          Coupon.new.save
          @kept = order.customer
          1
        end

        def saved
          order = Order.new(customer: Customer.new(name: "buyer"))
          Clearing.on(order)
          customer = order.customer
          return "none" unless customer
          Coupon.new.save
          customer
        end

        private

        def keep(customer) = customer
      end
    RUBY
  }
}.freeze
CASES = [
  ["the last value", nil, "nil", "Visit#last"],
  ["in a branch", nil, "nil", "Visit#branch"],
  ["behind and", nil, "nil", "Visit#both"],
  ["handed on", nil, "nil", "Visit#handed"],
  ["stored", nil, "nil", "Visit@kept"],
  ["kept in a local", nil, "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]", "Visit#saved"]
].freeze
