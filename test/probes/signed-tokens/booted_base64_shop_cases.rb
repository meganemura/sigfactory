# An initializer can put a module in front of Base64's own encoders.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_text.rb" => <<~'RUBY',
      class OddText
        def <<(_) = self
        def to_str = "x"
      end
    RUBY
    "config/initializers/encoding.rb" => <<~'RUBY'
      require "base64"
      Base64.singleton_class.prepend(Module.new do
        %w[urlsafe strict].each { |kind| define_method("#{kind}_encode64") { |*, **| OddText.new } }
      end)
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
  ["signed_id booted base64", nil, ":odd", "Customer#k0"],
  ["generate_token_for booted base64", nil, ":odd", "Customer#k1"]
].freeze
