# A model extended after the boot by a name the app gives to extend, so no
# text calls a mixer by Ruby's own name.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/local_count.rb" => "module LocalCount\n  def count = \"local\"\nend\n",
    "app/models/count_probe.rb" => <<~RUBY
      class CountProbe
        class << ::GiftCoupon
          alias attach extend
        end

        def fake = ::GiftCoupon.attach(LocalCount)

        def total = ::GiftCoupon.count
      end
    RUBY
  }
}.freeze
CASES = [
  ["GiftCoupon.count after a method extends it by another name", nil, "\"local\"", "CountProbe#total"]
].freeze
