# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"

module Sigfactory
  # The refusals that take a value for nil where the lines above say it is
  # none. Two of the checker's readings give one:
  #
  #     tags = nil
  #     names.each do |name|
  #       tags ||= Tag.none
  #       tags.or!(Tag.where(name: name))
  #     end
  #
  # The checker keeps a local at the type of its first write when a block
  # writes it again, so it says that `tags` is nil in the block. And it knows
  # no line that sets `$?`:
  #
  #     Process.wait(pid)
  #     raise "it failed" unless $?.success?
  #
  # Such a refusal is no finding where the read comes after a line that
  # settles the value, on every way to it. The lines are read outward from the
  # read: the statements in front of it, then the ones in front of the block
  # or condition it is in, up to the def. The first line that may write the
  # local in another way, in a branch or in a block, ends the search, and the
  # finding stays. So does it where a second line writes nil, since that one
  # may run in between.
  #
  # What the later write gives is not known here, and nothing is said of it:
  # the refusal named nil, and that is what the value no longer is.
  #
  # It is pure: a text and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class SettledLocals
    NIL = /\A(?:Type `nil` does not have method|Cannot pass a value of type `nil` as an argument)/ #: Regexp
    STATUS = /\AType `\(::Process::Status \| nil\)` does not have method/ #: Regexp

    # The statements that hold only where their argument is not nil.
    ASSERTS = %i[refute_nil assert_not_nil assert].freeze #: Array[Symbol]

    # What runs a process to its end and sets `$?`, or raises.
    RUNS = %i[system `].freeze #: Array[Symbol]
    WAITS = %i[wait wait2 waitpid waitpid2].freeze #: Array[Symbol]

    # A text that may answer one of them in Ruby's place.
    ANSWERED = /\bdef\s+(?:self\.)?(?:system|`|wait2?|waitpid2?)(?![\w?!=])/ #: Regexp

    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::ProgramNode]

    # @rbs &text: (String) -> String?
    #: () { (String) -> String? } -> void
    def initialize(&text)
      @text = text
      @trees = {}
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def settled?(diagnostic)
      return false unless NIL.match?(diagnostic.message) || STATUS.match?(diagnostic.message)

      text = @text.call(diagnostic.path) or return false
      program = @trees[diagnostic.path] ||= Prism.parse(text).value
      way = way(program, diagnostic) or return false

      read = way.last
      case read
      when Prism::LocalVariableReadNode
        NIL.match?(diagnostic.message) && once?(way, read.name) && above?(way) { said(_1, read.name) }
      when Prism::GlobalVariableReadNode
        STATUS.match?(diagnostic.message) && read.name == :$? && !ANSWERED.match?(text) && above?(way) { ran(_1) }
      else false
      end
    end

    private

    # The nodes from the file down to the value that the diagnostic refuses:
    # the receiver of the call whose name it points at, or the argument.
    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> Array[Prism::Node]?
    def way(node, diagnostic)
      if node.is_a?(Prism::CallNode) && (receiver = node.receiver) && at?(node.message_loc, diagnostic)
        return [node, receiver]
      elsif node.is_a?(Prism::LocalVariableReadNode) && at?(node.location, diagnostic)
        return [node]
      end
      node.compact_child_nodes.each do |child|
        found = way(child, diagnostic)
        return [node, *found] if found
      end
      nil
    end

    # @rbs place: Prism::Location?
    # @rbs diagnostic: Diagnostic
    #: (Prism::Location?, Diagnostic) -> bool
    def at?(place, diagnostic)
      !place.nil? && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end

    # Whether the def, or the file outside every def, writes nil to the local
    # in one place alone.
    # @rbs way: Array[Prism::Node]
    # @rbs name: Symbol
    #: (Array[Prism::Node], Symbol) -> bool
    def once?(way, name)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first or return false
      nils = 0
      each(around) { nils += 1 if (_1.is_a?(Prism::LocalVariableWriteNode) || _1.is_a?(Prism::LocalVariableAndWriteNode)) && _1.name == name && _1.value.is_a?(Prism::NilNode) }
      nils == 1
    end

    # Whether a line above the read settles the value: the nearest one that
    # says anything of it. The block says of a node true where the value is
    # not nil after it, false where that is not known, and nil where the node
    # does not touch it.
    # @rbs way: Array[Prism::Node]
    # @rbs &block: (Prism::Node) -> bool?
    #: (Array[Prism::Node]) { (Prism::Node) -> bool? } -> bool
    def above?(way, &block)
      way.each_cons(2).reverse_each do |around, child|
        return false if around.nil? || child.nil? || around.is_a?(Prism::DefNode) || around.is_a?(Prism::RescueNode) || around.is_a?(Prism::EnsureNode)
        return true if guarded?(around, child, way.last)

        before = around.compact_child_nodes.take_while { !_1.equal?(child) }
        before.reverse_each do |node|
          word = around.is_a?(Prism::StatementsNode) ? yield(node) : (false if touched?(node, &block))
          return word unless word.nil?
        end
      end
      false
    end

    # Whether the child runs only where a local holds a value: `tags` alone,
    # or among what `&&` joins, as the condition or in front of it.
    # @rbs around: Prism::Node
    # @rbs child: Prism::Node
    # @rbs read: Prism::Node?
    #: (Prism::Node, Prism::Node, Prism::Node?) -> bool
    def guarded?(around, child, read)
      return false unless read.is_a?(Prism::LocalVariableReadNode)

      case around
      when Prism::IfNode then child.equal?(around.statements) && holds?(around.predicate, read.name)
      when Prism::AndNode then child.equal?(around.right) && holds?(around.left, read.name)
      else false
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def holds?(node, name)
      case node
      when Prism::LocalVariableReadNode then node.name == name
      when Prism::AndNode then holds?(node.left, name) || holds?(node.right, name)
      else false
      end
    end

    # What the block says of a node that is no statement above the read: a
    # part of the same statement, which may run or not.
    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> bool?
    #: (Prism::Node) { (Prism::Node) -> bool? } -> bool
    def touched?(node, &block)
      each(node) { |one| return true unless yield(one).nil? }
      false
    end

    # What a statement says of a local.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool?
    def said(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode
        return !node.value.is_a?(Prism::NilNode) if node.name == name
      when Prism::CallNode
        given = node.arguments&.arguments&.first
        return true if ASSERTS.include?(node.name) && node.receiver.nil? && given.is_a?(Prism::LocalVariableReadNode) && given.name == name
      end
      written = false
      each(node) { written = true if writes?(_1, name) }
      false if written
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def writes?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        node.name == name
      else false
      end
    end

    # Whether a statement ran a process: nil where it did not, since `$?`
    # keeps its value.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool?
    def ran(node)
      case node
      when Prism::XStringNode, Prism::InterpolatedXStringNode then true
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then ran(node.value)
      when Prism::CallNode
        receiver = node.receiver
        waits = receiver.is_a?(Prism::ConstantReadNode) && receiver.name == :Process && WAITS.include?(node.name)
        # `Process.wait(pid, Process::WNOHANG)` may come back with no process.
        true if (receiver.nil? && RUNS.include?(node.name)) || (waits && (node.arguments&.arguments || []).size <= 1)
      end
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
