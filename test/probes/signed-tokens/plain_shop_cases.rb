# The control: each class signs with the verifier Rails gives it, so both
# keep their String.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      generates_token_for :visit

      def k0 = signed_id(purpose: :share)
      def k1 = generate_token_for(:visit)

    RUBY
  ]
}.freeze
CASES = [
  ["signed_id plain", nil, "\"text\"", "Customer#k0"],
  ["generate_token_for plain", nil, "\"text\"", "Customer#k1"]
].freeze
