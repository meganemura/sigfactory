# The control: each class signs with the verifier Rails gives it, so the texts
# keep their String and the finder its record or nil.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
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
  ["signed_id plain", nil, "\"text\"", "Customer#k0"],
  ["generate_token_for plain", nil, "\"text\"", "Customer#k1"],
  ["find_by_token_for plain", nil, "nil", "Customer#k2"],
  ["find_by_token_for of a relation plain", nil, "nil", "Customer#k3"]
].freeze
