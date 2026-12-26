# The same, put there by a method that runs after the boot.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_signing.rb" => <<~'RUBY'
      module OddSigning
        def generate(*, **) = :odd
        def self.start = ActiveSupport::MessageVerifier.prepend(self)
      end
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
  ["signed_id later module", nil, ":odd", "Customer#k0"],
  ["generate_token_for later module", nil, ":odd", "Customer#k1"]
].freeze
