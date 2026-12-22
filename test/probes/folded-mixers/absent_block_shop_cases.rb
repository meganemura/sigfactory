# A model extended after the boot by a mixer that no text calls by its name.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/local_count.rb" => "module LocalCount\n  def count = \"local\"\nend\n",
    "app/models/count_probe.rb" => <<~RUBY
      class CountProbe
        def change = [::GiftCoupon, LocalCount].reduce("extend", &nil)

        def total = ::GiftCoupon.count
      end
    RUBY
  }
}.freeze
CASES = [
  ["GiftCoupon.count after a fold with no block behind its ampersand extends it", nil, "\"local\"", "CountProbe#total"]
].freeze
