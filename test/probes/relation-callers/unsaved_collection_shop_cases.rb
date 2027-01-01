# frozen_string_literal: true

# A collection that the code puts an unsaved record into has a proxy of its own
# in the signatures, which declares again each class method that gives a record.
# A call there passes a value as one on any other collection does.
SHOP = {
  "write" => {
    "app/models/order/sifted.rb" => <<~RUBY,
      module Order::Sifted
        extend ActiveSupport::Concern

        class_methods do
          def chosen=(terms)
            find_by(note: terms.to_s)
          end

          def picked(terms) = find_by(note: terms.to_s)
        end
      end
    RUBY
    "app/models/sifted_report.rb" => <<~RUBY
      class SiftedReport
        def words
          Order.where(note: nil).chosen = "gift"
          Order.where(note: nil).picked("gift")
          Order.where(note: nil).owned = "gift"
        end

        def others
          customer = Customer.new
          customer.orders << Order.new(note: "gift")
          customer.orders.chosen = 7
          customer.orders.picked(7)
          customer.orders.owned = 7
        end
      end
    RUBY
  },
  "insert" => [["app/models/order.rb", "include Printable", "include Sifted\n\n  def self.owned=(terms)\n    find_by(note: terms.to_s)\n  end\n\n  "]]
}.freeze
CASES = [
  ["a concern's writer that gives a record", nil, "7", "Order::Sifted::ClassMethods#chosen=(terms)"],
  ["the same as a reader (right)", nil, "7", "Order::Sifted::ClassMethods#picked(terms)"],
  ["the model's own writer", nil, "7", "Order#self.owned=(terms)"]
].freeze
