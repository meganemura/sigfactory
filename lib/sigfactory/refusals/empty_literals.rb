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
  # One use is a mistake: to ask the literal for an element and call a method
  # on the nil that it gives, as `[].max + 1` does. The checker says no more
  # than its request there, so that one stays, in words that name the nil
  # where the caller knows what nil answers.
  #
  # It is pure: a text, a diagnostic, and what nil answers in, what is left of
  # the diagnostic out. It knows Prism and nothing of Steep or files.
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
    RUBY = NilClass.instance_methods.to_set.freeze #: Set[Symbol]

    # The diagnostic, or nil for a request that names no mistake. The names
    # that nil answers are the booted app's, or nil where nothing booted: a
    # library may give nil more methods then, so the request stays as it is.
    # @rbs diagnostic: Diagnostic
    # @rbs answers: Set[Symbol]?
    # @rbs defines: ^(String) -> bool -- whether a text may define the name
    # @rbs &text: (String) -> String?
    #: (Diagnostic, answers: Set[Symbol]?, defines: ^(String) -> bool) { (String) -> String? } -> Diagnostic?
    def self.left(diagnostic, answers:, defines:)
      return diagnostic unless diagnostic.id == ID

      # A template's text is no Ruby, so no literal is found in it.
      literal, read, call = uses(Trees.of(yield(diagnostic.path) || "").value, diagnostic)
      return unless literal && read.is_a?(Prism::CallNode) && call.is_a?(Prism::CallNode)
      return unless receives?(read, literal) && receives?(call, read) && gives_nil?(literal, read)

      known = answers || RUBY
      return if known.include?(:method_missing) || known.include?(call.name) || [read.name, call.name, :method_missing].any? { defines.call(_1.to_s) }
      return diagnostic unless answers

      kind = literal.is_a?(Prism::ArrayNode) ? "array" : "hash"
      diagnostic.with(message: "This #{kind} is empty, so `#{read.name}` gives nil. nil has no method `#{call.name}`.")
    end

    # The empty literal at the place of the diagnostic, and the two nodes
    # around it.
    # @rbs tree: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> Array[Prism::Node]
    def self.uses(tree, diagnostic)
      above = [] #: Array[Prism::Node]
      node = tree
      loop do
        location = node.location
        return [node, *above.last(2).reverse] if BARE.key?(node.class) && location.start_line == diagnostic.line && location.start_character_column == diagnostic.column &&
          node.compact_child_nodes.empty?

        above << node
        node = node.compact_child_nodes.find { |child| holds?(child.location, diagnostic) } || (return [])
      end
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

    # @rbs location: Prism::Location
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location, Diagnostic) -> bool
    def self.holds?(location, diagnostic)
      at = [diagnostic.line, diagnostic.column]
      ([location.start_line, location.start_character_column] <=> at).to_i <= 0 && ([location.end_line, location.end_character_column] <=> at).to_i.positive?
    end
    private_class_method :holds?
  end
end
