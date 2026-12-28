# frozen_string_literal: true

class Invoice
  def initialize(order)
    @order = order
  end

  def rows
    @order.invoice_lines.order(:id).map(&:description)
  end

  def total_cents
    @order.subtotal_cents + @order.shipping_cents
  end
end
