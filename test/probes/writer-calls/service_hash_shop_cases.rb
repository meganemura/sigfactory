# frozen_string_literal: true

# A model with an attr_accessor written in one method, alongside an unrelated
# plain class built from a hash with `new(**row)` and an unrelated module that
# defines `method_missing` (which sets KeyedWriters' global `@nested` to nil).
COUPON = <<~RUBY
  # frozen_string_literal: true

  class Coupon < ApplicationRecord
    include Labelled

    attribute :code, UpcaseString.new
    thread_mattr_accessor :issuing, default: true

    attr_accessor :token

    def issue_token
      self.token = "one-time"
      token
    end

    has_many :orders do
      def paid_total
        where(status: "paid").sum(:total)
      end
    end
  end
RUBY

PRICE = <<~RUBY
  # frozen_string_literal: true

  class Price
    def self.all(rows) = rows.map { |row| new(**row) }

    def initialize(name:, amount:)
      @name = name
      @amount = amount
    end
  end
RUBY

DYNAMIC_MOD = <<~RUBY
  # frozen_string_literal: true

  module UnrelatedDynamic
    def method_missing(name, *args, **kwargs, &block) = super
  end
RUBY

SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/coupon.rb" => COUPON,
    "app/services/price.rb" => PRICE,
    "app/services/price_runner.rb" => "class PriceRunner\n  def run(rows) = Price.all(rows)\nend\n",
    "app/services/unrelated_dynamic.rb" => DYNAMIC_MOD
  }
}.freeze

CASES = [
  ["KW0 coupon token unaffected by Price.new(**row) + unrelated method_missing", nil, "\"one-time\"", "Coupon#issue_token"],
  ["KW1 coupon token reader", nil, "\"one-time\"", "Coupon#token"]
].freeze
