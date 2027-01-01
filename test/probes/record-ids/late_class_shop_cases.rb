# The same, for a dom_class that a file puts on the module after the boot.
# The values are what a run of Action View 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "lib/odd_ids.rb" => "ActionView::RecordIdentifier.define_method(:dom_class) { |*| :odd }\n" },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      include ActionView::RecordIdentifier

      def k0 = dom_id(Coupon)

    RUBY
  ]
}.freeze
CASES = [["a dom_class defined again after the boot", nil, ":odd", "Customer#k0"]].freeze
