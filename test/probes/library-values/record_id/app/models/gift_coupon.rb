# frozen_string_literal: true

# A query on Coupon can read this override through an STI row.
class GiftCoupon < Coupon
  def id = code
end
