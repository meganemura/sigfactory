# frozen_string_literal: true
# Another new makes the jobs.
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
    "app/models/loud_new.rb" => <<~'RUBY'
      class LoudNew
        def enqueue(*) = 7
        def swap = ActionMailer::MailDeliveryJob.define_singleton_method(:new) { |*| LoudNew.allocate }
      end
    RUBY
  }
}.freeze
CASES = [
  ["deliver_later", nil, "7", "ReceiptSender#later"],
  ["deliver_later!", nil, "7", "ReceiptSender#strict"],
  ["a mail with params", nil, "7", "ReceiptSender#copied"]
].freeze
