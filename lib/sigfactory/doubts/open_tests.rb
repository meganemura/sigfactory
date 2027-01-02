# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Says where a note that a variable holds no nil would change what the
  # checker makes of a test of that variable.
  #
  # Guarded puts such a note on a def whose reads that need a value all have
  # one. A test may still find the nil, and with the note the checker takes
  # the nil's side of it for code that never runs: `@customer && label` loses
  # the nil, and after `x = 1 unless @customer` the local is what it was
  # before. So a type may stand on the note only where each test that may
  # find a nil loses nothing:
  #
  # - its answer is used as a value, as in `@customer.nil?`, which is no nil;
  # - or it is the predicate of an `if`, an `unless` or a ternary whose side
  #   for nil ends the way there (return, raise), or which ends the def, so
  #   nothing reads what that side left, or whose sides write no local and
  #   ask nothing.
  #
  # It lists these, and any other place of a test counts.
  #
  # It is pure: the body of a def, the places of the tests, and which sides
  # of its branches end the way in. It knows Prism and nothing of the
  # checkers, types, or files.
  class OpenTests
    # The questions that are true for nil.
    EMPTY = %i[nil? blank? !].to_set.freeze #: Set[Symbol]

    # The nodes that may change what the checker knows after them: a write
    # of a local, a question, or a way out.
    TELLING = [
      Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
      Prism::IfNode, Prism::UnlessNode, Prism::AndNode, Prism::OrNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode,
      Prism::BeginNode, Prism::RescueModifierNode, Prism::MatchPredicateNode, Prism::MatchRequiredNode, Prism::MatchWriteNode,
      Prism::ReturnNode, Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode
    ].freeze #: Array[singleton(Prism::Node)]

    # The ways out that go on in the same def.
    LEAVING = [Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[singleton(Prism::Node)]

    # The writes among them.
    WRITES = TELLING.take(5).freeze #: Array[singleton(Prism::Node)]

    # @rbs @above: Hash[Prism::Node, Prism::Node]
    # @rbs @body: Prism::Node
    # @rbs @ends: Hash[Integer, [bool, bool]]

    # Whether no test at the places may lose a nil to the note. ends holds,
    # for the place of each branch, whether the way ends in its first side
    # and in its other one.
    # @rbs body: Prism::Node
    # @rbs places: Set[Integer]
    # @rbs ends: Hash[Integer, [bool, bool]]
    #: (Prism::Node, Set[Integer], Hash[Integer, [bool, bool]]) -> bool
    def self.harmless?(body, places, ends)
      places.empty? || new(body, ends).harmless?(places)
    end

    #: (Prism::Node, Hash[Integer, [bool, bool]]) -> void
    def initialize(body, ends)
      @body = body
      @ends = ends
      above = {} #: Hash[Prism::Node, Prism::Node]
      @above = above.compare_by_identity
      waiting = [body]
      while (node = waiting.pop)
        node.compact_child_nodes.each do |child|
          @above[child] = node
          waiting << child
        end
      end
    end

    # @rbs places: Set[Integer]
    #: (Set[Integer]) -> bool
    def harmless?(places)
      tests = @above.keys.select { |node| places.include?(node.location.start_offset) && variable?(node) }
      tests.all? { test?(_1) }
    end

    private

    #: (Prism::Node) -> bool
    def variable?(node)
      node.is_a?(Prism::InstanceVariableReadNode) || node.is_a?(Prism::InstanceVariableOrWriteNode) || node.is_a?(Prism::InstanceVariableAndWriteNode)
    end

    #: (Prism::Node) -> bool
    def test?(node)
      return quiet?(node.value) if node.is_a?(Prism::InstanceVariableOrWriteNode) || node.is_a?(Prism::InstanceVariableAndWriteNode)

      read = node
      empty = false
      joined = false
      while (parent = @above[node])
        case parent
        when Prism::StatementsNode
          break unless parent.body.size == 1 && @above[parent].is_a?(Prism::ParenthesesNode)
        when Prism::ParenthesesNode then nil
        when Prism::CallNode
          break unless parent.receiver.equal?(node) && parent.block.nil?

          if parent.name == :! && !parent.safe_navigation? then empty = !empty
          elsif !node.equal?(read) || parent.safe_navigation? && !joined?(parent) then break
          else empty = EMPTY.include?(parent.name)
          end
        when Prism::AndNode, Prism::OrNode then joined = true
        when Prism::IfNode, Prism::UnlessNode
          return parent.predicate.equal?(node) ? branch?(parent, empty, joined) : !joined
        else break
        end
        node = parent
      end
      !joined && !loop?(@above[node])
    end

    # A loop goes on or ends by its test, which no side of it shows.
    #: (Prism::Node?) -> bool
    def loop?(node) = node.is_a?(Prism::WhileNode) || node.is_a?(Prism::UntilNode) || node.is_a?(Prism::WhenNode)

    # Whether the value of a node decides a branch or is one side of an
    # operator, through the parentheses and negations around it.
    #: (Prism::Node) -> bool
    def joined?(node)
      while (parent = @above[node])
        case parent
        when Prism::AndNode, Prism::OrNode then return true
        when Prism::ParenthesesNode then nil
        when Prism::StatementsNode then return false unless @above[parent].is_a?(Prism::ParenthesesNode)
        when Prism::CallNode then return false unless parent.name == :! && parent.receiver.equal?(node)
        when Prism::IfNode, Prism::UnlessNode then return parent.predicate.equal?(node)
        else return loop?(parent)
        end
        node = parent
      end
      false
    end

    # Whether a branch loses nothing when the checker drops its side for
    # nil, or takes another question of the predicate for answered there.
    #: (Prism::IfNode | Prism::UnlessNode, bool, bool) -> bool
    def branch?(node, empty, joined)
      sides = node.is_a?(Prism::IfNode) ? [node.statements, node.subsequent] : [node.else_clause, node.statements]
      ends = @ends.fetch(node.location.start_offset, [false, false])
      # The first side runs where the predicate is true.
      mine = empty ? 0 : 1
      side = sides.fetch(mine)
      return false if joined && (writes?(node.predicate) || side && !plain?(side))
      # What a `break` leaves joins what follows the loop.
      return true if ends.fetch(mine) && !(side && any?(side) { |each| LEAVING.any? { _1 === each } }) || last?(node)

      !ends.fetch(1 - mine) && !writes?(node.predicate) && sides.all? { _1.nil? || quiet?(_1) }
    end

    # Whether a side reads nothing that a question ahead of it may have
    # narrowed.
    #: (Prism::Node) -> bool
    def plain?(node)
      !any?(node) { |each| each.is_a?(Prism::LocalVariableReadNode) || each.is_a?(Prism::CallNode) && each.arguments.nil? && !%i[raise fail].include?(each.name) }
    end

    #: (Prism::Node) -> bool
    def quiet?(node) = !any?(node) { |each| TELLING.any? { _1 === each } }

    #: (Prism::Node) -> bool
    def writes?(node) = any?(node) { |each| WRITES.any? { _1 === each } }

    # Whether nothing of the def runs after the node.
    #: (Prism::Node) -> bool
    def last?(node)
      until node.equal?(@body)
        parent = @above[node] or return false
        case parent
        when Prism::StatementsNode then return false unless parent.body.last.equal?(node)
        when Prism::ElseNode, Prism::ParenthesesNode then nil
        when Prism::IfNode, Prism::UnlessNode then return false if parent.predicate.equal?(node)
        else return false
        end
        node = parent
      end
      true
    end

    #: (Prism::Node) { (Prism::Node) -> boolish } -> bool
    def any?(node)
      waiting = [node]
      while (each = waiting.pop)
        return true if yield(each)

        waiting.concat(each.compact_child_nodes)
      end
      false
    end
  end
end
