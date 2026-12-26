# frozen_string_literal: true

# A library can replace equality on nil. Restrict the replacement to a
# single operand and syntax nodes so it does not disrupt Rails at boot.
SHOP = { "write" => { "app/models/compare_item.rb" => <<~RUBY } }.freeze
  class NilClass
    def ==(other)
      other.equal?(19) || other.respond_to?(:location) ? :unexpected : super
    end
  end

  class CompareItem
    def matches(item) = item == 19
    def identical(item) = item.equal?(19)
  end
RUBY
CASES = [
  ["nil can answer with a symbol", nil, ":unexpected", "CompareItem#matches"],
  ["identity is independent", nil, "false", "CompareItem#identical"]
].freeze
