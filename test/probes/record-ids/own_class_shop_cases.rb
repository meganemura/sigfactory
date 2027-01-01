# dom_id gives what dom_class gives for a class, which the app may define
# again on the class that calls it.
# The values are what a run of Action View 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      include ActionView::RecordIdentifier

      def dom_class(*) = :odd
      def k0 = dom_id(Coupon)

    RUBY
  ]
}.freeze
CASES = [["a dom_class of the app's own", nil, ":odd", "Customer#k0"]].freeze
