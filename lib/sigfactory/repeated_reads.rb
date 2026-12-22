# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "changed_reads"
require_relative "next_values"

module Sigfactory
  # The defs that read a value again where it may not be the one that an
  # earlier read gave.
  #
  # The checker takes some readers to give the same value twice, so a test of
  # the first read narrows the second: a reader that a signature writes as an
  # attribute or marks pure, such as URI::Generic#host, and `[]` of a Hash or
  # an Array. It forgets that after a call on the same receiver, and not
  # after one that reaches the object by another way: another local that
  # holds it, or a method it was handed to. During body inference sigfactory
  # writes its own readers without the mark (Workspace#settle), and cannot do
  # so for the signatures of others. A result or a written value may stand on
  # such a read only where the text shows that nothing between the two can
  # change an object.
  #
  # ChangedReads asks for a change it can name, since a finding needs a
  # reason. Here what cannot be read counts as a change.
  #
  # Pure: the text, the checker's calls, and the names of the readers in, the
  # defs out, with the lines that carry a value out of them. It knows Prism
  # and nothing of the checker or files.
  module RepeatedReads
    # What the checkers take to be pure with no mark in a signature.
    KNOWN = Set["::Hash#[]", "::Array#[]"].freeze #: Set[String]

    # The classes whose methods change no object but their own, which holds
    # no other: a call of one is no change of what a reader gives.
    VALUES = Set["::String", "::Symbol", "::Integer", "::Float", "::NilClass", "::TrueClass", "::FalseClass"].freeze #: Set[String]

    # A def that reads a value again: why its result has no type, and the
    # lines that carry a value in it.
    Found = Data.define(
      :why, #: String
      :lines #: Set[Integer]
    )

    # The defs, by path and first line. calls are the checker's, and pure
    # names the readers as the checker names what a call reached.
    # @rbs texts: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs pure: Set[String]
    #: (Hash[String, String], Array[Parameters::Call], Set[String]) -> Hash[[String, Integer], Found]
    def self.of(texts, calls, pure)
      found = {} #: Hash[[String, Integer], Found]
      reading = calls.select { |call| call.reached.any? { pure.include?(_1) } }.to_set(&:path)
      return found if reading.empty?

      # A name that changes nothing elsewhere may do so where the texts
      # define a method under it.
      defined = defined(texts.values)
      raises = ChangedReads.own_raise?(texts.values)
      by_place = ChangedReads.places(calls)
      texts.each do |path, text|
        next unless reading.include?(path)

        code = Code.new(path, text, by_place, pure, Set.new, {}, ChangedReads::Effects.new({}, by_place, pure, Set.new, {}))
        code.found(defined, raises).each { |line, each| found[[path, line]] = each }
      end
      found
    end

    # What the rounds of a run withhold. A def without its type can take the
    # types away that showed its read, and get its own back in the next
    # round, and so on for ever: one that is withheld a second time stays so.
    class Rounds
      # @rbs @last: Hash[[String, Integer], Found]
      # @rbs @before: Set[[String, Integer]]
      # @rbs @kept: Hash[[String, Integer], Found]

      def initialize #: void
        @last = {}
        @before = Set.new
        @kept = {}
      end

      # @rbs found: Hash[[String, Integer], Found]
      #: (Hash[[String, Integer], Found]) -> Hash[[String, Integer], Found]
      def add(found)
        found.each { |place, each| @kept[place] ||= each if @before.include?(place) && !@last.key?(place) }
        @before.merge(found.keys)
        @last = found
        found.merge(@kept)
      end
    end

    # The names that the texts define a method under with a def.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Set[Symbol]
    def self.defined(texts)
      texts.each_with_object(Set.new) do |text, found|
        pending = [Prism.parse(text).value] #: Array[Prism::Node]
        while (node = pending.pop)
          found << node.name if node.is_a?(Prism::DefNode)
          pending.concat(node.compact_child_nodes)
        end
      end
    end

    # One file's defs.
    class Code < ChangedReads::Code
      # @rbs @defined: Set[Symbol]
      # @rbs @raises: bool

      # @rbs defined: Set[Symbol]
      # @rbs raises: bool -- whether a text gives a method the name raise
      #: (Set[Symbol], bool) -> Hash[Integer, Found]
      def found(defined, raises)
        @defined = defined
        @raises = raises
        found = {} #: Hash[Integer, Found]
        each_def(@root) do |definition|
          read = changed_read(definition) or next
          node, change = read
          lines = Set.new #: Set[Integer]
          NextValues.carriers(definition, definition, lines)
          why = "it reads `#{node.location.slice.lines.first.to_s.strip}` again at line #{node.location.start_line}, and #{describe(change)} on line #{change.location.start_line} may change it"
          found[definition.location.start_line] ||= Found.new(why:, lines:)
        end
        found
      end

      private

      # The first read of the def that an earlier one narrows for the
      # checker, with a node that may change an object between the two.
      # @rbs definition: Prism::DefNode
      #: (Prism::DefNode) -> [Prism::Node, Prism::Node]?
      def changed_read(definition)
        nodes = body_nodes(definition)
        reads = {} #: Hash[String, Array[Prism::Node]]
        nodes.each do |node|
          key = pure_read(node)
          (reads[key] ||= []) << node if key
        end
        reads.each do |key, same|
          same.each do |node|
            same.each do |earlier|
              next if earlier.equal?(node) || !before?(earlier, node, node)

              change = change_between(nodes, key, earlier, node)
              return [node, change] if change
            end
          end
        end
        nil
      end

      # A read that the checker may narrow by an earlier one, by what it
      # names: a call of one of the readers, or `a.x ||= y`, after which `a.x`
      # is not nil.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> String?
      def pure_read(node)
        case node
        when Prism::CallNode
          rows = calls_at(node)
          value(node) if rows.empty? || rows.any? { |row| row.reached.any? { @pure.include?(_1) } }
        when Prism::CallOrWriteNode then named(node.receiver, node.read_name, [])
        when Prism::IndexOrWriteNode then node.block ? nil : named(node.receiver, :[], node.arguments&.arguments || [])
        end
      end

      # A node whose value the checker takes to stand, by its shape: a name,
      # a literal of such, or a call with no block on such; nil for another.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def value(node)
        case node
        when nil, Prism::SelfNode then "self"
        when Prism::LocalVariableReadNode then "lvar:#{node.name}"
        when Prism::InstanceVariableReadNode then "ivar:#{node.name}"
        when Prism::ItLocalVariableReadNode then "lvar:it"
        when Prism::ConstantReadNode, Prism::ConstantPathNode then "const:#{node.slice.delete_prefix("::")}"
        when Prism::StringNode, Prism::SymbolNode then node.unescaped.inspect
        when Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode then node.slice
        when Prism::CallNode then node.block ? nil : named(node.receiver, node.name, node.arguments&.arguments || [])
        when Prism::ParenthesesNode, Prism::StatementsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode,
             Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode
          parts = node.compact_child_nodes.map { value(_1) }
          return parts.first if parts.one? && [Prism::ParenthesesNode, Prism::StatementsNode].include?(node.class)

          "#{node.type}( #{parts.join(" ")} )" if parts.all?
        end
      end

      # @rbs receiver: Prism::Node?
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::Node?, Symbol, Array[Prism::Node]) -> String?
      def named(receiver, name, arguments)
        parts = [value(receiver), *arguments.map { value(_1) }]
        "#{name}( #{parts.join(" ")} )" if parts.all?
      end

      # A body that may run again, or later, may follow any node of the def but
      # one that runs once, before the earlier read.
      # @rbs nodes: Array[Prism::Node]
      # @rbs key: String
      # @rbs earlier: Prism::Node
      # @rbs read: Prism::Node
      #: (Array[Prism::Node], String, Prism::Node, Prism::Node) -> Prism::Node?
      def change_between(nodes, key, earlier, read)
        retried = nodes.any?(Prism::RetryNode)
        again = loop_around(read, earlier) || retried
        first = retried ? nil : bodies(earlier)
        nodes.find do |node|
          next holds_between?(node, earlier, read) && may_change?(node, key) && !left?(node, read) if inside?(read, node) || inside?(earlier, node)
          next false unless may_change?(node, key)

          next !(first && before?(node, earlier, read) && first.none? { inside?(node, _1) }) if again

          before?(earlier, node, read) && before?(node, read, read) && !other_branch?(node, read) && !left?(node, read)
        end
      end

      # Whether a node that holds one of the reads, or both, runs between
      # them. A call runs after its receiver and its arguments and before its
      # block, so it comes after a test in the ones, as in `clear(uri, uri.host
      # || (return "x"))`, and before a read in the other. An earlier read with
      # no condition around it in the node tests nothing.
      # @rbs node: Prism::Node
      # @rbs earlier: Prism::Node
      # @rbs read: Prism::Node
      #: (Prism::Node, Prism::Node, Prism::Node) -> bool
      def holds_between?(node, earlier, read)
        block = node.is_a?(Prism::CallNode) || node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) ? node.block : nil
        block = nil unless block.is_a?(Prism::BlockNode)
        return false if inside?(read, node) && !(block && inside?(read, block))
        return before?(earlier, node, read) unless inside?(earlier, node)
        return false if block && inside?(earlier, block) && inside?(read, block)

        current = earlier #: Prism::Node?
        while (current = current && @parents[current]) && !current.equal?(node)
          return true if CONDITIONS.include?(current.class)
        end
        false
      end

      # What runs a part of itself by what another part gives.
      CONDITIONS = [Prism::IfNode, Prism::UnlessNode, Prism::AndNode, Prism::OrNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode].freeze #: Array[singleton(Prism::Node)]

      # The loops, blocks, and lambdas around a node.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node]
      def bodies(node)
        found = [] #: Array[Prism::Node]
        current = node #: Prism::Node?
        while (current = @parents[current]) && !current.is_a?(Prism::DefNode)
          found << current if [Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::BlockNode, Prism::LambdaNode].include?(current.class)
        end
        found
      end

      #: () -> bool
      def own_raise? = @raises

      # Whether the node may give the read another value: any call but one
      # that changes nothing, since the object may be reached from any.
      # @rbs node: Prism::Node
      # @rbs key: String
      #: (Prism::Node, String) -> bool
      def may_change?(node, key)
        case node
        when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::CallTargetNode, Prism::CallOperatorWriteNode,
             Prism::CallAndWriteNode, Prism::CallOrWriteNode, Prism::IndexTargetNode, Prism::IndexOperatorWriteNode,
             Prism::IndexAndWriteNode, Prism::IndexOrWriteNode then true
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode then key.split.include?("lvar:#{node.name}")
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode then key.split.include?("ivar:#{node.name}")
        when Prism::CallNode then !changes_nothing?(node)
        else false
        end
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def changes_nothing?(node)
        return false if node.block.is_a?(Prism::BlockArgumentNode) || @defined.include?(node.name)
        return true if ChangedReads::READ_ONLY.include?(node.name)

        reached = calls_at(node).flat_map(&:reached)
        !reached.empty? && reached.all? { @pure.include?(_1) || VALUES.include?(_1.split("#").first.to_s) }
      end
    end
  end
end
