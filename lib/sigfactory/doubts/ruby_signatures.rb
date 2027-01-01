# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "nil_readers"
require_relative "../parameters"
require_relative "../receivers"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # The calls of Ruby's own methods whose signature in RBS says less than what
  # Ruby gives there: `[].inject { ... }` gives nil, which its signature leaves
  # out, and `rows.lazy.map { ... }` gives another Lazy, where the signature
  # says Array. A type that stands on such a call would be wrong, so its def
  # stays untyped. The checkers go on reading the signature as it is, since a
  # nil that a list with elements never gives is no news to the code that calls
  # `inject`. Pure: the checker's calls in, the wrong ones out. It knows
  # nothing of files, Rails, or Steep.
  #
  # The list is what `verification/block_ends` and a run of Ruby's methods by
  # hand found wrong in rbs 4.2; a signature that RBS corrects leaves it.
  module RubySignatures
    # By what the checkers name as reached.
    LEFT_OUT = {
      "::String#casecmp" => "nil for a text of another encoding",
      "::String#casecmp?" => "nil for a text of another encoding",
      # `to_enum(:each) { size }` says what the size is.
      "::Enumerator#size" => "what a block says",
      "::Module#<" => "nil for a class of another line",
      "::Module#<=" => "nil for a class of another line",
      "::Module#>" => "nil for a class of another line",
      "::Module#>=" => "nil for a class of another line",
      "::PStore#transaction" => "nil where its block aborts or commits",
      "::Ractor.store_if_absent" => "what the first block to run gave"
    }.freeze #: Hash[String, String]

    # The checkers read `a & b` on a value that is true or false as false
    # alone: RBS says `false` for any argument of FalseClass#&, and joined
    # with that the first overload of TrueClass#&, for false and nil, takes
    # every argument. So the rounds read a first overload that says both. Its
    # parameter is `top`, since an `untyped` one is what makes them do so.
    SIGNATURE = "class TrueClass\n  def &: (top) -> bool | ...\nend\n" #: String

    # What a number does with another object that has a `coerce`: Ruby gives
    # what the operator gives on the two objects of the pair.
    COERCING = /\A::(?:Integer|Float|Rational|Complex|Numeric)#(?:[-+*\/%&|^]|\*\*|<=>|[<>]=?|div|modulo|divmod|remainder|fdiv|quo|pow)\z/ #: Regexp

    # A number of Ruby's own, by the class or as a literal.
    NUMBER = /\A(?:-?\d|::(?:Integer|Float|Rational|Complex)\z)/ #: Regexp

    # A fold with a block and no start gives nil on what holds nothing. One
    # with arguments has a start, or names a method and is untyped.
    FOLDS = %w[::Enumerable#inject ::Enumerable#reduce].freeze #: Array[String]

    # What Lazy defines again to give another Lazy, and RBS leaves to Enumerable
    # and Enumerator, which give an Array or what `each` gives.
    LAZY = %w[collect collect_concat drop drop_while filter filter_map find_all flat_map grep grep_v map reject select take take_while uniq with_index zip].to_set.freeze #: Set[String]

    # What an Enumerator hands on from the `each` it was made of, where the
    # signature names the enumerator.
    HANDED = %w[each_with_index enum_for to_enum].to_set.freeze #: Set[String]

    # The class that gives each of them.
    GIVEN = LAZY.to_h { [_1, "Enumerator::Lazy"] }.merge(HANDED.to_h { [_1, "Enumerator"] }).freeze #: Hash[String, String]

    ENUMERATORS = %w[::Enumerable# ::Enumerator# ::Kernel# ::Object#].freeze #: Array[String]

    # A type that holds an enumerator: the checkers do not list what `&:uniq`
    # calls on each.
    HOLDS = /[\[{].*::Enumerator\b/ #: Regexp

    # A type that a signature file gives a name of its own (`type rows =
    # Enumerator::Lazy[Row]`): the text does not show what it is.
    NAMED = /(?:\A|::)(?!(?:nil|bool|true|false)\z)[a-z]\w*(?:\[|\z)/ #: Regexp

    # `Array(order)` gives what the value's to_a gives, and [] for nil. The
    # signature says a list of one where the type of the value does not show
    # a to_a, as a union does not where one part has none.
    LISTED = %w[::Kernel#Array ::Kernel.Array].freeze #: Array[String]

    # A type whose to_a the signatures show, so they say a list of any size.
    LISTS = /\A(?:\[|\{|nil\z|::(?:Array|Hash|Set|Range|Struct|Enumerator)\b|::(?:\w+::)*ActiveRecord_\w+\z)/ #: Regexp

    # A value that has no to_a: a literal, or an object of such a class.
    SINGLE = /\A(?:"|:[a-z_"]|-?\d|(?:bool|true|false)\z|::(?:String|Symbol|Integer|Float|Rational|Complex|Regexp|TrueClass|FalseClass)\z)/ #: Regexp

    # A class name such as String can include subclasses with their own
    # order. A string literal cannot. Match both operands in the text,
    # and leave out a line where two comparisons could share the row.
    #: (Hash[String, String]) -> Set[[String, Integer]]
    def self.literal_orders(texts)
      found = Set.new #: Set[[String, Integer]]
      texts.each do |path, text|
        next unless text.include?("<=>")

        orders = Trees.nodes(Trees.of(text).value).filter_map { _1 if _1.is_a?(Prism::CallNode) && _1.name == :<=> }
        counts = Hash.new(0) #: Hash[Integer, Integer]
        orders.each do |node|
          (node.location.start_line..node.location.end_line).each { |line| counts[line] += 1 }
        end
        orders.each do |node|
          next unless (node.location.start_line..node.location.end_line).all? { |line| counts[line] == 1 }

          left = node.receiver
          right = node.arguments&.arguments&.first
          next unless left.is_a?(Prism::ArrayNode) && right.is_a?(Prism::ArrayNode)
          next unless node.block.nil? && node.arguments&.arguments&.size == 1

          next unless literal_list?(left) && literal_list?(right)

          found << [path, node.location.start_line]
          selector = node.message_loc
          found << [path, selector.start_line] if selector
        end
      end
      found
    end

    #: (Prism::ArrayNode) -> bool
    def self.literal_list?(array)
      array.elements.all? do |item|
        case item
        when Prism::ArrayNode then literal_list?(item)
        when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode then true
        else false
        end
      end
    end
    private_class_method :literal_list?

    # The calls with the place and the reason. A class of the project below
    # one of the two answers these names as it does, and the checkers print
    # its name, or `self`, as the receiver, so every such name is held where
    # the project has one. lists says that the project gives some object a
    # to_a or a to_ary, coerces that it gives some object a coerce,
    # and compares that it supplies a comparison of its own.
    # written holds the names of the writers that NilReaders finds in the texts.
    # @rbs calls: Array[Parameters::Call]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs lists: bool
    # @rbs coerces: bool
    # @rbs literals: Set[[String, Integer]]
    # @rbs compares: bool
    # @rbs written: Set[String]
    #: (Array[Parameters::Call], Receivers::Hierarchy, ?lists: bool, ?coerces: bool, ?compares: bool, ?literals: Set[[String, Integer]], ?written: Set[String]) -> Array[[String, Integer, String]]
    def self.wrong(calls, hierarchy, lists: false, coerces: false, compares: false, literals: Set.new, written: Set.new)
      own = hierarchy.parents.each_value.filter_map { _1&.delete_prefix("::") }.uniq.select { _1.start_with?("Enumerator") }
      readers = NilReaders.of(calls, hierarchy, written)
      found = [] #: Array[[String, Integer, String]]
      calls.each do |call|
        why = why(call, own, lists, coerces, compares && !literals.include?([call.path, call.line]), readers)
        found << [call.path, call.line, "`#{call.name}` on line #{call.line} gives #{why}, which Ruby's signature does not say"] if why
      end
      found.uniq
    end

    # @rbs call: Parameters::Call
    # @rbs own: Array[String]
    # @rbs lists: bool
    # @rbs coerces: bool
    # @rbs compares: bool
    # @rbs readers: Set[String]
    #: (Parameters::Call, Array[String], bool, bool, bool, Set[String]) -> String?
    def self.why(call, own, lists, coerces, compares, readers)
      return unless call.kind == "typed"

      left_out = call.reached.filter_map { LEFT_OUT[_1] }.first || NilReaders.why(call, readers)
      return left_out if left_out

      # A start past the end pads the array with nil, even for a fill of
      # length zero. A single range can also specify the span with a block.
      if call.reached.include?("::Array#insert") && (call.arguments.size > 1 || call.spread)
        return "an array padded with nil before the insertion"
      end
      if call.reached.include?("::Array#fill")
        argument = call.arguments.first&.last.to_s
        if call.arguments.size > 1 || call.spread || argument.include?("::Range") || argument == "untyped"
          return "an array padded with nil before the filled span"
        end
      end
      # Array returns the first nonzero comparison unchanged. Even a
      # number on the left may ask the other element to coerce it.
      if compares && call.reached.include?("::Array#<=>")
        sides = [call.receiver_type, call.arguments.first&.last]
        return "what the elements' comparison returns" unless sides.all? { _1.to_s.match?(/\A::Array\[::(?:Integer|Float)\]\z/) }
      end
      if coerces && call.reached.any? { COERCING.match?(_1) } && !Results.arms(call.arguments.first&.last.to_s).all? { NUMBER.match?(_1) }
        return "what the `coerce` of the other object leads to"
      end

      # Range#step and its alias % yield the successive sums. RBS uses
      # the endpoints' type even when an integer range steps by a fraction.
      if call.reached.include?("::Range#step") || call.reached.include?("::Range#%")
        # An integer literal can carry the entire parameter type (Numeric
        # or int). With no block the arithmetic sequence already says Numeric.
        step = call.arguments.first
        integer = step && (step.first == "int" || step.last.match?(/\A(?:-?\d+|::Integer)\z/))
        # An endless range includes nil in its endpoint type.
        endpoints = call.receiver_type.to_s[/\A::Range\[(.+)\]\z/, 1]
        matching = step && %w[::Float ::Rational].include?(step.last) && (Results.arms(endpoints.to_s) - ["nil"]) == [step.last]
        sequence = Results.arms(call.gives.to_s).include?("::Enumerator::ArithmeticSequence")
        return "values of another type between the endpoints" unless sequence || (!call.spread && (!step || integer || matching))
      end
      return "nil where there is nothing to fold" if call.arguments.empty? && call.reached.any? { FOLDS.include?(_1) }

      if call.reached.any? { LISTED.include?(_1) }
        parts = Results.arms(call.arguments.first&.last.to_s)
        return if parts.all? { _1.match?(LISTS) }

        return ("a list of another size" if (parts.size > 1 || lists) && !parts.all? { _1.match?(SINGLE) })
      end

      # `nil` has none of these methods, and reads like such a name.
      arms = Results.arms(call.receiver_type.to_s) - ["nil"]
      return "what `&:name` calls on an enumerator" if arms.any? { _1.match?(HOLDS) }

      given = GIVEN[call.name] or return
      return unless call.reached.any? { _1.start_with?(*ENUMERATORS) }
      return unless own.any? { _1.start_with?(given) } || arms.any? { _1.start_with?("::#{given}") || _1.match?(NAMED) }

      LAZY.include?(call.name) ? "another Lazy" : "what the enumerator was made of gives"
    end
    private_class_method :why
  end
end
