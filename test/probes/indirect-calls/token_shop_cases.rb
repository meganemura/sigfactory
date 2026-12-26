# frozen_string_literal: true

# Both lookups give nil before Swap.go and 7 after it in the booted shop.
SHOP = {
  "write" => {
    "app/models/swap.rb" => <<~RUBY
      class Swap
        def self.go
          ActiveRecord::Relation.class_eval { def find_by_token_for(*) = 7 }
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
  ["Customer.new.direct after Swap.go", nil, "7", "Customer#direct"],
  ["Customer.new.lookup after Swap.go", nil, "7", "Customer#lookup"]
].freeze
