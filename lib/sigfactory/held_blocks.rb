# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"
require "set"
require_relative "closed_world"
require_relative "literal"

module Sigfactory
  # What a block that code keeps and runs later by `call` can do to the object
  # around it: the instance variables that some block of the texts writes, and
  # the methods that one calls on self. A block runs on the self it was written
  # with, so `fetcher.call(page)` on a local writes no variable that no block
  # writes. A block straight in the body of a class has the class as self, and
  # what runs it on an object, as a callback does, is a library and no `call`.
  # A method object runs the method whose name it was asked for.
  #
  # A block may know the object by another name than self, as in
  # `desk = self; -> { desk.clear }`, so a call in one counts whatever it is on.
  # An object of the app's that answers `call` may keep the object too, so the
  # body of a `def call` counts as a block does, and so do the defs of each name
  # that either calls. Where a class hands its self on
  # as a value, what gets it may hold it anywhere, and any call may write.
  # Pure: it knows Prism and nothing of the checker, Rails, or files.
  class HeldBlocks
    # @rbs @texts: Array[String]
    # @rbs @written: Set[Symbol]
    # @rbs @called: Set[Symbol]
    # @rbs @open: bool
    # @rbs @handed: Set[String]
    # @rbs @loose: bool
    # @rbs @runs: Hash[Symbol, Set[Symbol]]
    # @rbs @opens: Set[Symbol]
    # @rbs @reached: Set[Symbol]?

    # The calls that hand their receiver to their block.
    PASSING = %i[tap then yield_self].to_set.freeze #: Set[Symbol]

    # @rbs texts: Array[String]
    #: (Array[String]) -> void
    def initialize(texts)
      @texts = texts
      @written = Set.new
      @called = Set.new
      @open = false
      @handed = Set.new
      @loose = false
      @runs = {}
      @opens = Set.new
    end

    # Whether a block may write the variable of an object. classes holds the
    # last part of the name of each class whose lines run on it, and the caller
    # says whether a call of a method on it can. A module that hands self on
    # counts on every class.
    # @rbs name: Symbol
    # @rbs classes: Array[String]
    #: (Symbol, ?classes: Array[String]) { (Symbol) -> bool } -> bool
    def write?(name, classes: [])
      read
      names = reached
      @open || @loose || classes.any? { @handed.include?(_1) } || @written.include?(name) || names.any? { yield _1 }
    end

    private

    # The names that a held block's run may call: the ones in it, and the ones
    # in each def of a name reached, whatever class it is of.
    #: () -> Set[Symbol]
    def reached
      @reached ||= begin
        found = @called.dup
        queue = found.to_a
        while (name = queue.pop)
          @open = true if @opens.include?(name)
          @runs[name]&.each { |each| queue << each if found.add?(each) }
        end
        found
      end
    end

    #: () -> void
    def read
      texts = @texts
      @texts = []
      texts.each do |text|
        result = Trees.of(text)
        # What does not parse is no Ruby, such as a shell script.
        next unless result.success?

        nodes = [[result.value, false, false, nil, nil]] #: Array[[Prism::Node, bool, bool, String?, Symbol?]]
        while (node, body, held, owner, inside = nodes.pop)
          inner = held
          case node
          # A def in a block writes on the object that it runs on, as any does.
          when Prism::DefNode
            body = true
            inner = true if node.name == :call
            inside = node.name
          when Prism::ClassNode then owner = node.name.to_s
          when Prism::ModuleNode then owner = nil
          when Prism::SelfNode
            # self in the body of a class is the class.
            owner ? @handed << owner : @loose = true if body
          when Prism::BlockNode, Prism::LambdaNode
            inner = true if body
            body = true
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
               Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
            @written << node.name if held
          when Prism::SuperNode, Prism::ForwardingSuperNode then @open = true if held
          when Prism::CallNode
            call(node, held, inside)
            given = body && node.block && PASSING.include?(node.name) && own?(node)
            owner ? @handed << owner : @loose = true if given
          when Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
            names = held ? @called : runs(inside)
            names.merge(node.is_a?(Prism::CallTargetNode) ? [node.name] : [node.read_name, node.write_name])
          end
          shown = Prism::SelfNode === (on = receiver(node)) ? on : nil
          node.compact_child_nodes.each { nodes << [_1, body, inner, owner, inside] unless _1.equal?(shown) }
        end
      end
    end

    # What the node calls a method on, or defines one on: self there goes to
    # no one.
    #: (Prism::Node) -> Prism::Node?
    def receiver(node)
      case node
      when Prism::CallNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallTargetNode,
           Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode, Prism::DefNode then node.receiver
      when Prism::SingletonClassNode then node.expression
      end
    end

    #: (Prism::CallNode) -> bool
    def own?(node) = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

    # The calls of the defs of a name. A line in no def runs when its file is
    # loaded, and no held block runs it.
    #: (Symbol?) -> Set[Symbol]
    def runs(inside) = inside ? @runs[inside] ||= Set.new : Set.new

    # @rbs node: Prism::CallNode
    # @rbs held: bool
    # @rbs inside: Symbol? -- the def around it
    #: (Prism::CallNode, bool, Symbol?) -> void
    def call(node, held, inside)
      objects = ClosedWorld::METHOD_OBJECTS.include?(node.name)
      # self in another def is another object, or one whose class Guarded asks.
      far = !held && own?(node)
      held ||= objects
      names = held ? @called : runs(inside)
      open = -> { held ? @open = true : inside && @opens << inside }

      if objects || ClosedWorld::SENDS.include?(node.name)
        first = node.arguments&.arguments&.first
        if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) then names << Literal.symbol(first.unescaped)
        elsif first || !objects then open.call
        end
      elsif ClosedWorld::STRING_EVALS.include?(node.name) && node.arguments then open.call
      elsif !far && (%i[instance_variable_set remove_instance_variable binding].include?(node.name) || node.block.is_a?(Prism::BlockArgumentNode) && ClosedWorld::BODIES.include?(node.name)) then open.call
      else names << node.name
      end
    end
  end
end
