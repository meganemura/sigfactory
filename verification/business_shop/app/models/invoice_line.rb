# frozen_string_literal: true

class InvoiceLine < ActiveRecord::Base
  belongs_to :order

  def amount_cents
    quantity * unit_price_cents
  end

  def description
    "#{quantity} × #{product}"
  end
end
