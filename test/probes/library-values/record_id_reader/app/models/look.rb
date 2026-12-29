# frozen_string_literal: true

# Shop overlay for shop_check.rb. The predicate builder sees the result
# of dispatch on the row, even if the call names only its parent.
class Look
  def run
    Order.where(coupon_id: Coupon.first!)
    Order.where.not(coupon_id: Coupon.first!)
    Coupon.where(id: Coupon.first!)
    Order.where(coupon_id: Customer.first!)
  end
end
