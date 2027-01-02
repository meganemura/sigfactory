# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../held_lines"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # Holds the defs whose types may stand on an overload that the elements of
  # an argument would choose. The checker takes the first overload whose
  # parameters the arguments fit, and an untyped element fits any: of
  # `(Array[Integer]) -> Integer | (Array[String]) -> Symbol` it takes the
  # first for `[x]`, whatever x is. It marks such a choice only where the
  # argument itself is untyped, so this asks about each argument whose type
  # holds an untyped part (Project#choice_by_elements?), and about each block,
  # since an overload may be chosen by what the block gives.
  #
  # A def is held whole, since the value of the call may go on in a local.
  # It is pure: texts and what the checker said of their calls in, the defs
  # and lines out. It knows Prism, and nothing of files, Rails, or overloads.
  class ElementChoices
    # @rbs @choice: ^(Parameters::Call, bool?) -> bool
    # @rbs @held: HeldLines
    # @rbs @blocks: Hash[[String, Integer, String], Array[[bool, Integer?]]]
    # @rbs @spread: Set[[String, Integer, String]]
    # @rbs @answers: Hash[untyped, bool]
    # @rbs @called: Set[[String, Integer, String]]
    # @rbs @supers: Hash[[String, Integer], Array[Integer?]]
    # @rbs @stores: Set[[String, Integer, String]]

    # The word a type uses for a part that nothing is known of.
    OPEN = /\buntyped\b/ #: Regexp

    # choice says whether an argument's elements choose what a call returns,
    # given whether the call passes a block, nil where the text does not say.
    # @rbs texts: Hash[String, String]
    # @rbs choice: ^(Parameters::Call, bool?) -> bool
    #: (Hash[String, String], ^(Parameters::Call, bool?) -> bool) -> void
    def initialize(texts, choice)
      @choice = choice
      @supers = {}
      @blocks = {}
      @answers = {}
      @spread = Set.new
      # `xs[0] = [x]` gives its right side, whatever the method returns.
      @stores = Set.new
      @called = Set.new #: Set[[String, Integer, String]]
      roots = texts.transform_values { Trees.parse(_1).value } #: Hash[String, Prism::Node]
      @held = HeldLines.new(roots)
      roots.each { |path, root| scan(path, root) }
      @stores.subtract(@called)
    end

    # The defs that hold such a call, each with the reason, and the lines
    # whose values may stand on one. Outside every def, the rest of the file
    # is held.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def affected(calls)
      reasons = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      calls.each do |call|
        next unless call.kind == "typed"
        next unless missing_super?(call) || (open?(call) && !@stores.include?([call.path, call.line, call.name]) && chosen?(call))

        @held.hold(call.path, call.line, lines).each do |from|
          reasons[[call.path, from]] ||= "the elements of an argument choose what `#{call.name}` on line #{call.line} returns"
        end
      end
      [reasons, lines]
    end

    private

    # A super row may name the parent method without reporting any of
    # the arguments. Recover arity from the source. A block can travel
    # implicitly, so ask about both shapes.
    #: (Parameters::Call) -> bool
    def missing_super?(call)
      return false unless call.receiver.nil? && call.arguments.empty? && call.keywords.empty?

      counts = @supers[[call.path, call.line]] or return false
      counts.any? do |size|
        given = Array.new(size || 0) { ["unknown", "untyped"] } #: Array[[String, String]]
        answer?(call.with(arguments: given, spread: size ? nil : "super"), nil)
      end
    end

    # Whether an argument is typed with an untyped part, or is a hash in
    # braces, whose type leaves an untyped value out, or the call passes a
    # block, whose result the row does not hold, or spreads a hash whose keys
    # the call does not spell.
    #: (Parameters::Call) -> bool
    def open?(call)
      call.arguments.any? { |node, type| node == "hash" || (node == "block" && type == "untyped") || part?(type) } || call.keywords.any? { |_, type| part?(type) } ||
        (!call.spread.nil? && @spread.include?([call.path, call.line, call.name])) || blocks(call).any?
    end

    # Whether each call of the line that may be this one passes a block. Two
    # calls of one name on a line, as in `Array.new(2) { Mutex.new }`, are
    # told apart by how many arguments they pass.
    #: (Parameters::Call) -> Array[bool]
    def blocks(call)
      @blocks.fetch([call.path, call.line, call.name], []).filter_map { |given, count| [given] if count.nil? || count == call.arguments.size }.flatten
    end

    # How many positional arguments a call passes, nil where its text does
    # not say.
    #: (Prism::ArgumentsNode?) -> Integer?
    def count(arguments)
      given = arguments ? arguments.arguments : [] #: Array[Prism::Node]
      given.count { !_1.is_a?(Prism::KeywordHashNode) } if given.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) || _1.is_a?(Prism::KeywordHashNode) }
    end

    #: (String) -> bool
    def part?(type) = type != "untyped" && type.match?(OPEN)

    #: (Parameters::Call) -> bool
    def chosen?(call)
      blocks = blocks(call).uniq
      answer?(call, blocks.size == 1 ? blocks.first : nil)
    end

    #: (Parameters::Call, bool?) -> bool
    def answer?(call, block)
      key = [call.name, call.reached, call.arguments, call.keywords, call.spread, block]
      return @answers.fetch(key) if @answers.key?(key)

      @answers[key] = @choice.(call, block)
    end

    #: (String, Prism::Node) -> void
    def scan(path, tree)
      at = ->(node) { [path, node.location.start_line, node.name.to_s] } #: ^(Prism::CallNode) -> [String, Integer, String]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode
          (node.attribute_write? ? @stores : @called) << at.(node)
          (@blocks[at.(node)] ||= []) << [!node.block.nil?, count(node.arguments)]
          @spread << at.(node) unless spelled?(node.arguments)
        when Prism::SuperNode, Prism::ForwardingSuperNode
          if node.is_a?(Prism::SuperNode) && node.arguments&.arguments&.any? { !literal?(_1) && !literal_list?(_1) }
            (@supers[[path, node.location.start_line]] ||= []) << count(node.arguments)
          end
          (@blocks[[path, node.location.start_line, "super"]] ||= []) << [!node.block.nil?, nil]
          @spread << [path, node.location.start_line, "super"]
        end
      end
    end

    # Whether each `**` of a call spreads a hash of literals written there,
    # which the checker reads as the keywords they are. Of any other hash its
    # type names no key, and the keys choose the overload.
    #: (Prism::ArgumentsNode?) -> bool
    def spelled?(arguments)
      given = arguments ? arguments.arguments : [] #: Array[Prism::Node]
      pairs = given.flat_map { _1.is_a?(Prism::KeywordHashNode) ? _1.elements : [] } #: Array[Prism::Node]
      pairs.all? do |spread|
        next true unless spread.is_a?(Prism::AssocSplatNode)

        hash = spread.value
        hash.is_a?(Prism::HashNode) && hash.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && literal?(pair.value) }
      end
    end

    #: (Prism::Node) -> bool
    def literal_list?(node)
      node.is_a?(Prism::ArrayNode) && !node.elements.empty? &&
        node.elements.all? { literal?(_1) && _1.class == node.elements.first.class }
    end

    #: (Prism::Node) -> bool
    def literal?(node)
      case node
      when Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode, Prism::StringNode then true
      else false
      end
    end
  end
end
