# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Whether a value of no known type may fill a type parameter that the
  # result of a call is made of. Steep solves `[T] (T, ?T) -> T` for
  # `pick(1, x)` from the 1 alone and leaves x out, so it says Integer where
  # the call may give x back.
  #
  # Pure: a method type of RBS and the places of a call that hold such a value
  # in, yes or no out. It knows no checker and no Ruby syntax.
  module FilledParameters
    # The places of one call whose value is not known: positional arguments by
    # index, the index a splat stands at (it may fill every one from there),
    # keywords by name, whether a `**` may pass any keyword, and whether the
    # block may give it.
    Open = Data.define(
      :positionals, #: Array[Integer]
      :splat, #: Integer?
      :keywords, #: Array[String]
      :keyword_splat, #: bool
      :block #: bool
    )

    # @rbs method_type: untyped
    # @rbs open: Open
    #: (untyped, Open) -> bool
    def self.any?(method_type, open)
      function = method_type.type
      made_of = function.return_type.free_variables & method_type.type_params.map(&:name)
      return false if made_of.empty? || !function.is_a?(::RBS::Types::Function)

      filled(method_type, function, open).any? { |type| type.free_variables.intersect?(made_of) }
    end

    # The types of the parameters that the open places may reach. A trailing
    # parameter takes an argument from the end, which an index from the front
    # does not say, so it counts for each.
    # @rbs method_type: untyped
    # @rbs function: untyped
    # @rbs open: Open
    #: (untyped, untyped, Open) -> Array[untyped]
    def self.filled(method_type, function, open)
      front = function.required_positionals + function.optional_positionals #: Array[untyped]
      rest = [function.rest_positionals, *function.trailing_positionals].compact #: Array[untyped]
      named = function.required_keywords.merge(function.optional_keywords) #: Hash[Symbol, untyped]
      takes_keywords = !named.empty? || !function.rest_keywords.nil?
      reached = open.positionals.flat_map { |index| [front[index], *rest].compact }
      reached += front.drop(open.splat) + rest if open.splat
      if !takes_keywords
        # Keywords to a method that takes none are one more positional, a hash.
        reached += front + rest if open.keyword_splat || !open.keywords.empty?
      elsif open.keyword_splat
        reached += [*named.values, function.rest_keywords].compact
      else
        reached += open.keywords.filter_map { |name| named[name.to_sym] || function.rest_keywords }
      end
      types = reached.map(&:type) #: Array[untyped]
      open.block && method_type.block ? types + [method_type.block.type.return_type] : types
    end
  end
end
