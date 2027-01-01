# valid? gives nil where an around callback never yields, and invalid? gives
# true there.
# The values are what a run of Active Model and Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/parcel_form.rb" => <<~RUBY
      class ParcelForm
        include ActiveModel::Model
        include ActiveModel::Validations::Callbacks

        set_callback(:validation, :around) { |_form, _block| nil }

        def k0 = valid?
        def k1 = invalid?
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.new.valid?
      def k1 = Coupon.new.invalid?
      def k2 = Coupon.new.valid?(:shipping)

    RUBY
  ]
}.freeze
CASES = [
  ["an object whose around callback keeps the block", nil, "nil", "ParcelForm#k0"],
  ["the other question of that object", nil, "true", "ParcelForm#k1"],
  ["a record that is not valid", nil, "false", "Customer#k0"],
  ["the other question of a record", nil, "true", "Customer#k1"],
  ["a context", nil, "false", "Customer#k2"]
].freeze
