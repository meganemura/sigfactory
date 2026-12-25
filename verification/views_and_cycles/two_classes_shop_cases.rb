# frozen_string_literal: true

# A value of two classes at once whose members both define a name. Ruby runs the extension's method. The checker
# takes the last member's, so the order of the members is part of the type.
# One form a shop (ONLY). truth.rb gives Ruby's values.
order = ->(name, body) { { "app/models/bag.rb" => "class Bag < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :line_items, foreign_key: :order_id, extend: #{name}\nend\n", "app/models/#{name.gsub(/(?<=[a-z])[A-Z]/) { "_#{_1}" }.downcase}.rb" => "module #{name}\n#{body}\nend\n" } }
size = "  def size = \"many\""
basket = ->(body) { { "app/models/basket.rb" => "class Basket\n#{body}\nend\n" } }
things = "  def things(bag = Bag.new) = bag.line_items\n  def go = things.size"
many = "\"many\""
FORMS = {
  "right" => [order.("AddedUp", "  def sizes = 1").merge(basket.(things)), "Basket.new.go", "0"],
  "before" => [order.("AddedUp", size).merge(basket.(things)), "Basket.new.go", many],
  "after" => [order.("Totals", size).merge(basket.(things)), "Basket.new.go", many],
  "variable" => [order.("AddedUp", size).merge(basket.("  def initialize = @things = Bag.new.line_items\n  def go = @things.size")), "Basket.new.go", many],
  "new_only" => [order.("AddedUp", size).merge(basket.("  def things = Bag.new.line_items\n  def go = things.size")), "Basket.new.go", many],
  "through_two" => [order.("AddedUp", size).merge(basket.("  def things = Bag.new.line_items\n  def same = things\n  def go = same.size")), "Basket.new.go", many],
  "kept_list" => [order.("AddedUp", size).merge(basket.("  def things = @things ||= Bag.new.line_items\n  def go = things.size")), "Basket.new.go", many]
}.freeze
form = ENV.fetch("ONLY", "right")
files, go, value = FORMS.fetch(form)
SHOP = { "write" => files }.freeze
CASES = [["two_#{form}", go, value, "Basket#go"]].freeze
