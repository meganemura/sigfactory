# A model can hold tokens of another kind than Active Record's.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_token.rb" => <<~'RUBY'
      class OddToken
        def generate_token(_) = :odd
        def resolve_token(_) = :odd
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      def self.token_definitions = { visit: OddToken.new }
      generates_token_for :visit

      def k0 = signed_id(purpose: :share)
      def k1 = generate_token_for(:visit)
      def k2 = Customer.find_by_token_for(:visit, "none")
      def k3 = Customer.where(id: 0).find_by_token_for(:visit, "none")

    RUBY
  ]
}.freeze
CASES = [
  ["generate_token_for own definitions", nil, ":odd", "Customer#k1"],
  ["find_by_token_for own definitions", nil, ":odd", "Customer#k2"],
  ["find_by_token_for of a relation own definitions", nil, ":odd", "Customer#k3"]
].freeze
