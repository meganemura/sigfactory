# Models with a model below them that answers one of Rails's methods another
# way. A record of the lower one goes wherever the code takes the upper one,
# so a method that both run gives both values. The value is what Rails 8.1
# gives on the lower one.
# [name, nil, run-time value, target]
DECIMAL = "Instance[%w[BigDecimal Numeric Comparable Object Kernel BasicObject]]"
COUPON = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
BELOW = {
  # [the body of the upper one, of the lower one, what the shared method reads, the value]
  "Scale" => ["attribute :fee, :decimal, scale: 0", "attribute :fee, :decimal, scale: 2", "fee", DECIMAL],
  "Enum" => ["def self.label = \"a\"", "enum :coupon_id, { paid: 1 }", "coupon_id", '"paid"'],
  "Alias" => ["alias_attribute :memo, :note", "alias_attribute :memo, :customer_id", "memo", "7"],
  "Name" => ["def self.label = \"a\"", "alias_attribute :note, :customer_id", "note", "7"],
  "Gone" => ["def self.label = \"a\"", "self.ignored_columns += %w[customer_id]", "customer_id", "nil"],
  "Same" => ["attribute :fee, :decimal, scale: 0", "attribute :fee, :decimal, scale: -1", "fee", "10"],
  "One" => ["belongs_to :customer, optional: true", "belongs_to :customer, class_name: \"Coupon\", foreign_key: :coupon_id, optional: true", "customer", COUPON],
  "Many" => ["has_many :line_items, foreign_key: :order_id", "has_many :line_items, class_name: \"Coupon\", foreign_key: :id", "line_items.first", COUPON],
  "Key" => ["belongs_to :customer, optional: true", "belongs_to :customer, foreign_key: :coupon_id, optional: true", "customer", "nil"],
  "Def" => ["belongs_to :customer, optional: true", "def customer = Coupon.new", "customer", COUPON],
  "Column" => ["def self.label = \"a\"", "def coupon_id = \"x\"", "coupon_id", '"x"'],
  "Module" => ["def self.label = \"a\"", "include Counted", "coupon_id", '"x"'],
  "Over" => ["alias_attribute :memo, :note", "def memo = 3", "memo", "3"],
  "Asks" => ["enum :status, { open: \"open\", paid: \"paid\" }", "def paid? = 3", "paid?", "3"],
  "Store" => ["def self.label = \"a\"", "store_accessor :settings, :note", "note", "3"]
}.freeze
SHOP = {
  "write" => BELOW.flat_map { |name, (upper, lower, reader, _)|
    [["app/models/#{name.downcase}_top.rb", "class #{name}Top < ApplicationRecord\n  self.table_name = \"orders\"\n\n  #{upper}\n\n  def shown = #{reader}\nend\n"],
     ["app/models/#{name.downcase}_low.rb", "class #{name}Low < #{name}Top\n  #{lower}\nend\n"]]
  }.to_h.merge("app/models/counted.rb" => "module Counted\n  def coupon_id = \"x\"\nend\n",
               "app/models/tested_top.rb" => "class TestedTop < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def shown = coupon_id\nend\n",
               "test/models/tested_test.rb" => <<~RUBY)
                 require "test_helper"

                 class TestedTest < ActiveSupport::TestCase
                   class Low < TestedTop
                     def coupon_id = "x"
                   end

                   test "it is shown" do
                     assert_equal "x", Low.new.shown
                   end
                 end
               RUBY
}.freeze
CASES = [*BELOW.map { |name, (_, _, _, value)| ["#{name}: a model below answers it another way", nil, value, "#{name}Top#shown"] },
         ["a model below in a test answers it", nil, '"x"', "TestedTop#shown"]].freeze
