# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text in, the defs that hold a block or a lambda that ends
  # early with a value out, with the lines of the calls and instance
  # variable writes in each. The checkers solve the type a block gives its
  # call from the value its body ends with, and read no `next` (nor a
  # `return` in a lambda): `[1].map { |x| next "s" if c; x }` reads as
  # `Array[Integer]` and holds `["s"]`, and a bare `next` gives nil just
  # the same. Results leaves such a def untyped, and Workspace leaves
  # untyped a value written to an instance variable or passed to a method
  # on one of those lines. It knows Prism and nothing of Steep, files, or
  # Rails.
  #
  # The check is on the text and wider than the value's flow: every value
  # of the def may be built from the block's, as `v = call { ... }; [v]`
  # carries it through a local, so the whole def counts, whatever method
  # the block is given to. A block whose method declares the block's type,
  # as select does, loses a type it could keep; the alternative, a note
  # that tells the checker the block is untyped, cannot be written inside
  # a block that opens and closes on one line without moving a column.
  module NextValues
    # The nodes whose body is a scope of its own: a `next` there is not the
    # def's around it, and neither are its calls and writes.
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    # The loops a `next` in their body goes on with: it gives no value.
    LOOPS = [Prism::WhileNode, Prism::UntilNode, Prism::ForNode].freeze #: Array[singleton(Prism::Node)]

    # The methods whose result reads nothing of the value their block
    # gives: each signature RBS ships for them returns the receiver, an
    # argument, or an enumerator, so a `next` in their block changes no
    # type. Active Record's batches return nil with a block, as the shipped
    # contract types them and as the method is untyped where it does not
    # stand. Rake runs a task's block and drops what it gives.
    # A method of the app may have a signature that passes the block
    # result through. Do not ignore exits that pack values into an Array.
    IGNORED = %i[each each_with_index each_with_object reverse_each each_pair each_key each_value each_char
                 select filter find_all reject find detect find_index any? all? none? one? count partition
                 take_while drop_while min_by max_by sort_by uniq select! filter! reject! delete_if keep_if
                 each_line each_byte each_slice each_cons times upto downto step tap
                 find_each find_in_batches in_batches task].to_set.freeze #: Set[Symbol]

    # The methods that drop the nil their block gives, as filter_map's
    # signature says (`U | nil | false` in, `Array[U]` out): a bare `next`
    # in their block changes no type, and a `next` with a value does.
    DROPS_NIL = %i[filter_map].to_set.freeze #: Set[Symbol]

    # The nodes that carry a value on to a call's argument, a block, or an instance
    # variable: what the checker reports a type for at the node's first line.
    CARRIERS = [Prism::CallNode, Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::InstanceVariableWriteNode,
                Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
                Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode].freeze #: Array[singleton(Prism::Node)]

    # What the text holds: the reason for each def, by its first line, and
    # the lines of the calls and writes in the defs and bodies that hold
    # such a block.
    Found = Data.define(
      :defs, #: Hash[Integer, String]
      :lines #: Set[Integer]
    )

    NONE = Found.new(defs: {}, lines: Set.new).freeze #: Found

    # @rbs text: String
    #: (String) -> Found
    def self.scan(text)
      return NONE unless text.include?("next") || text.include?("return")

      result = Trees.parse(text)
      return NONE unless result.success?

      exits = {} #: Hash[Integer, [Prism::Node, Integer]]
      walk(result.value, result.value, [], exits)
      return NONE if exits.empty?

      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      exits.each_value do |scope, line|
        if scope.is_a?(Prism::DefNode)
          defs[scope.location.start_line] ||=
            "a block or a lambda it holds can end early, by `next` or a lambda's `return`, at line #{line}, and the checker does not read the value that gives"
        end
        carriers(scope, scope, lines)
      end
      Found.new(defs: defs, lines: lines)
    end

    # Records each scope whose body holds an early exit of a block, keyed
    # by the scope's identity, with the exit's first line. targets is the
    # path, from the scope to the node, of what a `next` would leave: a
    # block, a block of an IGNORED or DROPS_NIL method, a lambda (a literal, or the
    # block of a bare `lambda` call), or a loop.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    # @rbs targets: Array[:block | :lambda | :loop | :ignored | :drops_nil]
    # @rbs exits: Hash[Integer, [Prism::Node, Integer]]
    #: (Prism::Node, Prism::Node, Array[:block | :lambda | :loop | :ignored | :drops_nil], Hash[Integer, [Prism::Node, Integer]]) -> void
    def self.walk(node, scope, targets, exits)
      case node
      when Prism::NextNode
        target = targets.last
        # A signature supplied by the app can pass the result through even
        # for these names. Ruby packs several values into a single Array.
        values = node.arguments&.arguments || []
        packed = values.size > 1 || values.any?(Prism::SplatNode)
        counts = target && target != :loop && (target != :ignored || packed) && !(target == :drops_nil && node.arguments.nil?)
        exits[scope.object_id] ||= [scope, node.location.start_line] if counts
      when Prism::ReturnNode
        # A return in a lambda, or in a block inside one, leaves the
        # lambda; elsewhere it leaves the def, whose returns the checker
        # reads.
        exits[scope.object_id] ||= [scope, node.location.start_line] if targets.include?(:lambda)
      end
      node.compact_child_nodes.each do |child|
        if SCOPES.any? { child.is_a?(_1) }
          walk(child, child, [], exits)
          next
        end

        kind = if child.is_a?(Prism::LambdaNode) || lambda_call?(node, child) then :lambda
               elsif child.is_a?(Prism::BlockNode) then block_kind(node)
               elsif LOOPS.any? { child.is_a?(_1) } then :loop
               end #: (:block | :lambda | :loop | :ignored | :drops_nil)?
        inner = kind ? [*targets, kind] : targets #: Array[:block | :lambda | :loop | :ignored | :drops_nil]
        walk(child, scope, inner, exits)
      end
    end

    # What a `next` in the block of parent's call leaves.
    # @rbs parent: Prism::Node
    #: (Prism::Node) -> (:block | :ignored | :drops_nil)
    def self.block_kind(parent)
      return :block unless parent.is_a?(Prism::CallNode)
      return :ignored if IGNORED.include?(parent.name)
      return :drops_nil if DROPS_NIL.include?(parent.name)

      :block
    end

    # Whether child is the block of a bare `lambda` call, which leaves as
    # a lambda literal does.
    # @rbs parent: Prism::Node
    # @rbs child: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def self.lambda_call?(parent, child)
      child.is_a?(Prism::BlockNode) && parent.is_a?(Prism::CallNode) && parent.receiver.nil? && parent.name == :lambda
    end

    # Adds the first line of each carrier in node, outside the scopes it
    # holds.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    # @rbs lines: Set[Integer]
    #: (Prism::Node, Prism::Node, Set[Integer]) -> void
    def self.carriers(node, scope, lines)
      lines << node.location.start_line if CARRIERS.any? { node.is_a?(_1) }
      node.compact_child_nodes.each do |child|
        next if !child.equal?(scope) && SCOPES.any? { child.is_a?(_1) }

        carriers(child, scope, lines)
      end
    end
  end
end
