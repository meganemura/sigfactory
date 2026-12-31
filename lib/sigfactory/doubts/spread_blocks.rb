# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require "set"
require_relative "misread_forms"
require_relative "../next_values"
require_relative "../parameters"

module Sigfactory
  # Pure: a Ruby text and the calls the checker found in it in, the defs out
  # that hold a block which takes one value apart where the checkers do not
  # follow, with the lines that MisreadForms gives too.
  #
  # `rows.map { |key, value| value }` gives the block an Array's elements.
  # The checkers do the same where the type of the value is one Array or one
  # tuple. Of any other type they give the first parameter the whole value,
  # and the rest nil: of `Array[Integer]?`, of `String | Array[String]`, as
  # `"ab".scan(/(a)(b)/)` holds, and of a class with a `to_ary`. A nested
  # `(a, b)` is read alike.
  #
  # What a block is handed follows from the name of the call and the type of
  # its receiver. Where the name says nothing, a union with an Array in it
  # anywhere in the receiver's type is enough to give the def up, and so is
  # one in the type of an argument, or in the block of the method's
  # signature, which the caller names. It knows Prism, RBS's types, and
  # nothing of Steep, files, or Rails.
  module SpreadBlocks
    # The calls that hand the block one element of the receiver.
    ONE = %i[
      each map collect flat_map collect_concat select filter reject find detect find_all find_index index rindex partition group_by
      sort_by min_by max_by minmax_by sum any? all? none? one? count each_entry filter_map to_h uniq take_while drop_while chunk_while
      map! collect! select! filter! reject! sort_by! uniq! delete_if keep_if reverse_each each_pair cycle sum to_set chunk tally_by
    ].to_set.freeze #: Set[Symbol]
    # Those that hand it a list of elements.
    LISTS = %i[each_slice each_cons combination permutation repeated_combination repeated_permutation].freeze #: Array[Symbol]
    # Those that hand it an element and another value, or two elements.
    INDEXED = %i[each_with_index with_index each_with_object with_object].freeze #: Array[Symbol]
    FOLDS = %i[inject reduce].freeze #: Array[Symbol]
    COMPARES = %i[sort sort! min max minmax slice_when].freeze #: Array[Symbol]
    # Those that hand it the receiver.
    SELF = %i[then yield_self tap].freeze #: Array[Symbol]

    # The classes whose first type parameter is the element.
    HOLDERS = %w[::Array ::Set ::Range ::Enumerator ::Enumerator::Lazy ::Enumerator::Chain ::Enumerable ::Struct].freeze #: Array[String]
    # Classes with no `to_ary`, whose objects stay whole.
    WHOLE = %w[::Integer ::Float ::Rational ::Complex ::String ::Symbol ::Range ::Time ::Date ::DateTime ::Regexp ::Hash].freeze #: Array[String]

    UNTYPED = RBS::Types::Bases::Any.new(location: nil, todo: false) #: RBS::Types::Bases::Any

    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs mixed: Set[Symbol] -- the methods whose signature hands a block such a union
    #: (String, Array[Parameters::Call], Set[Symbol]) -> NextValues::Found
    def self.scan(text, calls, mixed)
      return NextValues::NONE unless text.scrub.match?(/\||\b_2\b|\bfor\b/)

      # A call has no column, so each call of the name on the line counts.
      by_name = calls.group_by { [_1.line, _1.name] }
      MisreadForms.found(text) do |node|
        case node
        when Prism::ForNode
          # The checker says no type of what a `for` goes through.
          "it takes the values of a `for` apart" if node.index.is_a?(Prism::MultiTargetNode) && !node.collection.is_a?(Prism::HashNode)
        when Prism::CallNode
          given = places(node.block)
          next if given.nil?

          rows = by_name[[(node.message_loc || node.location).start_line, node.name.to_s]] || by_name[[node.location.start_line, node.name.to_s]] || []
          "the block of `#{node.name}` takes a value apart" if mixed.include?(node.name) || rows.any? { |row| hands_mixed?(row) || ((type = row.receiver_type) && !follows?(node.name, given, type)) }
        end
      end
    end

    # Whether a call has an argument with such a union in it. What a method
    # hands its block may come from an argument, as in `zip(rows)` and
    # `each_with_object(row)`, and the name does not say so.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def self.hands_mixed?(call)
      [*call.arguments.map(&:last), *call.keywords.values, call.spread].compact.any? do |written|
        (type = RBS::Parser.parse_type(written, require_eof: true)) && mixed?(type)
      rescue RBS::ParsingError
        written.include?("|") || written.include?("?")
      end
    end
    private_class_method :hands_mixed?

    # Whether a type holds a union of an Array and something else, which may
    # be nil.
    # @rbs type: untyped -- an RBS type
    #: (untyped) -> bool
    def self.mixed?(type)
      arms = arms_of(type)
      (arms.size > 1 && arms.any? { list?(_1) }) || type.each_type.any? { mixed?(_1) }
    end

    # The parameters of a block that may take a value apart, each as the node
    # or nil for a plain one; nil for a block that takes none apart.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::MultiTargetNode?]?
    def self.places(block)
      return unless block.is_a?(Prism::BlockNode)

      case (named = block.parameters)
      when Prism::NumberedParametersNode then named.maximum > 1 ? [nil] * named.maximum : nil
      when Prism::BlockParametersNode
        list = named.parameters or return
        found = (list.requireds + list.optionals + [list.rest].compact + list.posts).map { _1.is_a?(Prism::MultiTargetNode) ? _1 : nil }
        found if found.size > 1 || found.any?
      end
    end
    private_class_method :places

    # Whether the checkers bind the parameters as Ruby does, where the call
    # stands on a receiver of the type.
    # @rbs name: Symbol
    # @rbs given: Array[Prism::MultiTargetNode?]
    # @rbs written: String
    #: (Symbol, Array[Prism::MultiTargetNode?], String) -> bool
    def self.follows?(name, given, written)
      type = RBS::Parser.parse_type(written, require_eof: true)
      return true if type.nil? || type.is_a?(RBS::Types::Bases::Any)

      element = element_of(type)
      return !mixed?(type) if element.nil? && !SELF.include?(name)

      element ||= UNTYPED
      if ONE.include?(name) then bound?(given, element)
      elsif LISTS.include?(name) then bound?(given, list_of(element))
      elsif SELF.include?(name) then bound?(given, type)
      elsif INDEXED.include?(name) then each_bound?(given, [element, UNTYPED])
      elsif FOLDS.include?(name) then each_bound?(given, [UNTYPED, element])
      elsif COMPARES.include?(name) then each_bound?(given, [element, element])
      else !mixed?(type)
      end
    rescue RBS::ParsingError
      # A type that only the checker can write, as one of its own variables.
      !written.include?("|") && !written.include?("?")
    end
    private_class_method :follows?

    # What the receiver holds: a Hash hands a block a pair.
    # @rbs type: untyped
    #: (untyped) -> untyped
    def self.element_of(type)
      case type
      when RBS::Types::Tuple then type.types.empty? ? UNTYPED : RBS::Types::Union.new(types: type.types, location: nil)
      when RBS::Types::ClassInstance
        return RBS::Types::Tuple.new(types: type.args, location: nil) if type.name.to_s == "::Hash" && type.args.size == 2

        type.args.first if HOLDERS.include?(type.name.to_s)
      end
    end
    private_class_method :element_of

    #: (untyped) -> ::RBS::Types::ClassInstance
    def self.list_of(element) = RBS::Types::ClassInstance.new(name: RBS::TypeName.parse("::Array"), args: [element], location: nil)
    private_class_method :list_of

    # Whether one value of the type is read right over the parameters: one
    # `(a, b)` alone takes the value itself.
    # @rbs given: Array[Prism::MultiTargetNode?]
    # @rbs type: untyped
    #: (Array[Prism::MultiTargetNode?], untyped) -> bool
    def self.bound?(given, type)
      only = given.first
      given.size == 1 && only ? bound?(parts_of(only), type) : apart?(given, type)
    end
    private_class_method :bound?

    # @rbs given: Array[Prism::MultiTargetNode?]
    # @rbs types: Array[untyped]
    #: (Array[Prism::MultiTargetNode?], Array[untyped]) -> bool
    def self.each_bound?(given, types)
      # A block of one parameter is YieldedValues' to ask about.
      given.each_with_index.all? { |each, i| each.nil? || bound?([each], types[i] || UNTYPED) }
    end
    private_class_method :each_bound?

    # @rbs given: Array[Prism::MultiTargetNode?]
    # @rbs type: untyped
    #: (Array[Prism::MultiTargetNode?], untyped) -> bool
    def self.apart?(given, type)
      arms = arms_of(type)
      one = arms.first
      return true if arms.all? { whole?(_1) }
      return false unless arms.one?

      case one
      when RBS::Types::Bases::Any then true
      when RBS::Types::Tuple then given.each_with_index.all? { |each, i| each.nil? || bound?([each], one.types[i] || UNTYPED) }
      when RBS::Types::ClassInstance then list?(one) && given.compact.all? { bound?([_1], one.args.first || UNTYPED) }
      else false
      end
    end
    private_class_method :apart?

    #: (Prism::MultiTargetNode) -> Array[Prism::MultiTargetNode?]
    def self.parts_of(target) = [*target.lefts, target.rest, *target.rights].compact.map { _1.is_a?(Prism::MultiTargetNode) ? _1 : nil }
    private_class_method :parts_of

    # The members of a union, with nil for an optional type.
    # @rbs type: untyped
    #: (untyped) -> Array[untyped]
    def self.arms_of(type)
      case type
      when RBS::Types::Union then type.types.flat_map { arms_of(_1) }.uniq
      when RBS::Types::Optional then [*arms_of(type.type), RBS::Types::Bases::Nil.new(location: nil)].uniq
      else [type]
      end
    end
    private_class_method :arms_of

    #: (untyped) -> bool
    def self.list?(type) = type.is_a?(RBS::Types::Tuple) || (type.is_a?(RBS::Types::ClassInstance) && type.name.to_s.delete_prefix("::") == "Array")
    private_class_method :list?

    # @rbs type: untyped
    #: (untyped) -> bool
    def self.whole?(type)
      case type
      when RBS::Types::Bases::Nil, RBS::Types::Bases::Bool, RBS::Types::Literal, RBS::Types::ClassSingleton, RBS::Types::Proc then true
      when RBS::Types::ClassInstance then WHOLE.include?(type.name.to_s)
      else false
      end
    end
    private_class_method :whole?
  end
end
