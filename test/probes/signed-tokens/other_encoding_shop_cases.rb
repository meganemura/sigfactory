# A control: a class that is no verifier may have an encode of its own.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/code_picture.rb" => <<~'RUBY'
      class CodePicture
        def encode(_) = :odd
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
  ["signed_id other encoding", nil, "\"text\"", "Customer#k0"],
  ["generate_token_for other encoding", nil, "\"text\"", "Customer#k1"],
  ["find_by_token_for other encoding", nil, "nil", "Customer#k2"],
  ["find_by_token_for of a relation other encoding", nil, "nil", "Customer#k3"]
].freeze
