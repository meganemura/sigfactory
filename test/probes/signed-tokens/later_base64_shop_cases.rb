# The same after the boot, on the object Base64 itself.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_text.rb" => <<~'RUBY'
      class OddText
        def <<(_) = self
        def to_str = "x"
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      def self.encode_oddly = %i[urlsafe_encode64 strict_encode64].each { |name| Base64.define_singleton_method(name) { |*, **| OddText.new } }
      generates_token_for :visit

      def k0 = signed_id(purpose: :share)
      def k1 = generate_token_for(:visit)
      def k2 = Customer.find_by_token_for(:visit, "none")
      def k3 = Customer.where(id: 0).find_by_token_for(:visit, "none")

    RUBY
  ]
}.freeze
CASES = [
  ["signed_id later base64", nil, ":odd", "Customer#k0"],
  ["generate_token_for later base64", nil, ":odd", "Customer#k1"]
].freeze
