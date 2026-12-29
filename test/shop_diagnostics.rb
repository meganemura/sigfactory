# frozen_string_literal: true

# The same planted errors are checked with and without the installed collection.
module ShopDiagnostics
  PLANTED = <<~RUBY
    # frozen_string_literal: true

    class Planted
      def run(customer)
        Order.where(nte: "gift")
        customer.orders.where(customer_id: Order::Id[1])
        LineItem.includes(:ordr).pluck(:quantity)
        Customer.order(:nmae)
        customer.orders.create!(totl: 3)
        Order.where(id: LineItem.select(:order_id)).joins(:customer).order(customers: { name: :asc })
      end
    end
  RUBY

  PLANTED_RBS = <<~RBS
    class Planted
      def run: (Customer customer) -> untyped
    end
  RBS

  ORDER_COLUMNS = "(columns: id, customer_id, coupon_id, status, total, placed_at, note, created_at, updated_at)"

  # What the check says of the shop, which routes to a controller it does not
  # have.
  ROUTE = "config/routes.rb:4:0: [warning] Cannot find the declaration of constant: `OrdersController`"
  STEEP = "#{ROUTE}\n"
end
