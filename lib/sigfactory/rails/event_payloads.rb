# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../outline"

module Sigfactory
  # Says whether a text may get the transaction that an event of Active
  # Record's holds, as `payload[:transaction]` in a block that subscribes to
  # `sql.active_record`. A block that only reads other keys of the payload,
  # written out, or asks the event for its name or its times, gets none.
  #
  # Pure: the nodes of a text in, an answer out. It lists the uses that give
  # no transaction, so any other use counts. It knows Prism alone.
  module EventPayloads
    SUBSCRIBERS = %i[attach_to monotonic_subscribe subscribe subscribed].freeze #: Array[Symbol]
    # What an event answers that holds nothing of the payload.
    PLAIN = %i[allocations cpu_time duration end gc_time idle_time name time transaction_id].freeze #: Array[Symbol]
    READS = %i[[] dig fetch key? has_key?].freeze #: Array[Symbol]

    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.transaction?(nodes)
      parents = {} #: Hash[Prism::Node, Prism::Node]
      parents.compare_by_identity
      nodes.each { |node| node.compact_child_nodes.each { parents[_1] = node } }
      nodes.any? do |node|
        next false unless node.is_a?(Prism::CallNode) && SUBSCRIBERS.include?(node.name)

        given = node.arguments&.arguments || []
        # `subscribed(handler, name) { ... }` has them the other way round.
        place = node.name == :subscribed ? 1 : 0
        splat = given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        next false unless splat || given.size <= place || event?(given.fetch(place))
        next true if splat || node.name == :attach_to

        handlers = given.each_with_index.filter_map { |each, index| each unless index == place || each.is_a?(Prism::KeywordHashNode) } #: Array[Prism::Node]
        block = node.block
        handlers << block if block && place.zero?
        handlers.any? { |each| (taken = handler(each, nodes)).nil? || keeps?(taken, parents) }
      end || nodes.any? { |node| (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && SUBSCRIBERS.include?(node.unescaped.to_sym) }
    end

    # Whether an argument may name an event of Active Record's: it does
    # unless the text writes out another library's.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.event?(node)
      name = Outline.spelled(node)
      name.nil? || name.include?("active_record")
    end

    # The block or the lambda that an event is handed to, nil where the text
    # does not show it.
    # @rbs node: Prism::Node
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> (Prism::BlockNode | Prism::LambdaNode)?
    def self.handler(node, nodes)
      case node
      when Prism::BlockNode, Prism::LambdaNode then node
      when Prism::BlockArgumentNode then nil
      when Prism::LocalVariableReadNode
        writes = nodes.select { |each| KeptObjects.written(each) == node.name }
        write = writes.first
        value = write.value if writes.one? && write.is_a?(Prism::LocalVariableWriteNode)
        value.is_a?(Prism::LambdaNode) ? value : nil
      end
    end

    # Whether a block hands on what it is given of the event, or reads the
    # transaction of it.
    # @rbs block: Prism::BlockNode | Prism::LambdaNode
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    #: (Prism::BlockNode | Prism::LambdaNode, Hash[Prism::Node, Prism::Node]) -> bool
    def self.keeps?(block, parents)
      nodes = EveryValue.nodes(block)
      names = nodes.filter_map { KeptObjects.written(_1) unless _1.is_a?(Prism::LocalVariableWriteNode) }
      nodes.any? do |node|
        next true if node.is_a?(Prism::ItLocalVariableReadNode) || node.is_a?(Prism::ForwardingArgumentsNode)
        next false unless node.is_a?(Prism::LocalVariableReadNode) && (names.include?(node.name) || node.name.match?(/\A_\d\z/))

        above = parents[node]
        !(above.is_a?(Prism::CallNode) && above.receiver.equal?(node) && reads?(above, parents))
      end
    end

    # Whether a call on the event or its payload gives nothing of the
    # transaction.
    # @rbs call: Prism::CallNode
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    #: (Prism::CallNode, Hash[Prism::Node, Prism::Node]) -> bool
    def self.reads?(call, parents)
      return true if PLAIN.include?(call.name)

      if call.name == :payload
        above = parents[call]
        return above.is_a?(Prism::CallNode) && above.receiver.equal?(call) && above.name != :payload && reads?(above, parents)
      end
      key = call.arguments&.arguments&.first
      READS.include?(call.name) && !key.nil? && !Outline.spelled(key).nil? && Outline.spelled(key) != "transaction"
    end
  end
end
