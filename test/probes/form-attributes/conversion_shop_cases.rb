# frozen_string_literal: true

# A form class in an app whose own code makes an object that
# converts as Ruby's own classes do not. The cast of an attribute keeps
# what such a conversion gives, so an integer attribute reads as a String.
SHOP = {
  "config" => ["Sigfactory.active_model_type_attributes = true"],
  "write" => {
    "app/forms/counted_form.rb" => <<~RUBY,
      class CountedForm
        include ActiveModel::Model
        include ActiveModel::Attributes

        attribute :count, :integer
        attribute :label, :string
        attribute :weight, :float

        def shown_count = count
        def shown_label = label
        def shown_weight = weight
      end
    RUBY
    "app/models/raw_count.rb" => <<~RUBY,
      RawCount = Struct.new(:to_i)
    RUBY
    "app/models/box_code.rb" => <<~RUBY
      class BoxCode
        def to_s = kind
        def kind = :box
      end
    RUBY
  }
}.freeze
CASES = [
  ["a Struct whose to_i is a member", nil, "\"raw\"", "CountedForm#shown_count"],
  ["a to_s that gives a Symbol", nil, ":box", "CountedForm#shown_label"],
  ["the attribute whose conversion nobody writes", nil, "1.5", "CountedForm#shown_weight"]
].freeze
