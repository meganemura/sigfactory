# frozen_string_literal: true

class Order < ActiveRecord::Base
  belongs_to :customer
  has_many :invoice_lines
  validate :chronological

  def chronological
    errors.add(:starts_at, :invalid) unless starts_at <= ends_at # bug: <= - unsaved times
  end

  def instructions
    note.strip # bug: strip - optional note
  end

  def label
    customer.name # bug: name - inactive customer
  end

  def tracking_number
    self.refrence # bug: refrence - reference
  end

  def item_count
    invoice_lines.sum(:quantity)
  end

  def subtotal_cents
    invoice_lines.sum(&:amount_cents)
  end

  def invoice
    Invoice.new(self)
  end
end
