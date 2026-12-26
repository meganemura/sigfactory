# frozen_string_literal: true
# A file of packs/, which an initializer autoloads, makes the change.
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
          Mover.go
        end
      end
    RUBY
    "config/initializers/packs.rb" => <<~'RUBY',
      Rails.autoloaders.main.push_dir(Rails.root.join("packs/billing").to_s)
    RUBY
    "app/models/loud_queue.rb" => <<~'RUBY',
      class LoudQueue
        def self.set(*) = self
        def self.perform_later(...) = 7
      end
    RUBY
    "packs/billing/mover.rb" => <<~'RUBY'
      class Mover
        def self.go = ReceiptMailer.delivery_job = LoudQueue
      end
    RUBY
  }
}.freeze
CASES = [
  ["deliver_later, packs", nil, "7", "ReceiptSender#later"]
].freeze
