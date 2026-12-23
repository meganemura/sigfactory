# frozen_string_literal: true

# Attributes of ActiveModel::Attributes in classes with no table, where the
# app turns their types on. Each value is the one a run in the shop gave.
# The first forms hold their types; code run after the boot changes one
# attribute of each of the others.
form = lambda do |name, attributes, more = ""|
  shown = attributes.keys.map { |attribute| "  def shown_#{attribute} = #{attribute}\n" }.join
  "class #{name}\n  include ActiveModel::Model\n  include ActiveModel::Attributes\n\n#{attributes.map { |attribute, type| "  attribute #{[":#{attribute}", type].compact.join(", ")}\n" }.join}\n#{more}#{shown}end\n"
end
SHOP = {
  "config" => ["Sigfactory.active_model_type_attributes = true"],
  "write" => {
    "app/forms/parcel_form.rb" => form.("ParcelForm", { count: ":integer", weight: ":float", price: ":decimal", whole: ":decimal, scale: 0", fragile: ":boolean", label: ":string", sent_on: ":date", note: nil }),
    "app/forms/aliased_form.rb" => form.("AliasedForm", { count: ":integer", text: ":string" }, "  alias_attribute :count, :text\n"),
    "app/forms/guarded_form.rb" => form.("GuardedForm", { count: ":integer" }, "  private def attribute(name) = super || \"none\"\n\n"),
    "app/forms/late_form.rb" => form.("LateForm", { again: ":integer", sent: ":integer", tidy: ":string", kept: ":integer" }),
    "app/forms/wide_form.rb" => form.("WideForm", { size: ":integer" }),
    "script/late_forms.rb" => <<~RUBY
      class LateForm
        attribute :again, :string
      end

      class NarrowForm < WideForm
        attribute :size, :string
      end

      def late(form) = form.normalizes(:tidy, with: ->(text) { text.to_sym })
      def alias_late(form) = form.alias_attribute(:sent, :tidy)
    RUBY
  }
}.freeze
CASES = [
  ["an integer", nil, "3", "ParcelForm#shown_count"],
  ["an integer that no value was read as", nil, "nil", "ParcelForm#shown_count"],
  ["a float", nil, "1.5", "ParcelForm#shown_weight"],
  ["a decimal", nil, "(require \"bigdecimal\"; BigDecimal(\"1.5\"))", "ParcelForm#shown_price"],
  ["a decimal with a scale of 0", nil, "13", "ParcelForm#shown_whole"],
  ["a boolean", nil, "false", "ParcelForm#shown_fragile"],
  ["a string", nil, "\"t\"", "ParcelForm#shown_label"],
  ["a date that the cast does not know", nil, "3", "ParcelForm#shown_sent_on"],
  ["an attribute with no type", nil, ":any", "ParcelForm#shown_note"],
  ["a reader that an alias wrote", nil, "\"three\"", "AliasedForm#shown_count"],
  ["the form's own attribute(name)", nil, "\"none\"", "GuardedForm#shown_count"],
  ["a class body that a script runs", nil, "\"three\"", "LateForm#shown_again"],
  ["alias_attribute in a def", nil, "\"three\"", "LateForm#shown_sent"],
  ["normalizes in a def", nil, ":three", "LateForm#shown_tidy"],
  ["the attribute beside them", nil, "3", "LateForm#shown_kept"],
  ["a subclass that a script writes", nil, "\"three\"", "WideForm#shown_size"]
].freeze
