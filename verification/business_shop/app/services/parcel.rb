# frozen_string_literal: true

class Parcel
  attr_accessor :shipping_label, :return_label

  def label(kind, value)
    public_send("#{kind}_label=", value)
  end

  def self.for_order(reference)
    Order.find_by(reference: reference).note # bug: note - missing order
  end
end
