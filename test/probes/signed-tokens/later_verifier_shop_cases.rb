# A method that runs after the boot can give the class another verifier.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_verifier.rb" => <<~'RUBY'
      class OddVerifier
        def generate(*, **) = :odd
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      def self.sign_oddly = %w[signed_id generated_token].each { |kind| public_send("#{kind}_verifier=", OddVerifier.new) }
      generates_token_for :visit

      def k0 = signed_id(purpose: :share)
      def k1 = generate_token_for(:visit)
      def k2 = Customer.find_by_token_for(:visit, "none")
      def k3 = Customer.where(id: 0).find_by_token_for(:visit, "none")

    RUBY
  ]
}.freeze
CASES = [
  ["signed_id later verifier", nil, ":odd", "Customer#k0"],
  ["generate_token_for later verifier", nil, ":odd", "Customer#k1"]
].freeze
