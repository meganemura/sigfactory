# An initializer can give every model another verifier, by a name that
# no text spells whole.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/signing.rb" => <<~'RUBY'
      odd = Class.new { def generate(*, **) = :odd }.new
      ActiveSupport.on_load(:active_record) { %w[signed_id generated_token].each { |kind| public_send("#{kind}_verifier=", odd) } }
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      generates_token_for :visit

      def k0 = signed_id(purpose: :share)
      def k1 = generate_token_for(:visit)
      def k2 = Customer.find_by_token_for(:visit, "none")
      def k3 = Customer.where(id: 0).find_by_token_for(:visit, "none")

    RUBY
  ]
}.freeze
CASES = [
  ["signed_id boot verifier", nil, ":odd", "Customer#k0"],
  ["generate_token_for boot verifier", nil, ":odd", "Customer#k1"]
].freeze
