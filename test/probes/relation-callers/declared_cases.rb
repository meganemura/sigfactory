# frozen_string_literal: true

# A call that the checker gives to another declaration of the name: one that a
# person wrote, or one that sigfactory writes for delegate_missing_to.
# [name, the calls with a String, the call with 7, the owner]
C = "Order::Sifted::ClassMethods"
FORMS = {
  "the model's class, by hand" => ["Order.where(note: nil).%s(\"gift\")", "Order.%s(7)", C],
  "the model's class, by hand, beside another collection" => ["Customer.new.orders.%s(\"gift\")", "Order.%s(7)", C],
  "a delegator to a relation, by hand" => ["Order.where(note: nil).%s(\"gift\")", "Basket.new.%s(7)", C],
  "no line by hand (right)" => ["Order.where(note: nil).%s(\"gift\")", "Order.%s(7)", C],
  "a method of records and of the class, through an item" => ["Order.where(note: nil).%s(\"gift\")", "LineItem.new.%s(7)", "Shared"],
  "a method of records, through an item" => ["Order.new.%s(\"gift\")", "LineItem.new.%s(7)", "Shared"],
  "the class and a hand line, beside another model" => ["Coupon.%s(\"gift\")", "Order.%s(7)", "Twice::ClassMethods"],
  "the model's class, by hand, beside a model with none" => ["Coupon.all.%s(\"gift\")", "Order.%s(7)", "Twice::ClassMethods"],
  "a module included only in RBS" => ["Order.all.%s(\"gift\")", "Basket.new.%s(7)", C],
  "a module extended only in RBS" => ["Order.all.%s(\"gift\")", "Order.%s(7)", C],
  "a module defined in Ruby but extended only in RBS" => ["Order.all.%s(\"gift\")", "Order.%s(7)", C],
  "a module defined in Ruby but included only in RBS" => ["Order.all.%s(\"gift\")", "Basket.new.%s(7)", C],
  "a Ruby ancestor of a module included only in RBS" => ["Order.all.%s(\"gift\")", "Basket.new.%s(7)", C],
  "a module named only by its generated signature" => ["Order.all.%s(\"gift\")", "Basket.new.%s(7)", C]
}.freeze
NAMES = FORMS.size.times.map { "sifted#{_1}" }.freeze
HAND = [0, 1, 6, 7].freeze
def self.defs(owner) = FORMS.values.zip(NAMES).select { |(_, _, o), _| o == owner }.map { |_, n| "    def #{n}(terms) = [terms.to_s]\n" }.join
SHOP = {
  "write" => {
    "app/models/order/sifted.rb" => "module Order::Sifted\n  extend ActiveSupport::Concern\n\n  class_methods do\n#{defs(C)}  end\nend\n",
    "app/models/concerns/twice.rb" => "module Twice\n  extend ActiveSupport::Concern\n\n  class_methods do\n#{defs("Twice::ClassMethods")}  end\nend\n",
    "app/models/concerns/shared.rb" => "module Shared\n#{defs("Shared")}end\n",
    "app/models/basket.rb" => "class Basket\n  delegate_missing_to :rows\n\n  def rows = Order.all\nend\n",
    "app/models/concerns/inner_sifting.rb" => "module InnerSifting\n  def sifted12(terms) = [terms.to_s]\nend\n",
    "app/models/concerns/other_sifting.rb" => "module OtherSifting\n  include InnerSifting\n  def sifted10(terms) = [terms.to_s]\n  def sifted11(terms) = [terms.to_s]\nend\n",
    "app/models/concerns/generated_sifting.rb" => "module GeneratedSifting\n  def sifted13(terms) = [terms.to_s]\nend\n",
    "sig/hand.rbs" => <<~RBS,
      module Sifting
        def sifted8: (untyped) -> ::Array[::String]
        def sifted9: (untyped) -> ::Array[::String]
      end
      module OtherSifting
        def sifted10: (untyped) -> ::Array[::String]
        def sifted11: (untyped) -> ::Array[::String]
      end
      class Order
        extend OtherSifting
        extend Sifting
      #{HAND.map { "  def self.sifted#{_1}: (untyped) -> ::Array[::String]" }.join("\n")}
      end
      class Basket
        include GeneratedSifting
        include OtherSifting
        include Sifting
        def sifted2: (untyped) -> ::Array[::String]
      end
    RBS
    "app/models/sifted_report.rb" => "class SiftedReport\n  def words\n#{FORMS.values.zip(NAMES).map { |(a, _, _), n| "    #{format(a, n)}\n" }.join}  end\n\n  def others\n#{FORMS.values.zip(NAMES).map { |(_, b, _), n| "    #{format(b, n)}\n" }.join}  end\nend\n"
  },
  "insert" => [["app/models/order.rb", "include Printable", "include Sifted\n  include Twice\n  include Shared\n  extend Shared\n\n  "], ["app/models/coupon.rb", "include Labelled", "include Twice\n  "]]
}.freeze
CASES = FORMS.zip(NAMES).map { |(label, (_, _, owner)), n| [label, nil, "7", "#{owner}##{n}(terms)"] }.freeze
