# frozen_string_literal: true
# rbs_inline: enabled

require "date"

module Sigfactory
  module DataShapes
    # What a schema says of a value, in the few forms that RBS can write.
    # Each form answers three questions: where a value misses it (misses),
    # what it is once the data showed its keys (seen), and its RBS (rbs).
    # misses must refuse every value that rbs does not hold; everything else
    # here may be too wide.
    module Shape
      # @rbs!
      #   type t = Any | Plain | Constant | ListOf | MapOf | Fields | OneOf

      # Whether RBS can write the value as the key of a record. A key with an
      # escape is left out, since Ruby and RBS spell some of them differently.
      #: (untyped) -> bool
      def self.key?(key)
        case key
        when Integer, true, false then true
        when String, Symbol then key.to_s.encode("UTF-8").match?(/\A[^"\\#[:cntrl:]]*\z/)
        else false
        end
      rescue EncodingError
        false
      end

      # A place that the schema says nothing of, or nothing RBS can write.
      class Any
        #: (untyped, String) -> Array[String]
        def misses(_value, _at) = []

        #: (Array[untyped]) -> t
        def seen(_values) = self

        #: () -> String
        def rbs = "untyped"
      end

      # A value of one of the classes that plain YAML gives.
      Plain = Data.define(
        :name #: Symbol
      )

      class Plain
        # Asked with instance_of?, since what plain YAML gives is of the class
        # itself.
        CLASSES = {
          string: [String], integer: [Integer], float: [Float], boolean: [TrueClass, FalseClass],
          null: [NilClass], symbol: [Symbol], date: [Date], time: [Time]
        }.freeze #: Hash[Symbol, Array[Class]]

        #: (untyped, String) -> Array[String]
        def misses(value, at)
          CLASSES.fetch(name).any? { value.instance_of?(_1) } ? [] : ["#{at} is #{value.class} and not #{name}"]
        end

        #: (Array[untyped]) -> t
        def seen(_values) = self

        #: () -> String
        def rbs
          case name
          when :boolean then "bool"
          when :null then "nil"
          else "::#{CLASSES.fetch(name).fetch(0)}"
          end
        end
      end

      # One value written in the schema. A string is typed by its class: the
      # app holds a string of its own, which it can change in place.
      Constant = Data.define(
        :value #: untyped
      )

      class Constant
        #: (untyped, String) -> Array[String]
        def misses(other, at)
          value.class == other.class && value == other ? [] : ["#{at} is none of the values that the schema lists"]
        end

        #: (Array[untyped]) -> t
        def seen(_values) = self

        #: () -> String
        def rbs
          case value
          when Integer, true, false then value.inspect
          when nil then "nil"
          when String, Float, Symbol then "::#{value.class}"
          else "untyped"
          end
        end
      end

      ListOf = Data.define(
        :item #: t
      )

      class ListOf
        #: (untyped, String) -> Array[String]
        def misses(value, at)
          return ["#{at} is #{value.class} and not a list"] unless value.instance_of?(Array)

          value.each_with_index.flat_map { |one, index| item.misses(one, "#{at}[#{index}]") }
        end

        #: (Array[untyped]) -> t
        def seen(values) = ListOf.new(item: item.seen(values.grep(Array).flatten(1)))

        #: () -> String
        def rbs = "::Array[#{item.rbs}]"
      end

      # A mapping whose keys are data, such as a name for each row.
      MapOf = Data.define(
        :key, #: Class
        :item #: t
      )

      class MapOf
        #: (untyped, String) -> Array[String]
        def misses(value, at)
          return ["#{at} is #{value.class} and not a mapping"] unless value.instance_of?(Hash)

          value.flat_map do |name, one|
            next ["#{at} has a key that is #{name.class} and not #{key}"] unless name.instance_of?(key)

            item.misses(one, "#{at}.#{name}")
          end
        end

        #: (Array[untyped]) -> t
        def seen(values) = MapOf.new(key:, item: item.seen(values.grep(Hash).flat_map(&:values)))

        #: () -> String
        def rbs = "::Hash[::#{key}, #{item.rbs}]"
      end

      # A mapping whose keys the schema names. An RBS record speaks of every
      # key there is, since `each` gives the union of its values. So one that
      # may hold other keys (open) is written only once the data showed them.
      Fields = Data.define(
        :required, #: Hash[untyped, t]
        :optional, #: Hash[untyped, t]
        :open #: bool
      )

      class Fields
        #: (untyped, String) -> Array[String]
        def misses(value, at)
          return ["#{at} is #{value.class} and not a mapping"] unless value.instance_of?(Hash)

          found = required.keys.reject { value.key?(_1) }.map { "#{at} has no #{_1}" }
          found += (value.keys - required.keys - optional.keys).map { "#{at} has the key #{_1}, which the schema does not name" } unless open
          found + required.merge(optional).flat_map { |key, shape| value.key?(key) ? shape.misses(value[key], "#{at}.#{key}") : [] }
        end

        #: (Array[untyped]) -> t
        def seen(values)
          rows = values.grep(Hash)
          read = ->(key, shape) { shape.seen(rows.filter_map { |row| [row[key]] if row.key?(key) }.flatten(1)) } #: ^(untyped, t) -> t
          others = open ? rows.flat_map(&:keys).uniq - required.keys - optional.keys : [] #: Array[untyped]
          Fields.new(
            required: required.to_h { |key, shape| [key, read.(key, shape)] },
            optional: optional.to_h { |key, shape| [key, read.(key, shape)] }.merge(others.to_h { [_1, Any.new] }),
            open: false
          )
        end

        #: () -> String
        def rbs
          all = required.merge(optional)
          return "::Hash[untyped, untyped]" if open || all.empty? || !all.keys.all? { Shape.key?(_1) }

          "{ #{all.map { |key, shape| "#{"?" unless required.key?(key)}#{key.inspect} => #{shape.rbs}" }.join(", ")} }"
        end
      end

      OneOf = Data.define(
        :shapes #: Array[t]
      )

      class OneOf
        #: (untyped, String) -> Array[String]
        def misses(value, at)
          each = shapes.map { _1.misses(value, at) }
          return [] if each.any?(&:empty?)

          # The form that came closest, which is the one that was meant.
          each.min_by(&:size) || ["#{at} can hold no value"]
        end

        # A value shows its keys to each form that holds it, and a form that
        # held nothing in the data stays, since the schema allows it.
        #: (Array[untyped]) -> t
        def seen(values) = OneOf.new(shapes: shapes.map { |shape| shape.seen(values.select { shape.misses(_1, "$").empty? }) })

        #: () -> String
        def rbs
          written = shapes.map(&:rbs).uniq
          return "untyped" if written.empty? || written.include?("untyped")

          written.size == 1 ? written.fetch(0) : "(#{written.join(" | ")})"
        end
      end
    end
  end
end
