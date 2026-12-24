# frozen_string_literal: true
# The app gives the delivery another method on its way to the queue.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/receipt_sender.rb" => <<~'RUBY',
      class ReceiptSender
        def later(order) = ReceiptMailer.receipt(order).deliver_later
        def strict(order) = ReceiptMailer.receipt(order).deliver_later!(wait: 60)
        def copied(order) = ReceiptMailer.with(copy: true).receipt(order).deliver_later
      end
    RUBY
    "app/models/loud_delivery.rb" => <<~'RUBY'
      class LoudDelivery
        def swap = ActionMailer::MessageDelivery.prepend(Module.new { def enqueue_delivery(*) = 7 })
      end
    RUBY
  }
}.freeze
CASES = [
  ["deliver_later", nil, "7", "ReceiptSender#later"],
  ["deliver_later!", nil, "7", "ReceiptSender#strict"],
  ["a mail with params", nil, "7", "ReceiptSender#copied"]
].freeze
