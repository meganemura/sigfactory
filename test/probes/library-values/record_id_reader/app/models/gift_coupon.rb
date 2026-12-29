# frozen_string_literal: true

class GiftCoupon < Coupon
  def _read_attribute(name, &block) = name.to_s == "id" ? code : super
end
