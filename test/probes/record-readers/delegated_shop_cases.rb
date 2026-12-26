# A method that delegates to a reader which a model below answers another way.
# The value is what Rails 8.1 gives where the association holds a PriceLow.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/price_top.rb" => "class PriceTop < ApplicationRecord\n  self.table_name = \"orders\"\nend\n",
    "app/models/price_low.rb" => "class PriceLow < PriceTop\n  def coupon_id = \"x\"\nend\n",
    "app/models/receipt.rb" => <<~RUBY
      class Receipt < ApplicationRecord
        self.table_name = "orders"

        belongs_to :price, class_name: "PriceTop", foreign_key: :customer_id, optional: true
        delegate :coupon_id, to: :price, prefix: true, allow_nil: true

        def shown = price_coupon_id

        def read = price&.coupon_id
      end
    RUBY
  }
}.freeze
CASES = [["a delegate", nil, '"x"', "Receipt#price_coupon_id"], ["a call of it", nil, '"x"', "Receipt#shown"], ["a read", nil, '"x"', "Receipt#read"]].freeze
