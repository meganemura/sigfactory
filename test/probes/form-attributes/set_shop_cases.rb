# frozen_string_literal: true

# Code that writes the set of values around the cast, by a name that it
# makes, so any attribute of any form may read as anything.
SHOP = {
  "config" => ["Sigfactory.active_model_type_attributes = true"],
  "write" => {
    "app/forms/parcel_form.rb" => "class ParcelForm\n  include ActiveModel::Model\n  include ActiveModel::Attributes\n\n  attribute :count, :integer\n  def shown = count\nend\n",
    "app/services/copier.rb" => <<~RUBY
      class Copier
        def self.copy(from, to)
          from.instance_variables.each { |name| to.instance_variable_set(name, from.instance_variable_get(name)) }
          to
        end
      end
    RUBY
  }
}.freeze
CASES = [["a set copied from another form", nil, "\"three\"", "ParcelForm#shown"]].freeze
