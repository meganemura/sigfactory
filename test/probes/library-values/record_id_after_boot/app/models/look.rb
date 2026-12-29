# frozen_string_literal: true

# In a scratch Shop, changing the primary key after reflection makes
# Order#id return a Customer::Id. Both predicates still take Order::Id.
class Look
  def run
    Order.primary_key = :customer_id
    Order.where(id: Order.first!)
    Order.where.not(id: Order.first!)
  end
end
