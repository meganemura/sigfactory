# A constant of the name can be put in place by its symbol, after the boot.
# Every call that the object does not define goes through method_missing.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_text.rb" => <<~'RUBY'
      class OddText
        def <<(_) = self
        def self.method_missing(*, **) = new
        def self.respond_to_missing?(*) = true
        def to_str = "x"
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      def self.encode_oddly = Object.const_set(:Base64, OddText)
      generates_token_for :visit

      def k0 = signed_id(purpose: :share)
      def k1 = generate_token_for(:visit)
      def k2 = ActiveSupport::MessageVerifier.new("key").generate("a")

    RUBY
  ]
}.freeze
CASES = [
  ["signed_id set base64", nil, ":odd", "Customer#k0"],
  ["generate_token_for set base64", nil, ":odd", "Customer#k1"],
  ["generate of a verifier set base64", nil, ":odd", "Customer#k2"]
].freeze
