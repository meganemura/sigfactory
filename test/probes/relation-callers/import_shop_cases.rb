# frozen_string_literal: true

# The imported name hides the module that the checker sees. Ruby does
# not mix it into Basket, so the Integer still reaches the class method.
SHOP = {
  "write" => {
    "app/models/order/sifted.rb" => <<~CODE,
      module Order::Sifted
        extend ActiveSupport::Concern
        class_methods do
          def sift_rows(terms) = [terms.to_s]
        end
      end
    CODE
    "app/models/basket.rb" => "class Basket\n  delegate_missing_to :rows\n  def rows = Order.all\nend\n",
    "app/models/concerns/sifting.rb" => "module Sifting\n  def sift_rows(terms) = [terms.to_s]\nend\n",
    "sig/import.rbs" => "use Sifting as Other\nmodule Sifting\nend\nclass Basket\n  include Other\nend\n",
    "app/models/sifted_report.rb" => <<~CODE
      class SiftedReport
        def run
          Order.all.sift_rows("gift")
          Basket.new.sift_rows(7)
        end
      end
    CODE
  },
  "insert" => [["app/models/order.rb", "include Printable", "include Sifted\n  "]]
}.freeze
CASES = [["an imported module", nil, "7", "Order::Sifted::ClassMethods#sift_rows(terms)"]].freeze
