# frozen_string_literal: true

class DispatchNote
  def self.lookup(reference)
    order = Order.find_by(reference: reference)
    new(order) if order
  end

  def initialize(order)
    @order = order
  end

  def recipient
    @order.customer&.email
  end

  def display_reference
    @order.reference.strip.upcase
  end

  def instructions
    @order.note&.strip.presence || "Collect at the counter"
  end
end
