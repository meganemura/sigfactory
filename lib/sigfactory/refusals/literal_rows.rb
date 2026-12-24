# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The names that a block takes apart a row by, where the text writes the
  # rows out:
  #
  #     [["book", 12], ["pen", 3]].each do |name, price|
  #       puts name.upcase, price.fdiv(100)
  #     end
  #
  # The checker gives each name one type for all that the rows hold, and nil
  # beside it for a row that is too short. `edits` writes behind the names
  # what each of them takes, by its place in the rows, as in
  # `name=[""].fetch(0);`, and the checker says what is left of its refusals
  # (LiteralShapes).
  #
  # The rows are lists in a list, or the pairs of a hash, each long enough for
  # every name. They stand in front of the call, or in a local that is written
  # once and that nothing else than such a block reads, so no row changes.
  #
  # It is pure: a node, the scope around it, and the methods the checker found
  # for a call in, the places of the text and what to write there out. It
  # knows Prism and nothing of Steep or files.
  module LiteralRows
    # The methods whose block takes a row as it is, and the ones that hand
    # another value beside it. FilteredLists reads the test in the block of a
    # `select`, a `reject`, or a `find` as it is written, so none of them is here.
    ROWS = %i[each map flat_map filter_map each_entry to_h sum count any? all? none? partition sort_by min_by max_by group_by reverse_each].freeze #: Array[Symbol]
    BESIDE = %i[each_with_index each_with_object].freeze #: Array[Symbol]
    NAMES = [*ROWS, *BESIDE].freeze #: Array[Symbol]

    # Whose method the call has to be.
    OWNERS = /\A::(?:Array|Hash|Enumerable)#/ #: Regexp

    # What stands for a literal of a class, and the nodes that stand for
    # themselves.
    PLAIN = {
      Prism::StringNode => "\"\"", Prism::InterpolatedStringNode => "\"\"", Prism::IntegerNode => "0", Prism::FloatNode => "0.0", Prism::RegularExpressionNode => "//",
      Prism::InterpolatedRegularExpressionNode => "//"
    }.freeze #: Hash[Class, String]
    SELF = [
      Prism::SymbolNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::LocalVariableReadNode,
      Prism::InstanceVariableReadNode, Prism::RangeNode, Prism::CallNode
    ].freeze #: Array[Class]

    # What a text may not hold to stand in another place of the file.
    ONCE = [
      Prism::BlockNode, Prism::BlockArgumentNode, Prism::LambdaNode, Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableOperatorWriteNode,
      Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::MultiWriteNode, Prism::DefNode, Prism::XStringNode
    ].freeze #: Array[Class]

    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node -- the def, class, or file around the call
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Prism::Node) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(call, scope, &reached)
      return [] unless NAMES.include?(call.name) && call.arguments.nil? == (call.name != :each_with_object)

      taken = taken_apart(call) or return []
      closing, names = taken
      rows = rows(call.receiver, scope) or return []
      found = reached.call(call)
      return [] if found.empty? || !found.all?(OWNERS)

      text = names.each_with_index.map { |name, at| fills(name, rows.map { _1[at] }) }.join
      text.empty? ? [] : [FilteredLists.behind(closing, text)]
    end

    # The names that the block of the call takes a row apart by, with the end
    # of the block's own.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> [Prism::Location, Array[Prism::Node]]?
    def self.taken_apart(call)
      block = call.block
      given = block.parameters if block.is_a?(Prism::BlockNode)
      names = given.parameters if given.is_a?(Prism::BlockParametersNode)
      closing = given.closing_loc if given.is_a?(Prism::BlockParametersNode)
      return unless names && closing && !call.safe_navigation?

      own = names.requireds
      only = own.first
      return unless names.optionals.empty? && names.posts.empty? && names.keywords.empty? && names.block.nil?
      return [closing, only.lefts] if only.is_a?(Prism::MultiTargetNode) && only.rights.empty? && own.size == (BESIDE.include?(call.name) ? 2 : 1)

      [closing, own] if own.size > 1 && ROWS.include?(call.name)
    end
    private_class_method :taken_apart

    # What each row holds, where the text gives them all.
    # @rbs node: Prism::Node?
    # @rbs scope: Prism::Node
    #: (Prism::Node?, Prism::Node) -> Array[Array[Prism::Node]]?
    def self.rows(node, scope)
      case node
      when Prism::ParenthesesNode
        body = node.body
        rows(body.body.first, scope) if body.is_a?(Prism::StatementsNode) && body.body.one?
      when Prism::CallNode then rows(node.receiver, scope) if node.name == :freeze && node.arguments.nil? && node.block.nil?
      when Prism::ArrayNode
        rows = node.elements.map { _1.elements if _1.is_a?(Prism::ArrayNode) && _1.elements.none?(Prism::SplatNode) }
        rows.compact if !rows.empty? && rows.all?
      when Prism::HashNode
        rows = node.elements.map { [_1.key, _1.value] if _1.is_a?(Prism::AssocNode) && !_1.value.is_a?(Prism::ImplicitNode) }
        rows.compact if !rows.empty? && rows.all?
      when Prism::LocalVariableReadNode then held(node.name, scope)
      end
    end
    private_class_method :rows

    # The rows that a local holds which nothing changes.
    # @rbs name: Symbol
    # @rbs scope: Prism::Node
    #: (Symbol, Prism::Node) -> Array[Array[Prism::Node]]?
    def self.held(name, scope)
      writes = [] #: Array[Prism::Node]
      reads = 0
      blocks = 0
      waiting = scope.compact_child_nodes
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        writes << node if FilteredLists.gives?(node, name)
        reads += 1 if node.is_a?(Prism::LocalVariableReadNode) && node.name == name
        next unless node.is_a?(Prism::CallNode)

        receiver = node.receiver
        blocks += 1 if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == name && NAMES.include?(node.name) && taken_apart(node)
      end
      write = writes.first
      rows(write.value, scope) if writes.one? && write.is_a?(Prism::LocalVariableWriteNode) && reads == blocks && !write.value.is_a?(Prism::LocalVariableReadNode)
    end
    private_class_method :held

    # What gives a name the values of its place, or each name in it theirs.
    # @rbs name: Prism::Node
    # @rbs values: Array[Prism::Node?]
    #: (Prism::Node, Array[Prism::Node?]) -> String
    def self.fills(name, values)
      return "" if values.any?(&:nil?)

      case name
      when Prism::RequiredParameterNode
        texts = values.map { _1 && text(_1) }
        texts.all? ? "#{name.name}=[#{texts.uniq.join(",")}].fetch(0);" : ""
      when Prism::MultiTargetNode
        return "" unless name.rights.empty? && values.all? { _1.is_a?(Prism::ArrayNode) && _1.elements.none?(Prism::SplatNode) }

        name.lefts.each_with_index.map { |inner, at| fills(inner, values.map { _1.elements[at] if _1.is_a?(Prism::ArrayNode) }) }.join
      else ""
      end
    end
    private_class_method :fills

    # A text with the type of the value, nil where there is none for sure.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.text(node)
      plain = PLAIN[node.class]
      return plain if plain

      if node.is_a?(Prism::ArrayNode)
        inner = node.elements.map { text(_1) }
        return inner.all? ? "[#{inner.join(",")}]" : nil
      end
      node.slice if SELF.include?(node.class) && !node.slice.include?("\n") && !once?(node)
    end
    private_class_method :text

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.once?(node) = ONCE.include?(node.class) || node.compact_child_nodes.any? { once?(_1) }
    private_class_method :once?
  end
end
