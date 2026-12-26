# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # What a test says of the length of a text or a list, for a slice of it:
  #
  #     name[1..].upcase if name.start_with?("@")
  #     name[0].upcase unless name.empty?
  #     words[1..].map(&:upcase) if words.size > 1
  #     name[/\d+/].to_i if name.match?(/\d+/)
  #     at = line.index(":") or return
  #     line[at + 1..].strip
  #
  # `String#[]` and `Array#[]` give nil only for a place that is not there, so
  # a slice is there where the value is as long as the slice asks for. `needs`
  # says how long that is, and `least` how long a test shows the value to be.
  # What neither knows, as a size held in a variable, says nothing, and the
  # refusal stays.
  #
  # Whether a test holds where the slice runs, and whether anything between
  # them changes the value, is TestedValues' to say.
  #
  # It is pure: nodes in, numbers and answers out. It knows Prism and nothing
  # of the checker or files.
  module TestedSlices
    NAMES = %i[[] slice].freeze #: Array[Symbol]
    OWN = %w[::String#[] ::String#slice ::Array#[] ::Array#slice].freeze #: Array[String]
    SIZES = %i[count length size].freeze #: Array[Symbol]
    PLACES = %i[index rindex].freeze #: Array[Symbol]
    MATCHES = %i[=~ match match? ===].freeze #: Array[Symbol]

    # The questions a test may ask here. One that the app defines itself may
    # answer anything.
    ASKED = [*SIZES, *PLACES, *MATCHES, *NAMES, :any?, :blank?, :empty?, :end_with?, :include?, :none?, :present?, :start_with?].freeze #: Array[Symbol]

    # Whether the call may be a slice by what the text shows.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.slice?(call) = NAMES.include?(call.name) && !call.receiver.nil? && call.block.nil? && !call.safe_navigation?

    # Whether the node calls something on the text whose size says where the
    # slice starts, or hands it on: `name[prefix.size..]` is as long as the
    # prefix is by then.
    # @rbs slice: Prism::CallNode
    # @rbs node: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> bool
    def self.part?(slice, node)
      return false unless slice?(slice) && node.is_a?(Prism::CallNode)

      start = only(start_of(slice))
      part = start.receiver if start.is_a?(Prism::CallNode) && SIZES.include?(start.name)
      return false unless part.is_a?(Prism::LocalVariableReadNode)

      (same?(node.receiver, part) && !SIZES.include?(node.name)) || arguments(node).any? { same?(_1, part) }
    end

    # Whether the call reads one place, and no range of them.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.element?(call) = start_of(call).nil?

    # Whether the test, as it came out, says that the slice is there. A list
    # that holds a text says nothing of how long the list is.
    # @rbs test: Prism::Node
    # @rbs truth: bool
    # @rbs slice: Prism::CallNode
    # @rbs list: bool
    #: (Prism::Node, bool, Prism::CallNode, bool) -> bool
    def self.there?(test, truth, slice, list)
      # `name.start_with?("a") || name.start_with?("b")`
      return truth && [test.left, test.right].all? { there?(only(_1) || _1, true, slice, list) } if test.is_a?(Prism::OrNode)
      return false unless test.is_a?(Prism::CallNode) && test.block.nil? && !test.safe_navigation?
      return true if truth && !list && (matched?(test, slice) || behind?(test, slice))

      need = needs(slice) or return false
      least = least(test, truth, slice.receiver, list)
      !least.nil? && least >= need
    end

    # Whether the slice starts at a place that `index` found in the same
    # value, or up to as many behind it as the text that was found is long.
    # @rbs slice: Prism::CallNode
    # @rbs place: Prism::LocalVariableWriteNode
    # @rbs list: bool
    #: (Prism::CallNode, Prism::LocalVariableWriteNode, bool) -> bool
    def self.from?(slice, place, list)
      found = place.value
      return false unless found.is_a?(Prism::CallNode) && PLACES.include?(found.name) && same?(found.receiver, slice.receiver) && found.block.nil?

      looked, *more = arguments(found)
      return false if looked.nil? || more.any?

      start = start_of(slice)
      start = only(start)
      behind = 0
      if start.is_a?(Prism::CallNode) && start.name == :+
        step = arguments(start).first
        return false unless step.is_a?(Prism::IntegerNode) && !step.value.negative?

        behind = step.value
        start = start.receiver
      end
      start.is_a?(Prism::LocalVariableReadNode) && start.name == place.name && behind <= (list ? 1 : length(looked))
    end

    # `case line[0] when "+", "-" then line[1..]`.
    # @rbs asked: Prism::Node
    # @rbs branch: Prism::WhenNode
    # @rbs slice: Prism::CallNode
    # @rbs list: bool
    #: (Prism::Node, Prism::WhenNode, Prism::CallNode, bool) -> bool
    def self.chosen?(asked, branch, slice, list)
      return false if list || !asked.is_a?(Prism::CallNode)

      need = needs(slice)
      !need.nil? && branch.conditions.all? { |text| (least = equal(asked, text, slice.receiver)) && least >= need }
    end

    # How long the value has to be for the slice, nil where the text does not
    # say. A slice may start right behind the last place, and gives an empty
    # one there; a single place has to be there itself.
    # @rbs slice: Prism::CallNode
    #: (Prism::CallNode) -> Integer?
    def self.needs(slice)
      start = only(start_of(slice))
      return start.value.negative? ? -start.value : start.value if start.is_a?(Prism::IntegerNode)

      if start.is_a?(Prism::CallNode) && start.name == :- && size_of?(start.receiver, slice.receiver)
        less = arguments(start).first
        return less.value if less.is_a?(Prism::IntegerNode) && !less.value.negative?
      end
      place, *more = arguments(slice)
      return unless more.empty? && place.is_a?(Prism::IntegerNode)

      place.value.negative? ? -place.value : place.value + 1
    end

    # How long the test, as it came out, shows the value to be.
    # @rbs test: Prism::CallNode
    # @rbs truth: bool
    # @rbs value: Prism::Node?
    # @rbs list: bool
    #: (Prism::CallNode, bool, Prism::Node?, bool) -> Integer?
    def self.least(test, truth, value, list)
      given = arguments(test)
      if same?(test.receiver, value)
        case test.name
        when :empty?, :blank? then return (1 unless truth)
        when :present? then return (1 if truth)
        when :any? then return (1 if truth && given.empty?)
        when :none? then return (1 if !truth && given.empty?)
        when :start_with?, :end_with?, :include? then return ((list ? 1 : given.map { length(_1) }.min) if truth)
        when :[], :slice then return (needs(test) if truth)
        end
      end
      return compared(test.name, truth, given) if size_of?(test.receiver, value)

      equal(test.receiver, given.first, value) if truth && test.name == :==
    end

    # `name[0] == "@"`: what is not there equals no text.
    # @rbs asked: Prism::Node?
    # @rbs text: Prism::Node?
    # @rbs value: Prism::Node?
    #: (Prism::Node?, Prism::Node?, Prism::Node?) -> Integer?
    def self.equal(asked, text, value)
      return unless text.is_a?(Prism::StringNode) && asked.is_a?(Prism::CallNode) && slice?(asked) && same?(asked.receiver, value)

      start_of(asked) ? length(text) : needs(asked)
    end
    private_class_method :equal

    # What a comparison of the size says.
    # @rbs name: Symbol
    # @rbs truth: bool
    # @rbs given: Array[Prism::Node]
    #: (Symbol, bool, Array[Prism::Node]) -> Integer?
    def self.compared(name, truth, given)
      return (1 if truth) if name == :positive?
      return (1 unless truth) if name == :zero?

      number = given.first
      return unless number.is_a?(Prism::IntegerNode)

      case name
      when :> then truth ? number.value + 1 : nil
      when :>= then truth ? number.value : nil
      when :< then truth ? nil : number.value
      when :<= then truth ? nil : number.value + 1
      when :== then truth ? number.value : (1 if number.value.zero?)
      when :!= then truth ? (1 if number.value.zero?) : number.value
      end
    end
    private_class_method :compared

    # `name[/\d+/]` behind a match of the same pattern, as it is written.
    # @rbs test: Prism::CallNode
    # @rbs slice: Prism::CallNode
    #: (Prism::CallNode, Prism::CallNode) -> bool
    def self.matched?(test, slice)
      pattern, *more = arguments(slice)
      return false unless pattern.is_a?(Prism::RegularExpressionNode) && more.empty? && MATCHES.include?(test.name)

      other, *rest = arguments(test)
      rest.empty? && [[test.receiver, other], [other, test.receiver]].any? { |value, asked| same?(value, slice.receiver) && same?(asked, pattern) }
    end
    private_class_method :matched?

    # `name[prefix.size..]` behind `name.start_with?(prefix)`.
    # @rbs test: Prism::CallNode
    # @rbs slice: Prism::CallNode
    #: (Prism::CallNode, Prism::CallNode) -> bool
    def self.behind?(test, slice)
      return false unless %i[start_with? end_with? include?].include?(test.name) && same?(test.receiver, slice.receiver)

      part, *more = arguments(test)
      more.empty? && (part.is_a?(Prism::LocalVariableReadNode) || part.is_a?(Prism::ConstantReadNode)) && size_of?(only(start_of(slice)), part)
    end
    private_class_method :behind?

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Integer
    def self.length(node) = node.is_a?(Prism::StringNode) ? node.unescaped.length : 0
    private_class_method :length

    # Where a slice of more than one place starts.
    # @rbs slice: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def self.start_of(slice)
      place, size, *more = arguments(slice)
      range = only(place)
      return range.left if range.is_a?(Prism::RangeNode) && size.nil?

      place if more.empty? && size.is_a?(Prism::IntegerNode) && !size.value.negative?
    end
    private_class_method :start_of

    # @rbs node: Prism::Node?
    # @rbs value: Prism::Node?
    #: (Prism::Node?, Prism::Node?) -> bool
    def self.size_of?(node, value) = node.is_a?(Prism::CallNode) && SIZES.include?(node.name) && node.arguments.nil? && node.block.nil? && same?(node.receiver, value)
    private_class_method :size_of?

    # What stands in brackets alone.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.only(node)
      return node unless node.is_a?(Prism::ParenthesesNode)

      body = node.body
      body.is_a?(Prism::StatementsNode) && body.body.one? ? only(body.body.first) : node
    end
    private_class_method :only

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.arguments(call) = call.arguments&.arguments || []
    private_class_method :arguments

    # @rbs one: Prism::Node?
    # @rbs other: Prism::Node?
    #: (Prism::Node?, Prism::Node?) -> bool
    def self.same?(one, other) = !one.nil? && !other.nil? && one.class == other.class && one.slice == other.slice
    private_class_method :same?
  end
end
