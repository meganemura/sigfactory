# A model that code run after the boot gives another _read_attribute, which
# every reader that Rails makes calls. The value is what Rails 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/late_fee.rb" => "class LateFee < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def shown = coupon_id\nend\n",
    "app/services/reading.rb" => <<~RUBY
      class Reading
        def self.change
          LateFee.class_eval do
            def _read_attribute(name, &) = super || "none"
          end
        end
      end
    RUBY
  }
}.freeze
CASES = [["_read_attribute after the boot", nil, '"none"', "LateFee#shown"]].freeze
