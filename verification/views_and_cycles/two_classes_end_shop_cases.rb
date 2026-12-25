# frozen_string_literal: true

# A def that changes a list and ends with a value of two classes at once. truth.rb gives Ruby's values.
MAKER = "class Maker\n  def go(ids = [])\n    ids << 1\n%s\n  end\nend\n"
of = ->(ending, more = {}) { { "app/models/maker.rb" => format(MAKER, ending) }.merge(more) }
bag = { "app/models/bag.rb" => "class Bag < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :line_items, foreign_key: :order_id, extend: AddedUp\nend\n", "app/models/added_up.rb" => "module AddedUp\n  def size = \"many\"\nend\n" }
one = "Order.new"
FORMS = {
  "right" => [of.("    ReceiptMailer.receipt(#{one})"), "Maker.new.go.class.name", "\"ActionMailer::MessageDelivery\""],
  "with" => [of.("    ReceiptMailer.with(a: 1).receipt(#{one})"), "Maker.new.go.class.name", "\"ActionMailer::Parameterized::MessageDelivery\""],
  "maybe" => [of.("    ReceiptMailer.receipt(#{one}) if ids.size > 5"), "Maker.new.go.inspect", "\"nil\""],
  "later" => [of.("    ReceiptMailer.receipt(#{one}).deliver_later"), "Maker.new.go.class.name", nil],
  "own_action" => [of.("    ReceiptMailer.receipt(#{one})", "config/initializers/mails.rb" => "Rails.application.config.to_prepare { ReceiptMailer.define_singleton_method(:receipt) { |*| 1 } }\n"), "Maker.new.go.class.name", "\"Integer\""],
  "own_prepended" => [of.("    ReceiptMailer.receipt(#{one})", "config/initializers/mails.rb" => "module Quiet\n  def receipt(*) = 1\nend\nRails.application.config.to_prepare { ReceiptMailer.singleton_class.prepend(Quiet) }\n"), "Maker.new.go.class.name", "\"Integer\""],
  "extended" => [of.("    Bag.new.line_items", bag), "Maker.new.go.size", "\"many\""],
  "extended_size" => [of.("    Bag.new.line_items.size", bag), "Maker.new.go", "\"many\""],
  "break" => [of.("    ReceiptMailer.receipt(#{one}).tap { break 1 }"), "Maker.new.go.class.name", "\"Integer\""],
  "ensure" => [of.("    ReceiptMailer.receipt(#{one})\n  rescue ArgumentError\n    1"), "Maker.new.go.class.name", nil]
}.freeze
form = ENV.fetch("ONLY", "right")
files, go, value = FORMS.fetch(form)
SHOP = { "write" => files }.freeze
CASES = [["end_#{form}", go, value || "1", "Maker#go"]].freeze
