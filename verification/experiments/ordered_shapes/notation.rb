# frozen_string_literal: true

require "rbs"
require_relative "shape"

module Notation
  NAMES = { Integer => "::Integer", Symbol => "::Symbol", String => "::String", NilClass => "nil" }.freeze
  module_function

  # This spelling is limited to the fixture vocabulary.
  def spell(shape)
    case shape
    when Array
      "[" + shape.map { |item| spell(item) }.join(", ") + "]"
    when Hash
      fields = shape.map do |key, value|
        raise Shape::Unknown unless %i[fruit price].include?(key)

        "#{key}: #{spell(value)}"
      end
      "{ " + fields.join(", ") + " }"
    else NAMES.fetch(shape)
    end
  end

  def recover(type)
    case type
    when RBS::Types::Tuple then type.types.map { |t| recover(t) }
    when RBS::Types::Record then type.fields.transform_values { |t| recover(t) }
    else NAMES.invert.fetch(type.to_s)
    end
  end

  def check(shape)
    parsed = RBS::Parser.parse_type(spell(shape))
    raise unless recover(parsed) == shape
  end
end
