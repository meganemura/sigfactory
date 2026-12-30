# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # What a list holds once a block has picked its elements, where the test in
  # the block says more than the signature of the method:
  #
  #     notes.reject(&:nil?).map(&:upcase)
  #     parts.select { |part| part.is_a?(String) }.map(&:strip)
  #     parts.find { |part| part.is_a?(Order) }&.total
  #     parts.grep(Order).sum(&:total)
  #
  # The signatures give each of them the class of the whole list's elements.
  # The checker follows such a test in a block's own body, so `edits` writes
  # the same thing with the element handed on from there, each in a list of
  # its own, since the element may be nil or false itself:
  #
  #     parts.filter_map { |part| [part] if(part.is_a?(String)) }.map{|_s|_s[0]}
  #
  # A test that the checker does not follow, as `present?`, holds for no nil,
  # so `compact` in front of it changes nothing of the result.
  #
  # It is pure: a call and the methods the checker says it reaches in, the
  # places of its text and what to write there out (LiteralShapes). It knows
  # Prism and nothing of Steep or files.
  module FilteredLists
    PICKS = %i[select filter find_all].freeze #: Array[Symbol]
    FIRST = %i[find detect].freeze #: Array[Symbol]

    # The tests that nil fails, and those that nil alone, or nil among
    # others, passes.
    HELD = %i[present? itself].freeze #: Array[Symbol]
    EMPTY = %i[nil? blank?].freeze #: Array[Symbol]

    NAMES = [*PICKS, *FIRST, :reject, :grep].freeze #: Array[Symbol]
    LISTS = %w[::Array ::Enumerable].freeze #: Array[String]

    # A `find{true}` behind it gives the first of the list, or nil, which the
    # signature of `first` does not say.
    PICKED = "map{|_s|_s[0]}" #: String

    # @rbs!
    #   type place = [Integer, Integer, Integer, Integer, Integer, String, Integer]

    # A place may carry more information after the text, such as the
    # length that orders the closing parts of two nested calls.
    #: (place) -> String
    def self.replacement(place) = place.fetch(5)

    # Each place is a line, the columns from and to, the bytes from and to,
    # the text to stand there, and the byte length of the expression
    # an insertion follows (zero for other edits).
    # @rbs call: Prism::CallNode
    # @rbs reached: Array[String]
    #: (Prism::CallNode, Array[String]) -> Array[place]
    def self.edits(call, reached)
      selector = call.message_loc
      return [] if selector.nil? || reached.empty?

      owners = reached.map { _1.split("#").first.to_s }.uniq
      hash = owners == ["::Hash"]
      return [] unless hash || (owners - LISTS).empty?

      block = call.block
      return grepped(call, selector) if call.name == :grep
      return [] if call.arguments
      compacted = [front(selector, call.safe_navigation? ? "compact&." : "compact.")] #: Array[place]
      return tested(block.expression, call.name) && !hash ? compacted : [] if block.is_a?(Prism::BlockArgumentNode)
      return [] unless block.is_a?(Prism::BlockNode) && (test = only(block)) && (names = names_of(block))

      # A hash hands a block of two names its key and its value, and one of
      # one name the pair, which is no nil.
      return names.size == 2 && holds?(test, names.last, call.name) ? compacted : [] if hash
      return [] unless names.one?

      # With `&.` in front, each call goes on only where there is a list.
      name = names.first.to_s
      dot = call.safe_navigation? ? "&." : "."
      compact = "compact#{dot}" if holds?(test, name, call.name)
      negated = call.name == :reject
      [
        over(selector, "#{compact}filter_map"), front(test.location, "[#{name}] if(#{"!(" if negated}"), behind(test.location, negated ? "))" : ")"),
        behind(block.location, "#{dot}#{PICKED}#{"#{dot}find{true}" if FIRST.include?(call.name)}")
      ]
    end

    # `grep` with one class takes what `===` holds for.
    # @rbs call: Prism::CallNode
    # @rbs selector: Prism::Location
    #: (Prism::CallNode, Prism::Location) -> Array[place]
    def self.grepped(call, selector)
      given = call.arguments&.arguments || []
      kind = given.first
      last = call.closing_loc
      return [] unless given.one? && last && call.block.nil? && (kind.is_a?(Prism::ConstantReadNode) || kind.is_a?(Prism::ConstantPathNode)) && selector.start_line == last.end_line

      [[selector.start_line, selector.start_character_column, last.end_character_column, selector.start_offset, last.end_offset, "filter_map{|_x|[_x] if #{kind.slice}===_x}#{call.safe_navigation? ? "&." : "."}#{PICKED}", 0]]
    end
    private_class_method :grepped

    # The one expression of a block's body, where nothing leaves the block
    # ahead of it.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Prism::Node?
    def self.only(block)
      body = block.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?

      test = body.body.first
      test unless test.nil? || leaves?(test)
    end
    private_class_method :only

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.leaves?(node)
      [Prism::NextNode, Prism::BreakNode, Prism::RedoNode, Prism::ReturnNode].any? { _1 === node } || node.compact_child_nodes.any? { leaves?(_1) }
    end
    private_class_method :leaves?

    # The names of a block's parameters, where it has nothing but plain ones.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Array[String]?
    def self.names_of(block)
      case parameters = block.parameters
      when Prism::ItParametersNode then ["it"]
      when Prism::NumberedParametersNode then (1..parameters.maximum).map { "_#{_1}" }
      when Prism::BlockParametersNode
        inner = parameters.parameters
        return if inner.nil? || inner.compact_child_nodes != inner.requireds

        names = inner.requireds.filter_map { _1.name.to_s if _1.is_a?(Prism::RequiredParameterNode) }
        names if names.size == inner.requireds.size
      end
    end
    private_class_method :names_of

    # Whether the symbol of `&:nil?` leaves no nil among what the method
    # gives.
    # @rbs symbol: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.tested(symbol, name)
      return false unless symbol.is_a?(Prism::SymbolNode)

      (name == :reject ? EMPTY : HELD).include?(symbol.unescaped.to_sym)
    end
    private_class_method :tested

    # The same of a block's body: the element itself, one of these tests of
    # it, or one of them and more.
    # @rbs test: Prism::Node
    # @rbs name: String?
    # @rbs method: Symbol
    #: (Prism::Node, String?, Symbol) -> bool
    def self.holds?(test, name, method)
      if method == :reject
        return holds?(test.left, name, method) || holds?(test.right, name, method) if test.is_a?(Prism::OrNode)

        return test.is_a?(Prism::CallNode) && EMPTY.include?(test.name) && test.receiver&.slice == name
      end
      return holds?(test.left, name, method) || holds?(test.right, name, method) if test.is_a?(Prism::AndNode)
      return true if test.slice == name
      return false unless test.is_a?(Prism::CallNode)

      inner = test.receiver
      return holds?(inner, name, :reject) if test.name == :! && inner && !inner.is_a?(Prism::OrNode)

      HELD.include?(test.name) && inner&.slice == name
    end
    private_class_method :holds?

    # Whether the node gives a local or a parameter of the name a value.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.gives?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode,
           Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        node.name == name
      else false
      end
    end

    # @rbs place: Prism::Location
    # @rbs text: String
    #: (Prism::Location, String) -> place
    def self.front(place, text) = [place.start_line, place.start_character_column, place.start_character_column, place.start_offset, place.start_offset, text, 0]

    # @rbs place: Prism::Location
    # @rbs text: String
    #: (Prism::Location, String) -> place
    def self.behind(place, text) = [place.end_line, place.end_character_column, place.end_character_column, place.end_offset, place.end_offset, text, place.length]

    # @rbs place: Prism::Location
    # @rbs text: String
    #: (Prism::Location, String) -> place
    def self.over(place, text) = [place.start_line, place.start_character_column, place.end_character_column, place.start_offset, place.end_offset, text, 0]

    # The places of a text in another one with the same lines, some of them
    # written anew. A line that is not as it was says no place.
    # @rbs places: Array[place]
    # @rbs text: String
    # @rbs anew: String
    #: (Array[place], String, String) -> Array[place]
    def self.moved(places, text, anew)
      return places if text == anew

      was = text.b.lines
      now = anew.b.lines
      places.filter_map do |line, first, last, from, to, put, width|
        next if was[line - 1] != now[line - 1]

        by = now.first(line - 1).sum(&:bytesize) - was.first(line - 1).sum(&:bytesize)
        [line, first, last, from + by, to + by, put, width]
      end
    end
  end
end
