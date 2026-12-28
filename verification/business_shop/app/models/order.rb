# frozen_string_literal: true

class Order < ActiveRecord::Base
  belongs_to :customer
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
end
