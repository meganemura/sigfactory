# Rails returns the result of == on the database value. That result
# need not be a boolean when the application supplies the value.
SHOP = {
  "write" => {
    "app/models/invoice.rb" => <<~RUBY,
      class Invoice < ApplicationRecord
        self.table_name = "orders"

        module Lower
          def paid? = 9
        end
        include Lower

        class Flag < String
          def ==(other) = 43
        end
        enum :status, { pending: Flag.new("pending"), paid: "paid" }, default: "pending"

        def sample = Invoice.new.paid?
      end
    RUBY
    "app/models/receipt.rb" => <<~RUBY
      class Receipt < ApplicationRecord
        self.table_name = "orders"
        include Invoice::Lower
        enum :status, { pending: "pending", paid: "paid" }, default: "pending"

        def sample = Receipt.new.paid?

        private

        def attribute_for_database(name) = Invoice::Flag.new
      end
    RUBY
  }
}.freeze

CASES = [
  ["custom mapping value", nil, "43", "Invoice#sample"],
  ["custom database reader", nil, "43", "Receipt#sample"],
  ["shadowed method", nil, "9", "Invoice::Lower#paid?"]
].freeze
