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
  # than its request there, so that one stays, in words that name the nil.
  #
  # It is pure: a text and a diagnostic in, what is left of it out. It knows
  # Prism and nothing of Steep or files.
  module EmptyLiterals
    ID = "Ruby::UnannotatedEmptyCollection" #: String

    # What gives nil on an empty list or hash, by how many arguments it is
    # given: `first(2)` and `[][0, 1]` give a list.
    NOTHING = {
      Prism::ArrayNode => { first: 0, last: 0, max: 0, min: 0, sample: 0, pop: 0, shift: 0, max_by: 0, min_by: 0, find: 0, detect: 0, at: 1 },
      Prism::HashNode => { first: 0, max: 0, min: 0, shift: 0, max_by: 0, min_by: 0, find: 0, detect: 0, key: 1 }
    }.freeze #: Hash[Class, Hash[Symbol, Integer]]

    # The ones that give an enumerator with no block. With one they give nil,
    # whatever the block does, since it never runs.
    BLOCKS = %i[max_by min_by find detect].freeze #: Array[Symbol]

    # The methods that nil answers, by Ruby's own code or Active Support's.
    # An app without Active Support gets no finding for the last ones, which
    # says less than it could and nothing wrong.
    ANSWERED = (NilClass.instance_methods + %i[acts_like? as_json blank? deep_dup duplicable? html_safe? in? instance_values presence present? to_json to_param to_query try try! with with_options]).to_set.freeze #: Set[Symbol]

    # The diagnostic, or nil for a request that names no mistake.
    # @rbs diagnostic: Diagnostic
    # @rbs &text: (String) -> String?
    #: (Diagnostic) { (String) -> String? } -> Diagnostic?
    def self.left(diagnostic)
      return diagnostic unless diagnostic.id == ID

      # A template's text is no Ruby, so no literal is found in it.
      literal, read, call = uses(Trees.of(yield(diagnostic.path) || "").value, diagnostic)
      return unless literal && read.is_a?(Prism::CallNode) && call.is_a?(Prism::CallNode)
      return unless receives?(read, literal) && receives?(call, read) && gives_nil?(literal, read) && !ANSWERED.include?(call.name)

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
        return [node, *above.last(2).reverse] if NOTHING.key?(node.class) && location.start_line == diagnostic.line && location.start_character_column == diagnostic.column &&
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
      return false if BLOCKS.include?(read.name) && read.block.nil?
      return false unless given.all? { |argument| argument.is_a?(Prism::IntegerNode) || argument.is_a?(Prism::SymbolNode) || argument.is_a?(Prism::StringNode) }

      read.name == :[] ? given.size == 1 : NOTHING.fetch(literal.class)[read.name] == given.size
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
