# The block of a scope extends the relation it gives, and its records are
# the ones that destroy_all walks.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  include Labelled", "  scope :odds, -> { all } do\n    def records = [Customer.new]\n  end\n\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.odds.destroy_all.first

    RUBY
  ]
}.freeze
CASES = [
  ["destroy_all of a scope with records of its own", nil, "Instance[[\"Customer\"]]", "Customer#k0"]
].freeze
