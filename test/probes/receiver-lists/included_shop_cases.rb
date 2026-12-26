# frozen_string_literal: true

# Check the receiver list with check_list.rb as well as the return values.
# The call to total on Alternate cannot be found by following Order alone.
SHOP = {
  "insert" => [["app/models/order.rb", "  include Printable", "  include Quoted\n"]],
  "write" => {
    "app/models/quoted.rb" => <<~RUBY,
      module Quoted
        extend ActiveSupport::Concern

        def quote_total = total
      end
    RUBY
    "app/models/source_pair.rb" => "module SourcePair; def self.values; key = %w[quote total].join('_').to_sym; [Order.included_modules.find { |m| m.instance_methods(false).include?(key) }, key]; end; end\n",
    "app/models/alternate.rb" => <<~RUBY
      class Alternate
        def total = "red"
        def read = (source, key = SourcePair.values; source.instance_method(key).bind_call(self))
        def read_bound = (source, key = SourcePair.values; source.public_instance_method(key).bind(self).call)
        def stable = 7
      end
    RUBY
  }
}.freeze
CASES = [
  ["Alternate.new.read", nil, '"red"', "Alternate#read"],
  ["Alternate.new.read_bound", nil, '"red"', "Alternate#read_bound"],
  ["Alternate.new.stable", nil, "7", "Alternate#stable"]
].freeze
