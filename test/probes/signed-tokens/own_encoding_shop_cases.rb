# An encoding of its own can hand sign_encoded an object that is no String.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/signing.rb" => <<~'RUBY'
      class OddText
        def <<(_) = :odd
      end
      class ActiveSupport::MessageVerifier
        private def sign_encoded(_) = OddText.new << ""
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      generates_token_for :visit

      def k0 = signed_id(purpose: :share)
      def k1 = generate_token_for(:visit)

    RUBY
  ]
}.freeze
CASES = [
  ["signed_id own encoding", nil, ":odd", "Customer#k0"],
  ["generate_token_for own encoding", nil, ":odd", "Customer#k1"]
].freeze
