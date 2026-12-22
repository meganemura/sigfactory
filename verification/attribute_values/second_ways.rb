# frozen_string_literal: true

# Ways past the second text of the rule: a reader of ActiveModel::Attributes gives a value outside the type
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

# --- a declaration after the boot that is not one of the three calls by name
row("send(:attribute) in a method", Integer, nil) { k = form { attribute :quantity, :integer }; k.send(:attribute, :quantity, :string); k.new(quantity: "three").quantity }
row("public_send with a text that spells attribute", Integer, nil) { k = form { attribute :quantity, :integer }; k.public_send("attribute", :quantity, :string); k.new(quantity: "three").quantity }
row("alias_attribute in a method", Integer, nil) { k = form { attribute :quantity, :integer; attribute :label, :string }; k.alias_attribute(:quantity, :label); k.new(label: "three").quantity }
row("define_attribute_method as: in a method", Integer, nil) { k = form { attribute :quantity, :integer; attribute :label, :string }; k.undefine_attribute_methods; k.define_attribute_method("label", as: "quantity"); k.new(label: "three").quantity }
row("a subclass that a file outside the boot writes", Integer, nil) do
  k = form { attribute :quantity, :integer }
  Object.const_set(:Form, k)
  # Stands for test/forms/order_form_test.rb, which no boot loads.
  class TextForm < Form; attribute :quantity, :string; end
  TextForm.new(quantity: "three").quantity
end
row("a class body that a method loads later", Integer, nil) do
  Object.const_set(:LateForm, form { attribute :quantity, :integer })
  # Stands for a file that a task requires.
  class LateForm; attribute :quantity, :string; end
  LateForm.new(quantity: "three").quantity
end
row("send(:include) of a module the text does not name", Integer, nil) do
  PARTS = []
  Module.new { extend ActiveSupport::Concern; PARTS << self; included { attribute :quantity, :string } }
  k = form { attribute :quantity, :integer }; k.send(:include, PARTS.first); k.new(quantity: "three").quantity
end
row("attribute in a text that class_eval runs", Integer, nil) { k = form { attribute :quantity, :integer }; k.class_eval("attribute :quantity, :string"); k.new(quantity: "three").quantity }

# --- the set, by a way that does not spell its name
row("instance_values gives the set", Integer, nil) { k = form { attribute :quantity, :integer }; one = k.new; one.instance_values["attributes"].write_cast_value("quantity", "raw"); one.quantity }
row("instance_variable_get by a computed name", Integer, nil) { k = form { attribute :quantity, :integer }; one = k.new; one.instance_variables.each { |name| one.instance_variable_get(name).write_cast_value("quantity", "raw") }; one.quantity }
row("instance_variable_set by send", Integer, nil) { old = form("Old") { attribute :quantity, :string }.new(quantity: "raw"); k = form { attribute :quantity, :integer }; one = k.new; old.instance_values.each { |name, value| one.send(:instance_variable_set, "@#{name}", value) }; one.quantity }
row("the set given to a type's own @scale", BigDecimal, nil) { k = form { attribute :price, :decimal }; k.type_for_attribute(:price).instance_variable_set(:@scale, 0); k.new(price: "12.5").price }

# --- Active Model's own body, replaced where the conditions do not look
row("AttributeSet#fetch_value replaced in an initializer", Integer, nil) do
  $loose = true;   ActiveModel::AttributeSet.prepend(Module.new { def fetch_value(name) = super || ($loose ? "none" : nil) })
  form { attribute :quantity, :integer }.new.quantity
ensure
  $loose = false
end
row("Attribute#value replaced in an initializer", Integer, nil) do
  $loose = true;   ActiveModel::Attribute.prepend(Module.new { def value = super || ($loose ? "none" : nil) })
  form { attribute :quantity, :integer }.new.quantity
ensure
  $loose = false
end
row("the type's deserialize, with Dirty", Integer, nil) do
  $loose = true;   ActiveModel::Type::Integer.prepend(Module.new { def deserialize(value) = $loose ? value.to_s : super })
  k = form { include ActiveModel::Dirty; attribute :quantity, :integer }
  one = k.new(quantity: 3); one.changes_applied; one.quantity
ensure
  $loose = false
end

# --- a reader with the right owner
row("a body of the app's in generated_attribute_methods", Integer, nil) do
  k = form { attribute :quantity, :integer; send(:generated_attribute_methods).module_eval { def quantity = @shown || attribute("quantity") }; def show! = @shown = "three" }
  one = k.new(quantity: 3); one.show!; one.quantity
end
row("super in that body", Integer, nil) do
  k = form { attribute :quantity, :integer; send(:generated_attribute_methods).module_eval { def quantity = frozen? ? "sold" : attribute("quantity") } }
  k.new(quantity: 3).freeze.quantity
end

# --- a conversion that no text spells
row("an object that answers every call (Integer)", Integer, nil) { none = Class.new { def method_missing(*) = self }; form { attribute :quantity, :integer }.new(quantity: none.new).quantity }
row("an object that answers every call (Float)", Float, nil) { none = Class.new { def method_missing(*) = self }; form { attribute :rate, :float }.new(rate: none.new).rate }
row("a settings object of Active Support", Integer, nil) { settings = ActiveSupport::OrderedOptions[["to", "_i"].join.to_sym, "raw"]; form { attribute :quantity, :integer }.new(quantity: settings).quantity }
row("OpenStruct of a JSON text", Integer, nil) { body = ["{\"to", "_i\":\"raw\"}"].join; form { attribute :quantity, :integer }.new(quantity: JSON.parse(body, object_class: OpenStruct)).quantity }
row("define_method with a computed name", Integer, nil) { box = Class.new { { i: 1, kg: 1000 }.each { |unit, by| define_method("to_#{unit}") { "#{by} #{unit}" } } }; form { attribute :quantity, :integer }.new(quantity: box.new).quantity }
row("Struct.new with the columns of a list", Integer, nil) { columns = "id to_i".split; form { attribute :quantity, :integer }.new(quantity: Struct.new(*columns.map(&:to_sym)).new(1, "raw")).quantity }
row("delegate_missing_to", Integer, nil) { inner = Class.new { def method_missing(*) = "raw" }; box = Class.new { delegate_missing_to :inner; define_method(:inner) { inner.new } }; form { attribute :quantity, :integer }.new(quantity: box.new).quantity }

# --- must fit: what Active Model itself does with the set
row("Dirty: applied, changed, restored", Integer, nil) { k = form { include ActiveModel::Dirty; attribute :quantity, :integer }; one = k.new(quantity: "3"); one.changes_applied; one.quantity = "x"; one.restore_attributes; one.dup.quantity }
row("from_json", Integer, nil) { k = form { include ActiveModel::Serializers::JSON; attribute :quantity, :integer; def attributes=(hash); assign_attributes(hash); end }; k.new.from_json("{\"quantity\":[1]}").quantity }

ROWS.each { |name, claimed, value, fits, _| puts "#{fits ? "fits " : "WRONG"} #{name}: #{Array(claimed).join(" | ")}? reads #{value.inspect[0, 60]} (#{value.class})" }
puts "#{ROWS.count { !_1[3] }} of #{ROWS.size} wrong"
