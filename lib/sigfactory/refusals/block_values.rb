# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../checker/implements"
require_relative "../doubts/local_notes"
require_relative "../trees"

module Sigfactory
  # A local that starts as nil and that one block gives its value:
  #
  #     order = nil
  #     assert_difference -> { Order.count } do
  #       order = customer.orders.create!(total: 3)
  #     end
  #     order.reload
  #
  # The checker reads the last line for nil alone, since it does not know
  # whether a block runs. `written` gives the text with a note that names both
  # values of the local, and `reads?` the refusals that stand on a read which
  # comes behind the block: there the local holds what the block gave, or nil
  # where the block never ran. A read in front of the block, or in it ahead of
  # the write, is of nil, and the checker's own word on it stays.
  #
  # The local has two writes, `order = nil` and the one in the block. With any
  # other, the lines alone do not say which came last. A lambda, a proc, and
  # the body of a class or a def run when something calls them, so a write in
  # one shows nothing.
  #
  # It is pure: a text, the diagnostics, and what the checker said of each
  # write of a local in. It knows Prism and nothing of Steep or files.
  class BlockValues
    # The calls that keep their block, or run it on a class.
    KEEP = %i[lambda proc new define define_method define_singleton_method].freeze #: Array[Symbol]

    # The nodes that may give a local a value.
    WRITES = [
      Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
    ].freeze #: Array[Class]

    # A def or a block with a local of its own that has such writes: the note
    # on it, and its reads behind the block.
    Note = Data.define(
      :line, #: Integer
      :name, #: String
      :type, #: String
      :reads #: Array[Prism::Node]
    )

    # A read or a write of a local, with the blocks around it, from the def or
    # the block that the local is of.
    Use = Data.define(
      :node, #: Prism::Node
      :blocks #: Array[Prism::Node]
    )

    # @rbs @text: String
    # @rbs @types: Hash[[Integer, Integer], String]
    # @rbs @notes: Array[Note]
    # @rbs @places: Set[[Integer, Integer]]

    # types gives the type of each write of a local, by its line and column.
    # @rbs text: String
    # @rbs types: Hash[[Integer, Integer], String]
    #: (String, Hash[[Integer, Integer], String]) -> void
    def initialize(text, types)
      @text = text
      @types = types
      result = Trees.parse(text)
      @notes = result.success? && !text.match?(/@type\s+var\b/) ? notes(result.value) : []
      @places = places(result.value, @notes.flat_map(&:reads).to_set { _1.location.start_offset })
    end

    # The text with its notes, or nil where there is none to give. No line
    # and no column moves.
    #: () -> String?
    def written
      Implements.locals(@text, @notes.to_h { [_1.line, [_1.name, _1.type]] }) if @notes.any?
    end

    # Whether the refusal is of a call on such a read, or of an operator that
    # is given one.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def reads?(diagnostic) = @places.include?([diagnostic.line, diagnostic.column])

    private

    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[Note]
    def notes(program)
      lines = @text.lines
      free = {} #: Hash[Prism::Node, Array[Integer]]
      found = [] #: Array[Note]
      each(program) do |scope|
        next unless scope.is_a?(Prism::BlockNode) || (scope.is_a?(Prism::DefNode) && scope.end_keyword_loc)

        body = scope.body or next
        scope.locals.each do |name|
          next unless LocalNotes::NAME.match?(name.to_s) && !given?(scope.parameters, name)

          uses = uses(body, name)
          type, reads = settle(body, uses)
          next if type.nil? || reads.empty?

          line = (free[scope] ||= LocalNotes.open_lines(scope, lines) - found.map(&:line)).shift or next
          found << Note.new(line:, name: name.to_s, type:, reads:)
        end
      end
      found
    end

    # The type of the local and its reads behind the block, where its writes
    # are the two.
    # @rbs body: Prism::Node
    # @rbs uses: Array[Use]
    #: (Prism::Node, Array[Use]) -> [String?, Array[Prism::Node]]
    def settle(body, uses)
      writes, reads = uses.partition { WRITES.include?(_1.node.class) }
      first, second, *more = writes
      return [nil, []] unless first && second && more.empty? && body.is_a?(Prism::StatementsNode) && body.body.any? { _1.equal?(first.node) }

      start = first.node
      write = second.node
      block = second.blocks.last
      return [nil, []] unless start.is_a?(Prism::LocalVariableWriteNode) && start.value.is_a?(Prism::NilNode) && write.is_a?(Prism::LocalVariableWriteNode) && block
      return [nil, []] unless second.blocks.all?(Prism::BlockNode)

      type = @types.fetch([write.location.start_line, write.location.start_character_column], "untyped")
      return [nil, []] if %w[nil bot].include?(type)

      [type == "untyped" ? type : "(#{type}) | nil", reads.filter_map { _1.node if _1.node.location.start_offset >= block.location.end_offset && _1.blocks.all?(Prism::BlockNode) }]
    end

    # Every read and write of the local in the code, in the order of the text.
    # A block that has a parameter or a local of the name has another one.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs blocks: Array[Prism::Node]
    #: (Prism::Node, Symbol, ?Array[Prism::Node]) -> Array[Use]
    def uses(node, name, blocks = [])
      case node
      when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then return []
      when Prism::BlockNode, Prism::LambdaNode
        return [] if node.locals.include?(name)

        blocks += [node]
      when Prism::CallNode
        # What keeps its block counts as a lambda does.
        block = node.block
        return [node.receiver, node.arguments].compact.flat_map { uses(_1, name, blocks) } + uses(block, name, blocks + [node]) if block.is_a?(Prism::BlockNode) && KEEP.include?(node.name)
      end

      own = named(node) == name ? [Use.new(node:, blocks:)] : [] #: Array[Use]
      own + node.compact_child_nodes.flat_map { uses(_1, name, blocks) }
    end

    # The local that the node reads or writes.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def named(node)
      case node
      when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::LocalVariableTargetNode then node.name
      end
    end

    # Whether the parameters give the local its first value.
    # @rbs parameters: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def given?(parameters, name)
      return false unless parameters

      found = false
      each(parameters) do |node|
        case node
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::RestParameterNode,
             Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode then found ||= node.name == name
        end
      end
      found
    end

    # Where the checker reports a call on one of the reads, or an operator with
    # one as its argument.
    # @rbs program: Prism::Node
    # @rbs reads: Set[Integer]
    #: (Prism::Node, Set[Integer]) -> Set[[Integer, Integer]]
    def places(program, reads)
      found = Set.new #: Set[[Integer, Integer]]
      return found if reads.empty?

      each(program) do |node|
        next unless node.is_a?(Prism::CallNode)

        read = ->(one) { one.is_a?(Prism::LocalVariableReadNode) && reads.include?(one.location.start_offset) } #: ^(Prism::Node?) -> bool
        given = node.arguments&.arguments || []
        at = node.message_loc if read.call(node.receiver)
        at ||= node.location if given.one? && read.call(given.first)
        found << [at.start_line, at.start_character_column] if at
      end
      found
    end

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
