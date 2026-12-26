# with_lock runs its block in the record's own transaction, which a model
# may define again, and so may the model's class.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  include Labelled", "  def transaction(...) = (super; :odd)\n\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.first!.with_lock { 1 }

    RUBY
  ]
}.freeze
CASES = [["the record's transaction defined again", nil, ":odd", "Customer#k0"]].freeze
