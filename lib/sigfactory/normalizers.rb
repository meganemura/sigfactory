# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # What the block of `normalizes :email, with: -> { it.strip }` gives for a
  # String. Rails casts what is assigned to the column, hands it to the block,
  # and keeps what that gives, of any class: with `-> { it.to_sym }` the column
  # reads as a Symbol until the record is read again. So a column of text keeps
  # its type only where the block is a chain of calls on its parameter that
  # each give a String for a String.
  #
  # Knows Prism and nothing of Rails or files: a text and the line the block
  # starts on in, the answer out. The caller asks whether the methods of the
  # chain are Ruby's and Active Support's own while the app boots, and replaced
  # says which columns a text of the app takes that from later. Reflect loads
  # this file inside the app, so the classes that replaced reads, Redefined and
  # ClosedWorld, come from its caller.
  module Normalizers
    # The methods of a String, or of Active Support on it, that give a String
    # whatever they are given.
    TEXT = %i[
      strip lstrip rstrip squish downcase upcase capitalize swapcase titleize titlecase humanize dasherize underscore camelize parameterize truncate
      delete delete_prefix delete_suffix squeeze tr tr_s chomp chop first last remove unicode_normalize scrub reverse ljust rjust center to_s to_str dup itself
    ].freeze #: Array[Symbol]

    # Those that give an Enumerator with a pattern alone.
    REPLACES = %i[gsub sub].freeze #: Array[Symbol]

    # What the block gives: whether nil is among it, and the methods it calls.
    Reading = Data.define(
      :nilable, #: bool
      :calls #: Array[Symbol]
    )

    # The nodes that end a block with another value than its last one, or that
    # run the block of the method around it.
    LEAVES = [Prism::ReturnNode, Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode, Prism::YieldNode].freeze #: Array[singleton(Prism::Node)]

    # What a String's methods come from.
    LINE = %w[String Comparable Object Kernel BasicObject].freeze #: Array[String]

    # What the block that starts on the line gives, nil where the text does not
    # show a String. The block is what a `normalizes` written there is handed,
    # and nothing else on the line may be the one that runs.
    # @rbs text: String
    # @rbs line: Integer
    # @rbs handed_nil: bool -- the block is run for nil too
    #: (String, Integer, handed_nil: bool) -> Reading?
    def self.read(text, line, handed_nil:)
      result = Trees.parse(text)
      # A refinement gives the methods of the chain other bodies, and code in a
      # string may say that it stands on a line of this file.
      return nil if !result.success? || calls(result.value, :using).any? || text.include?("__LINE__")
      return nil unless blocks(result.value, line).one?

      found = calls(result.value, :normalizes).filter_map { handed(_1) }.select { _1.location.start_line == line }
      reading(found.fetch(0), handed_nil) if found.one?
    end

    # The calls of `normalizes`, by path and offset, whose chain has a method
    # that some text of the app gives a String another body of.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Array[Redefined::Definition]) -> Set[[String, Integer]]
    def self.replaced(texts, definitions)
      asked = texts.select { |_, text| text.include?("normalizes") }
      return Set.new if asked.empty?

      on_text = definitions.select { |each| (owners = each.owners) ? owners.intersect?(LINE) : each.names }
      asked.flat_map do |path, text|
        calls(Trees.parse(text).value, :normalizes).filter_map do |call|
          names = (block = handed(call)) && reading(block, false)&.calls
          next unless names && on_text.any? { |each| each.names.nil? || names.any? { |name| ClosedWorld.gives?(each, name.to_s) } }

          place = [path, call.location.start_offset] #: [String, Integer]
          place
        end
      end.to_set
    end

    # The lambda that the call hands over as `with:`.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::LambdaNode?
    def self.handed(call)
      options = call.arguments&.arguments&.last
      return nil unless options.is_a?(Prism::KeywordHashNode)

      pairs = options.elements.select { |pair| pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped == "with" }
      value = pairs.first&.then { _1.value if _1.is_a?(Prism::AssocNode) }
      value if pairs.one? && value.is_a?(Prism::LambdaNode)
    end
    private_class_method :handed

    # @rbs block: Prism::LambdaNode
    # @rbs handed_nil: bool
    #: (Prism::LambdaNode, bool) -> Reading?
    def self.reading(block, handed_nil)
      statements = block.body
      return nil unless statements.is_a?(Prism::StatementsNode) && statements.body.one? && below(statements).none? { |node| LEAVES.any? { _1 === node } }

      chain(statements.body.fetch(0), parameter(block), handed_nil)
    end
    private_class_method :reading

    # @rbs tree: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::CallNode]
    def self.calls(tree, name) = below(tree).filter_map { _1 if _1.is_a?(Prism::CallNode) && _1.name == name }
    private_class_method :calls

    # The blocks that start on the line, but for the ones in another of them.
    # @rbs tree: Prism::Node
    # @rbs line: Integer
    #: (Prism::Node, Integer) -> Array[Prism::Node]
    def self.blocks(tree, line)
      found = [] #: Array[Prism::Node]
      pending = [tree] #: Array[Prism::Node]
      while (node = pending.pop)
        if (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && node.location.start_line == line
          found << node
        else
          pending.concat(node.compact_child_nodes)
        end
      end
      found
    end
    private_class_method :blocks

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.below(tree)
      found = [tree] #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
    end
    private_class_method :below

    # The name of the block's one parameter, `it` or `_1` where it has none.
    # @rbs body: Prism::LambdaNode
    #: (Prism::LambdaNode) -> Symbol?
    def self.parameter(body)
      case (parameters = body.parameters)
      when Prism::ItParametersNode then :it
      when Prism::NumberedParametersNode then parameters.maximum == 1 ? :_1 : nil
      when Prism::BlockParametersNode
        inner = parameters.parameters
        return nil unless inner && parameters.locals.empty? && inner.compact_child_nodes.one?

        first = inner.requireds.first
        first.name if first.is_a?(Prism::RequiredParameterNode)
      end
    end
    private_class_method :parameter

    # @rbs node: Prism::Node
    # @rbs name: Symbol?
    # @rbs nilable: bool -- the parameter may be nil
    #: (Prism::Node, Symbol?, bool) -> Reading?
    def self.chain(node, name, nilable)
      return nil unless name
      return Reading.new(nilable:, calls: []) if node.is_a?(Prism::ItLocalVariableReadNode) || (node.is_a?(Prism::LocalVariableReadNode) && node.name == name && node.depth.zero?)
      return nil unless node.is_a?(Prism::CallNode) && (receiver = node.receiver)

      inner = chain(receiver, name, nilable) or return nil
      calls = [*inner.calls, node.name]
      return Reading.new(nilable: true, calls:) if node.name == :presence
      return nil unless TEXT.include?(node.name) || (REPLACES.include?(node.name) && replacing?(node))

      # A call on nil raises, but for to_s, dup, and itself.
      Reading.new(nilable: inner.nilable && (node.safe_navigation? || %i[dup itself].include?(node.name)), calls:)
    end
    private_class_method :chain

    # Whether the text gives what a pattern is replaced with.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.replacing?(node)
      return true if node.block.is_a?(Prism::BlockNode)

      given = node.arguments&.arguments || []
      given.size == 2 && node.block.nil? && given.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
    end
    private_class_method :replacing?
  end
end
