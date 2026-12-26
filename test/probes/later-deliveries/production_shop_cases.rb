# frozen_string_literal: true
# The settings of production, which did not boot, name another job.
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
          nil
        end
      end
    RUBY
    "app/models/loud_queue.rb" => <<~'RUBY',
      class LoudQueue
        def self.set(*) = self
        def self.perform_later(...) = 7
      end
    RUBY
    "config/database.yml" => <<~'RUBY',
      development:
        adapter: sqlite3
        database: db/development.sqlite3
      production:
        adapter: sqlite3
        database: db/development.sqlite3
    RUBY
    "config/environments/production.rb" => <<~'RUBY'
      Rails.application.configure do
        config.secret_key_base = "x"
        config.action_mailer.delivery_job = "LoudQueue"
      end
    RUBY
  }
}.freeze
CASES = [
  ["deliver_later, production", nil, "7", "ReceiptSender#later"]
].freeze
