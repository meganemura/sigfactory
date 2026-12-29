# frozen_string_literal: true

# Overlay for shop_check.rb. A refusal on the definition itself cannot
# replace the diagnostics at the two predicates that read this value.
class Look
  def run
    item = Order.first!
    def item.id = Customer::Id[5]

    Order.where(id: item)
    Order.where.not(id: item)
    Order.where(id: Customer.first!)
  end
end
