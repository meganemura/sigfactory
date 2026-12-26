# frozen_string_literal: true
# rbs_inline: enabled

require_relative "shape"

module Sigfactory
  module DataShapes
    # A JSON Schema, as JSON.parse or YAML gives it, in, its shape out. It
    # reads the keywords that say which class a value has and which keys it
    # holds. It is no validator: a keyword such as `pattern` changes no type
    # and is passed over. What it cannot read is Any, and notes says why.
    class JsonSchema
      TYPES = {
        "string" => [:string], "integer" => [:integer], "number" => %i[integer float], "boolean" => [:boolean], "null" => [:null]
      }.freeze #: Hash[String, Array[Symbol]]

      # @rbs @document: untyped
      # @rbs @symbolize_names: bool
      # @rbs @notes: Array[String]
      # @rbs @around: Array[String]

      attr_reader :notes #: Array[String]

      # symbolize_names is what the app tells the loader of the data.
      #: (untyped, ?symbolize_names: bool) -> void
      def initialize(document, symbolize_names: false)
        @document = document
        @symbolize_names = symbolize_names
        @notes = []
        @around = []
      end

      #: () -> Shape::t
      def shape = read(@document)

      private

      #: (untyped) -> Shape::t
      def read(schema)
        return Shape::Any.new unless schema.is_a?(Hash)

        parts = [] #: Array[Shape::t]
        parts << referred(schema["$ref"]) if schema.key?("$ref")
        parts.concat(schema["allOf"].map { read(_1) }) if schema["allOf"].is_a?(Array)
        %w[anyOf oneOf].each { |word| parts << one_of(schema[word].map { read(_1) }) if schema[word].is_a?(Array) }
        parts << own(schema)
        joined(parts)
      end

      # What the schema says beside the schemas it names.
      #: (Hash[untyped, untyped]) -> Shape::t
      def own(schema)
        return Shape::Constant.new(value: schema["const"]) if schema.key?("const")
        return one_of(schema["enum"].map { Shape::Constant.new(value: _1) }) if schema["enum"].is_a?(Array)

        types = Array(schema["type"])
        # `properties` alone lets a value that is no object pass. The data
        # decides, so it is read as the object that its writer meant.
        types = ["object"] if types.empty? && schema["properties"].is_a?(Hash)
        types = ["array"] if types.empty? && schema["items"].is_a?(Hash)
        one_of(types.flat_map { typed(_1, schema) })
      end

      #: (untyped, Hash[untyped, untyped]) -> Array[Shape::t]
      def typed(type, schema)
        case type
        when "object" then [object(schema)]
        when "array" then [Shape::ListOf.new(item: items(schema))]
        else
          names = TYPES[type]
          return names.map { Shape::Plain.new(name: _1) } if names

          @notes << "the type #{type} is not one of JSON Schema"
          [Shape::Any.new]
        end
      end

      #: (Hash[untyped, untyped]) -> Shape::t
      def items(schema)
        return read(schema["items"]) unless schema.key?("prefixItems") || schema["items"].is_a?(Array)

        @notes << "a list with a schema for each place is read as a list of anything"
        Shape::Any.new
      end

      #: (Hash[untyped, untyped]) -> Shape::t
      def object(schema)
        named = schema["properties"].is_a?(Hash) ? schema["properties"] : {} #: Hash[untyped, untyped]
        others = schema["additionalProperties"]
        by_pattern = schema.key?("patternProperties")
        return Shape::MapOf.new(key: @symbolize_names ? Symbol : String, item: read(others)) if named.empty? && others.is_a?(Hash) && !by_pattern

        needed = Array(schema["required"])
        required, optional = named.partition { |name, _| needed.include?(name) }
        fields = (needed - named.keys).to_h { [key(_1), Shape::Any.new] } #: Hash[untyped, Shape::t]
        Shape::Fields.new(
          required: fields.merge(required.to_h { |name, one| [key(name), read(one)] }),
          optional: optional.to_h { |name, one| [key(name), read(one)] },
          open: others != false || by_pattern
        )
      end

      #: (untyped) -> untyped
      def key(name) = @symbolize_names && name.is_a?(String) ? name.to_sym : name

      # A schema elsewhere in the same document. One in another file is the
      # caller's to put in, since this reads no file.
      #: (untyped) -> Shape::t
      def referred(ref)
        reason =
          if !ref.is_a?(String) || !ref.match?(%r{\A#(?:/|\z)}) then "names a schema outside the document"
          elsif @around.include?(ref) then "is inside itself, which no RBS type without a name says"
          end
        target = reason ? nil : pointed(ref)
        reason ||= "names nothing in the document" if target.nil?
        if reason
          @notes << "$ref #{ref} #{reason}"
          return Shape::Any.new
        end

        @around.push(ref)
        read(target).tap { @around.pop }
      end

      #: (String) -> untyped
      def pointed(ref)
        ref.delete_prefix("#").split("/").drop(1).reduce(@document) do |place, step|
          name = step.gsub(/(?:%\h\h)+/) { [_1.delete("%")].pack("H*").force_encoding("UTF-8") }.gsub("~1", "/").gsub("~0", "~")
          case place
          when Hash then place[name]
          when Array then name.match?(/\A\d+\z/) ? place[name.to_i] : nil
          end
        end
      end

      #: (Array[Shape::t]) -> Shape::t
      def one_of(shapes)
        case shapes.size
        when 0 then Shape::Any.new
        when 1 then shapes.fetch(0)
        else Shape::OneOf.new(shapes:)
        end
      end

      # Schemas that hold together. Fields join; of others the first that says
      # something stands, which is wider than all of them and never wrong.
      #: (Array[Shape::t]) -> Shape::t
      def joined(shapes)
        saying = shapes.grep_v(Shape::Any)
        fields = saying.filter_map { _1 if _1.is_a?(Shape::Fields) }
        return saying.first || Shape::Any.new unless fields.size > 1 && fields.size == saying.size

        found = fields.fetch(0)
        fields.drop(1).each { found = both(found, _1) }
        found
      end

      #: (Shape::Fields, Shape::Fields) -> Shape::Fields
      def both(one, other)
        shapes = one.required.merge(one.optional) #: Hash[untyped, Shape::t]
        shapes = shapes.merge(other.required.merge(other.optional)) { |_, mine, theirs| joined([mine, theirs]) }
        required, optional = shapes.partition { |key, _| one.required.key?(key) || other.required.key?(key) }
        Shape::Fields.new(required: required.to_h, optional: optional.to_h, open: one.open && other.open)
      end
    end
  end
end
