# frozen_string_literal: true

# A string of the mapping is not frozen, and code of the app gives it an `==`
# of its own after the boot. The value of a new record is that very string.
SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "app/models/payable.rb" => "module Payable\n  def paid? = 9\nend\n",
    "app/models/voucher.rb" => <<~RUBY
      class Voucher < ApplicationRecord
        self.table_name = "orders"
        include Payable
        enum :status, { pending: "pending".dup, paid: "paid" }, default: "pending"

        def sample
          word = Voucher.statuses["pending"]
          def word.==(other) = 43
          Voucher.new.paid?
        end
      end
    RUBY
  }
}.freeze

CASES = [
  ["a value that is changed later", nil, "43", "Voucher#sample"],
  ["the concern's own method", nil, "9", "Payable#paid?"]
].freeze
