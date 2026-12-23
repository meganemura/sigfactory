# A module that a method puts in front of the verifier's class can answer
# encode, which Active Support defines on the class above it.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_encoding.rb" => <<~'RUBY'
      class OddText
        def <<(_) = self
        def then_odd = :odd
      end

      module OddEncoding
        def encode(*, **) = OddText.new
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
  ["signed_id later encoding", nil, ":odd", "Customer#k0"],
  ["generate_token_for later encoding", nil, ":odd", "Customer#k1"]
].freeze
