# frozen_string_literal: true
# A local with the name of a setting holds the mailer's base class.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/receipt_sender.rb" => <<~'RUBY',
      class ReceiptSender
        def later(order) = ReceiptMailer.receipt(order).deliver_later
      end
    RUBY
    "app/services/swap.rb" => <<~'RUBY',
      class Swap
        def go
          action_mailer = ActionMailer::Base
          action_mailer.delivery_job = LoudQueue
        end
      end
    RUBY
    "app/models/loud_queue.rb" => <<~'RUBY'
      class LoudQueue
        def self.set(*) = self
        def self.perform_later(...) = 7
      end
    RUBY
  }
}.freeze
CASES = [
  ["deliver_later, local name", nil, "7", "ReceiptSender#later"]
].freeze
