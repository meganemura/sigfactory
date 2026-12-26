# frozen_string_literal: true

# Changing the method on an unrelated class leaves the token queries alone.
SHOP = {
  "write" => {
    "app/models/swap.rb" => <<~RUBY
      class Swap
        def self.go
          Swap.class_eval { def find_by_token_for(*) = 7 }
        end
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  include Labelled", <<~RUBY.gsub(/^(?=.)/, "  ")]
      generates_token_for :visit
      def lookup = Customer.where(id: 0).find_by_token_for(:visit, "none")
      def direct = Customer.find_by_token_for(:visit, "none")

    RUBY
  ]
}.freeze
CASES = [
  ["token on the class", nil, "nil", "Customer#direct"],
  ["token on a relation", nil, "nil", "Customer#lookup"]
].freeze
