# A model extended after the boot by a mixer that no text calls by its name.
# Ruby asks the only argument for its to_str, and a class of Ruby's own may
# be given one. The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/local_count.rb" => "module LocalCount\n  def count = \"local\"\nend\n",
    "app/models/count_probe.rb" => <<~RUBY
      class Array
        def to_str = "extend"
      end

      class CountProbe
        def change = [::GiftCoupon, LocalCount].reduce([])

        def total = ::GiftCoupon.count
      end
    RUBY
  }
}.freeze
CASES = [
  ["GiftCoupon.count after a fold whose name is an array literal extends it", nil, "\"local\"", "CountProbe#total"]
].freeze
