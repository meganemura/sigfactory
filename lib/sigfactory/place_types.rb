# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"

module Sigfactory
  # What each place of a call takes, where the method has more than one
  # overload: the checker then says that none fits, and not what it wanted.
  # It is pure: the overloads of the method and the shape of a call in, the
  # type of each place out, as the checker prints it. It knows RBS and
  # nothing of the checker, files, or Rails.
  #
  # A value that the call takes, it takes through one of the overloads. So
  # the type of a place is the union over every overload that the shape may
  # fit, and an overload is left out only where no value at all makes the
  # call fit it.
  module PlaceTypes
    # The classes that keywords surely are none of: they reach a positional
    # parameter as a Hash with symbol keys.
    NO_HASH = %w[::String ::Symbol ::Integer ::Float ::Array ::Set ::Range ::ActionController::Parameters].freeze #: Array[String]

    # Nothing where a call has both positional arguments and keywords that an
    # overload takes as one more argument, or where an overload does not say
    # what it takes there.
    # @rbs overloads: Array[RBS::MethodType]
    # @rbs positionals: Integer -- how many the call passes
    # @rbs keywords: Array[String]
    #: (Array[RBS::MethodType], Integer, Array[String]) -> Hash[Needs::place, String]
    def self.of(overloads, positionals, keywords)
      none = {} #: Hash[Needs::place, String]
      found = [] #: Array[Hash[Needs::place, RBS::Types::t]]
      overloads.each do |overload|
        function = overload.type
        return none unless function.is_a?(RBS::Types::Function)

        taken = taken(function, positionals, keywords)
        return none if taken == :unknown

        found << taken if taken.is_a?(Hash)
      end
      return none if found.empty?

      places = (0...positionals).to_a + keywords #: Array[Needs::place]
      places.filter_map { |place| (type = union(found.map { _1.fetch(place) })) && [place, type] }.to_h
    end

    # @rbs function: RBS::Types::Function
    # @rbs positionals: Integer
    # @rbs keywords: Array[String]
    #: (RBS::Types::Function, Integer, Array[String]) -> (Hash[Needs::place, RBS::Types::t] | :unfit | :unknown)
    def self.taken(function, positionals, keywords)
      named = function.required_keywords.merge(function.optional_keywords)
      if named.empty? && function.rest_keywords.nil? && !keywords.empty?
        return :unknown unless positionals.zero?

        types = placed(function, 1) or return :unfit
        return gathered(types.fetch(0), keywords)
      end
      return :unfit unless function.required_keywords.keys.all? { keywords.include?(_1.to_s) }

      types = placed(function, positionals) or return :unfit
      rest = function.rest_keywords
      found = types.each_with_index.to_h { |type, index| [index, type] } #: Hash[Needs::place, RBS::Types::t]
      keywords.each do |keyword|
        param = named[keyword.to_sym] || rest or return :unfit
        found[keyword] = param.type
      end
      found
    end

    # The types of the positional parameters that so many arguments fill, nil
    # where the method takes more or fewer.
    # @rbs function: RBS::Types::Function
    # @rbs count: Integer
    #: (RBS::Types::Function, Integer) -> Array[RBS::Types::t]?
    def self.placed(function, count)
      leading, trailing = function.required_positionals, function.trailing_positionals
      extra = count - leading.size - trailing.size
      return nil if extra.negative? || (function.rest_positionals.nil? && extra > function.optional_positionals.size)

      optional = function.optional_positionals.first(extra)
      rest = Array.new(extra - optional.size) { function.rest_positionals }.compact
      (leading + optional + rest + trailing).map(&:type)
    end

    # What keywords may hold that a method takes as one positional Hash.
    # @rbs type: RBS::Types::t
    # @rbs keywords: Array[String]
    #: (RBS::Types::t, Array[String]) -> (Hash[Needs::place, RBS::Types::t] | :unfit | :unknown)
    def self.gathered(type, keywords)
      case type
      when RBS::Types::Record
        fields = type.fields.merge(type.optional_fields)
        return :unfit unless type.fields.keys.all? { keywords.include?(_1.to_s) } && keywords.all? { fields.key?(_1.to_sym) }

        keywords.to_h { [_1, fields.fetch(_1.to_sym)] }
      when RBS::Types::Union
        ways = type.types.map { gathered(_1, keywords) }.reject { _1 == :unfit }
        return :unfit if ways.empty?

        ways.one? ? ways.fetch(0) : :unknown
      when RBS::Types::Bases::Nil then :unfit
      when RBS::Types::Literal then :unfit
      when RBS::Types::ClassInstance
        name = type.name.to_s
        return :unfit if NO_HASH.include?(name) || (name == "::Hash" && type.args.first.to_s == "::String")

        :unknown
      else :unknown
      end
    end

    # The types as one, spelled as the checker spells it: nil and the arms of
    # a union stand beside one another.
    # @rbs types: Array[RBS::Types::t]
    #: (Array[RBS::Types::t]) -> String?
    def self.union(types)
      arms = types.flat_map { arms(_1) }.uniq
      return nil if arms.any?(&:nil?)

      arms.size == 1 ? arms.first : "(#{arms.join(" | ")})"
    end

    # @rbs type: RBS::Types::t
    #: (RBS::Types::t) -> Array[String?]
    def self.arms(type)
      case type
      when RBS::Types::Optional then arms(type.type) + ["nil"]
      when RBS::Types::Union then type.types.flat_map { arms(_1) }
      when RBS::Types::Literal, RBS::Types::Bases::Nil, RBS::Types::Bases::Bool then [type.to_s]
      when RBS::Types::ClassInstance, RBS::Types::Interface, RBS::Types::Alias
        args = type.args.map { |held| held.is_a?(RBS::Types::Bases::Any) ? "untyped" : union([held]) }
        return [nil] if args.any?(&:nil?)

        [args.empty? ? type.name.to_s : "#{type.name}[#{args.join(", ")}]"]
      else [nil]
      end
    end
  end
end
