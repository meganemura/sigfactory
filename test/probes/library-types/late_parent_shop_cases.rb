# A method that a class between the caller's and Active Record's gets after
# the boot: GiftCoupon inherits from Coupon, and Coupon from
# ApplicationRecord. The library's method stands above all of them.
# The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/late_parent.rb" => <<~RUBY
      class LateParent
        def fake
          Coupon.define_singleton_method(:count) { "local" }
          ApplicationRecord.class_eval { def save! = "local" }
          Comment.define_singleton_method(:exists?) { |*| "local" }
        end

        def count = GiftCoupon.count

        def save = GiftCoupon.new.save!

        def beside_it = GiftCoupon.exists?
      end
    RUBY
  }
}.freeze
CASES = [
  ["count after the parent gets its own", nil, "\"local\"", "LateParent#count"],
  ["save! after the parent's parent gets its own", nil, "\"local\"", "LateParent#save"],
  ["exists? after a class beside it gets its own", nil, "false", "LateParent#beside_it"]
].freeze
