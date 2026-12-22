# A fold by a literal name that mixes nothing takes no type away.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/local_count.rb" => "module LocalCount\n  def count = \"local\"\nend\n",
    "app/models/count_probe.rb" => <<~RUBY
      class CountProbe
        def change = [1, 2].reduce(:+) + [1, 2].reduce(0, &:+)

        def total = ::GiftCoupon.count
      end
    RUBY
  }
}.freeze
CASES = [
  ["GiftCoupon.count after a fold of numbers", nil, "3", "CountProbe#total"]
].freeze
