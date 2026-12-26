# frozen_string_literal: true
# One delivery gets a method of its own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/receipt_sender.rb" => <<~'RUBY'
      class ReceiptSender
        def later(order)
          delivery = ReceiptMailer.receipt(order)
          def delivery.deliver_later(*) = 7
          delivery.deliver_later
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["a def on one delivery", nil, "7", "ReceiptSender#later"]
].freeze
