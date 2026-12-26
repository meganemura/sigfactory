# frozen_string_literal: true

# Both collection helpers send the singular strategy to their receiver.
SHOP = {
  "write" => {
    "test/factories/customers.rb" => <<~RUBY,
      FactoryBot.define do
        factory :customer do
          name { "Ann" }
          email { "ann@example.com" }
        end
      end
    RUBY
    "config/initializers/factories.rb" => "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n",
    "app/services/order_examples.rb" => <<~RUBY
      class OrderExamples
        include FactoryBot::Syntax::Methods
        def create(*) = 7
        def made = create_list(:customer, 2).fetch(1)
        def paired = create_pair(:customer).first
        def ordinary = 2
        def stubbed = build_stubbed_pair(:customer).fetch(1)
        private def build_stubbed(*) = 8
      end
      class SpecialExamples < OrderExamples
        def by_parent = create_list(:customer, 2).last
      end
      module CustomStrategy
        def build(*) = 9
      end
      class MixedExamples
        include FactoryBot::Syntax::Methods
        include CustomStrategy
        def built = build_pair(:customer).fetch(0)
      end
      class ExtendedExamples
        extend FactoryBot::Syntax::Methods
        def self.create(*) = 10
        def self.made = create_list(:customer, 1).first
      end
    RUBY
  }
}.freeze
CASES = [
  ["list on an overriding class", nil, "7", "OrderExamples#made"],
  ["pair on an overriding class", nil, "7", "OrderExamples#paired"],
  ["private stub strategy", nil, "8", "OrderExamples#stubbed"],
  ["inherited strategy", nil, "7", "SpecialExamples#by_parent"],
  ["later mixin", nil, "9", "MixedExamples#built"],
  ["extended receiver", nil, "10", "ExtendedExamples.made"],
  ["independent result", nil, "2", "OrderExamples#ordinary"]
].freeze
