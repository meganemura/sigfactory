# frozen_string_literal: true

# Ways a reader of ActiveModel::Attributes gives a value outside the type
# the rule on paper names. Each row is one class of its own.
require "active_model"
require "active_support/all"
require "ostruct"

ROWS = []
def row(name, claimed, stopped_by, &)
  value = begin
    yield
  rescue Exception => e # rubocop:disable Lint/RescueException
    "raises #{e.class}"
  end
  fits = value.nil? || (value.is_a?(String) && value.start_with?("raises ")) || Array(claimed).any? { _1 === value }
  ROWS << [name, claimed, value, fits, stopped_by]
end

def form(name = "OrderForm", &body)
  Class.new do
    include ActiveModel::Model
    include ActiveModel::Attributes
    define_singleton_method(:name) { name }
    class_eval(&body) if body
  end
end

# --- the type's own options
row("decimal, scale: 0", BigDecimal, nil) { form { attribute :price, :decimal, scale: 0 }.new(price: "12.5").price }
row("decimal, scale: -2", BigDecimal, nil) { form { attribute :price, :decimal, scale: -2 }.new(price: "1250").price }
row("decimal, scale: 2", BigDecimal, nil) { form { attribute :price, :decimal, scale: 2 }.new(price: "1.555").price }
row("decimal, precision: 5, float", BigDecimal, nil) { form { attribute :price, :decimal, precision: 5 }.new(price: 1.5).price }

# --- a generated reader that reads another attribute
row("alias_attribute over it", Integer, nil) { form { attribute :quantity, :integer; attribute :label, :string; alias_attribute :quantity, :label }.new(label: "three").quantity }
row("alias_attribute before it", Integer, nil) { form { attribute :label, :string; alias_attribute :quantity, :label; attribute :quantity, :integer }.new(label: "three").quantity }
row("Dirty: total, then total_was", String, nil) do
  k = form { include ActiveModel::Dirty; attribute :total, :integer; attribute :total_was, :string }
  one = k.new(total: 3); one.changes_applied; one.total = 4; one.total_was
end
row("a suffix of the app's", Integer, nil) do
  k = form { attribute_method_suffix "_count"; attribute :order, :string; attribute :order_count, :integer; define_method(:attribute_count) { |name| "#{attribute(name)} counted" }; private :attribute_count }
  k.new(order: "a").order_count
end
row("define_attribute_method as:", Integer, nil) { form { attribute :label, :string; define_attribute_method "label", as: "quantity"; attribute :quantity, :integer }.new(label: "three").quantity }

# --- what the reader calls on self
row("the class's own private attribute(name)", Integer, nil) do
  k = form { attribute :quantity, :integer; define_method(:attribute) { |name| super(name) || "none" }; private :attribute }
  k.new.quantity
end
row("a gem's module with its own attribute(name)", Integer, nil) do
  strict = Module.new { private def attribute(name) = super || "missing #{name}" }
  form { attribute :quantity, :integer; include strict }.new.quantity
end
row("a gem's module that writes @attributes", Integer, nil) do
  raw = Module.new { def raw!(name, value) = @attributes.write_cast_value(name, value) }
  k = form { attribute :quantity, :integer; include raw }
  one = k.new; one.raw!("quantity", "raw"); one.quantity
end

# --- another type after the boot
module Quantified
  extend ActiveSupport::Concern
  included { attribute :quantity, :string }
end
row("a concern's included block, mixed in by a method", Integer, nil) { k = form { attribute :quantity, :integer }; k.include(Quantified); k.new(quantity: 3).quantity }
row("normalizes, called by a method", String, nil) do
  k = form { include ActiveModel::Attributes::Normalization; attribute :label, :string }
  k.normalizes(:label, with: ->(label) { label.to_sym }); k.new(label: "a").label
end
row("_default_attributes.write_cast_value", Integer, nil) { k = form { attribute :quantity, :integer }; k._default_attributes.write_cast_value("quantity", "raw"); k.new.quantity }
row("_default_attributes[]=", Integer, nil) { k = form { attribute :quantity, :integer }; k._default_attributes["quantity"] = ActiveModel::Attribute.with_cast_value("quantity", "raw", nil); k.new.quantity }
row("the type object's own cast, later", Integer, nil) { k = form { attribute :quantity, :integer }; k.type_for_attribute(:quantity).define_singleton_method(:cast) { |value| value }; k.new(quantity: "raw").quantity }
row("a module prepended to the type's class, later", Integer, nil) do
  k = form { attribute :quantity, :integer }
  loose = Module.new { def cast(value) = $loose ? value : super }
  ActiveModel::Type::Integer.prepend(loose); $loose = true
  k.new(quantity: "raw").quantity
ensure
  $loose = false
end

# --- a class below it
row("a subclass with its own reader", Integer, nil) { k = form { attribute :quantity, :integer }; Class.new(k) { def quantity = "many" }.new.quantity }

# --- the object's state from another object
row("instance variables copied from another form", Integer, nil) do
  from = form("OldForm") { attribute :quantity, :string }.new(quantity: "three")
  to = form { attribute :quantity, :integer }.new
  from.instance_variables.each { |name| to.instance_variable_set(name, from.instance_variable_get(name)) }
  to.quantity
end
row("a set of the form given as attributes:", Integer, nil) do
  k = form { attribute :quantity, :integer; define_method(:initialize) { |**all| super(); all.each { |n, v| instance_variable_set("@#{n}", v) } } }
  k.new(attributes: { "quantity" => "raw" }).quantity
end

# --- to_i and to_s that no def gives
row("Struct.new(:to_i)", Integer, nil) { form { attribute :quantity, :integer }.new(quantity: Struct.new(:to_i).new("raw")).quantity }
row("Data.define(:to_s)", String, nil) { form { attribute :label, :string }.new(label: Data.define(:to_s).new(3)).label }
row("OpenStruct with to_i", Integer, nil) { form { attribute :quantity, :integer }.new(quantity: OpenStruct.new(to_i: "raw")).quantity }
row("OpenStruct with to_f", Float, nil) { form { attribute :rate, :float }.new(rate: OpenStruct.new(to_f: "raw")).rate }
row("delegate :to_i", Integer, nil) { box = Class.new { attr_accessor :inner; delegate :to_i, to: :inner }; b = box.new; b.inner = Struct.new(:to_i).new("raw"); form { attribute :quantity, :integer }.new(quantity: b).quantity }

ROWS.each { |name, claimed, value, fits, _| puts "#{fits ? "fits " : "WRONG"} #{name}: #{Array(claimed).join(" | ")}? reads #{value.inspect} (#{value.class})" }
puts "#{ROWS.count { !_1[3] }} of #{ROWS.size} wrong"
