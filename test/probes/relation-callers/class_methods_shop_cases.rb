# frozen_string_literal: true

# A class method that a model takes from the class_methods block of a concern.
# Active Record answers its name on a relation and on a collection too, and
# hands the arguments on, so a call there passes a value as one on the class does.
# [name, the calls of the method, run-time value]
FORMS = {
  "on a relation" => ["Order.where(note: nil).%s(7)", "7"],
  "on a relation, a value of no type" => ["Order.where(note: nil).%s(JSON.parse(\"null\"))", "nil"],
  "on a collection of a record" => ["Customer.new.orders.%s(7)", "7"],
  "on a relation of a collection" => ["Customer.new.orders.where(note: nil).%s(7)", "7"],
  "on a scope" => ["Order.printable.%s(7)", "7"],
  "on the class (right)" => ["Order.%s(7)", "7"],
  "one class alone (right)" => ["Order.where(note: nil).%s(\"card\")", "\"card\""]
}.freeze
NAMES = FORMS.size.times.map { "sifted_orders#{_1}" }.freeze
SHOP = {
  "write" => {
    "app/models/order/sifted.rb" => <<~RUBY,
      module Order::Sifted
        extend ActiveSupport::Concern

        class_methods do
      #{NAMES.map { "    def #{_1}(terms) = where(note: terms.to_s)\n" }.join.chomp}
        end
      end
    RUBY
    "app/models/sifted_report.rb" => <<~RUBY
      class SiftedReport
        def words
      #{NAMES.map { "    Order.#{_1}(\"gift\")\n" }.join.chomp}
        end

        def others
      #{FORMS.values.zip(NAMES).map { |(call, _), name| "    #{format(call, name)}\n" }.join.chomp}
        end
      end
    RUBY
  },
  "insert" => [["app/models/order.rb", "include Printable", "include Sifted\n  "]]
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Order::Sifted::ClassMethods#sifted_orders#{at}(terms)"] }.freeze
