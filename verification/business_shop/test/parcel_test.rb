# frozen_string_literal: true

require_relative "../config/environment"
require "minitest/autorun"

class ParcelTest < Minitest::Test
  def setup
    super
    @parcel = Parcel.new
  end

  def test_label
    kind = :shipping
    @parcel.label(kind, "paid")
    public_send("check_#{kind}")
  end

  def check_shipping
    assert_equal "paid", @parcel.shipping_label
  end
end
