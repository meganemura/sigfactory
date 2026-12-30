# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The checker asks for the type of each empty list or hash, since it does
  # not know what goes into it:
  #
  #     notes = []
  #     row.fetch("tags", []).map { |tag| tag.strip }
  #     stub.returns([])
  #
  # Ruby runs each of them, and the value is known: it holds nothing until
  # some line adds to it. So the request names no mistake, and `check` leaves
  # it out. The elements stay untyped as before, and `sigfactory untyped`
  # lists what has no type for it. A misspelled method on the list itself is
  # a refusal of its own.
  #
  # One use may be a mistake: to ask the literal for an element and call a
  # method on the nil that it gives, as `[].max + 1` does. The checker says no
  # more than its request there, so that one stays as it is. It says nothing
  # of nil, since a library that only a test loads may give nil the method.
  #
  # It is pure: a text and a diagnostic in, whether it names no mistake out.
  # It knows Prism and nothing of Steep or files.
  module EmptyLiterals
    ID = "Ruby::UnannotatedEmptyCollection" #: String

    # What gives nil on an empty list or hash when it is given nothing.
    # `first(2)` gives a list.
    BARE = { Prism::ArrayNode => %i[first last max min sample pop shift], Prism::HashNode => %i[first max min shift] }.freeze #: Hash[Class, Array[Symbol]]
    # What gives nil with a block, whatever the block does, since it never
    # runs. With no block these give an enumerator or raise.
    BLOCKS = %i[max min max_by min_by find detect reduce inject].freeze #: Array[Symbol]
    # What gives nil for a place. A list takes a number alone.
    PLACES = { Prism::ArrayNode => %i[[] at slice dig], Prism::HashNode => %i[[] key dig] }.freeze #: Hash[Class, Array[Symbol]]
    KEYS = { Prism::ArrayNode => [Prism::IntegerNode], Prism::HashNode => [Prism::IntegerNode, Prism::SymbolNode, Prism::StringNode] }.freeze #: Hash[Class, Array[Class]]

    # The methods that nil has in Ruby itself.
    ANSWERED = NilClass.instance_methods.to_set.freeze #: Set[Symbol]

    # Whether the diagnostic is a request that names no mistake.
    # @rbs diagnostic: Diagnostic
    # @rbs &text: (String) -> String?
    #: (Diagnostic) { (String) -> String? } -> bool
    def self.runs?(diagnostic)
      return false unless diagnostic.id == ID

      # A template's text is no Ruby, so no literal is found in it.
      literal, read, call = uses(Trees.of(yield(diagnostic.path) || "").value, diagnostic)
      return true unless literal && read.is_a?(Prism::CallNode) && call.is_a?(Prism::CallNode)

      !(receives?(read, literal) && receives?(call, read) && gives_nil?(literal, read)) || ANSWERED.include?(call.name)
    end

    # The empty literal at the place of the diagnostic, and the two nodes
    # around it. It walks the whole tree, since the body of a heredoc stands
    # outside the place of the node that holds it.
    # @rbs tree: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> Array[Prism::Node]
    def self.uses(tree, diagnostic)
      left = [[tree]] #: Array[Array[Prism::Node]]
      while (place = left.pop)
        node = place.fetch(0)
        return place if BARE.key?(node.class) && node.start_line == diagnostic.line && node.start_character_column == diagnostic.column && node.compact_child_nodes.empty?

        node.compact_child_nodes.each { left << [_1, *place.first(2)] }
      end
      []
    end
    private_class_method :uses

    # Whether the call is one on the node, and not `&.`, which asks for the nil.
    # @rbs call: Prism::CallNode
    # @rbs node: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> bool
    def self.receives?(call, node) = call.receiver.equal?(node) && !call.safe_navigation?
    private_class_method :receives?

    # @rbs literal: Prism::Node
    # @rbs read: Prism::CallNode
    #: (Prism::Node, Prism::CallNode) -> bool
    def self.gives_nil?(literal, read)
      given = read.arguments&.arguments || []
      return BARE.fetch(literal.class).include?(read.name) || (!read.block.nil? && BLOCKS.include?(read.name)) if given.empty?

      given.size == 1 && PLACES.fetch(literal.class).include?(read.name) && KEYS.fetch(literal.class).include?(given.fetch(0).class)
    end
    private_class_method :gives_nil?
  end
end
