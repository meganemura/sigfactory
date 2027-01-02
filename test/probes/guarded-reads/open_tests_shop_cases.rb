# frozen_string_literal: true
BODIES = {
  "plain" => "@customer && label(@customer)", "after a call" => "drop\n    @customer && label(@customer)", "after another" => "other\n    @customer && label(@customer)",
  "keyword" => "other\n    @customer && mark(customer: @customer)", "keyword alone" => "@customer && mark(customer: @customer)", "direct" => "other\n    @customer && @customer.name",
  "ternary" => "other\n    x = @customer && mark(customer: @customer)\n    x"
}.freeze
SHOP = { "write" => BODIES.values.each_with_index.to_h { |b, i| ["app/models/keeper#{i}.rb", <<~RUBY] } }.freeze
  class Keeper#{i}
    def initialize = @customer = Customer.find_by(name: "nobody")

    def run
      #{b}
    end

    def drop = @customer = nil
    def other = 1

    private

    def label(customer) = customer.name
    def mark(customer:) = customer.name
  end
RUBY
CASES = BODIES.keys.each_with_index.map { |n, i| ["guard #{n}", nil, "nil", "Keeper#{i}#run"] }.freeze
