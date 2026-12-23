# frozen_string_literal: true

# An initializer that gives a method of Active Model another body, on the
# way from a form's reader to the cast.
SHOP = {
  "config" => ["Sigfactory.active_model_type_attributes = true"],
  "write" => {
    "app/forms/parcel_form.rb" => "class ParcelForm\n  include ActiveModel::Model\n  include ActiveModel::Attributes\n\n  attribute :count, :integer\n  def shown = count\nend\n",
    "config/initializers/blank_attributes.rb" => "ActiveModel::AttributeSet.prepend(Module.new { def fetch_value(name) = super || \"none\" })\n"
  }
}.freeze
CASES = [["a set whose fetch_value is replaced at boot", nil, "\"none\"", "ParcelForm#shown"]].freeze
