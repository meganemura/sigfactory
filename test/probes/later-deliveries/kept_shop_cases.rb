# frozen_string_literal: true
# Nothing touches the way to the queue: each delivery gives the job or false.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/receipt_sender.rb" => <<~'RUBY'
      class ReceiptSender
        def later(order) = ReceiptMailer.receipt(order).deliver_later
        def strict(order) = ReceiptMailer.receipt(order).deliver_later!(wait: 60)
        def copied(order) = ReceiptMailer.with(copy: true).receipt(order).deliver_later
      end
    RUBY
  }
}.freeze
CASES = [
  ["deliver_later", nil, "false", "ReceiptSender#later"],
  ["deliver_later!", nil, "false", "ReceiptSender#strict"],
  ["a mail with params", nil, "false", "ReceiptSender#copied"]
].freeze
