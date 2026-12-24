# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The slices that start where the value does:
  #
  #     digest[0, 8].upcase
  #     day = at.to_s[..9]
  #     File.join(dir, digest[0, 2])
  #
  # `String#[]` and `Array#[]` give nil only for a place behind the end, and
  # the start of a value is never one: an empty string gives an empty one. The
  # signature has one answer for every place, a value or nil. `edits` writes
  # `(digest[0, 8]||::Kernel.raise)` in place of such a slice, and the checker
  # says what is left of its refusals (LiteralShapes). A size may be negative,
  # and that gives nil, so it has to be a number written out, a constant of
  # the file with one, the size of something, or a local that the condition
  # around the slice shows to be more than zero:
  #
  #     text = text[0, max].rstrip if max > 0 && text.size > max
  #
  # It is pure: a call and the methods the checker found for it in, the places
  # of its text and what to write there out. It knows Prism and nothing of
  # Steep or files.
  module LeadingSlices
    CALLED = /\[\s*(?:0\s*[,.]|\.\.)|\b(?:byte)?slice\(/ #: Regexp

    NAMES = %i[[] byteslice slice].freeze #: Array[Symbol]

    # Whose method the slice has to be. A line may hold others of the name,
    # and the checker's calls have no column: these two take no two places.
    OWN = %w[::String#[] ::String#byteslice ::String#slice ::Array#[] ::Array#slice].freeze #: Array[String]
    BESIDE = %w[::Hash#[] ::MatchData#[]].freeze #: Array[String]

    SIZES = %i[bytesize count length size].freeze #: Array[Symbol]

    # The places, each as FilteredLists gives it.
    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node? -- the def, class, or file around the call
    # @rbs program: Prism::Node? -- the file
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, ?Prism::Node?, ?Prism::Node?) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(call, scope = nil, program = nil, &reached)
      return [] unless leading?(call, scope, program)

      names = reached.call(call)
      return [] unless names.intersect?(OWN) && (names - OWN - (call.arguments&.arguments&.one? ? [] : BESIDE)).empty?

      [FilteredLists.front(call.location, "("), FilteredLists.behind(call.location, "||::Kernel.raise)")]
    end

    # Whether the call takes a slice from the start, by a number that is not
    # negative.
    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node?
    # @rbs program: Prism::Node?
    #: (Prism::CallNode, ?Prism::Node?, ?Prism::Node?) -> bool
    def self.leading?(call, scope = nil, program = nil)
      return false unless NAMES.include?(call.name) && call.receiver && !call.safe_navigation? && !call.block

      from, size, *more = call.arguments&.arguments || [] #: Array[Prism::Node]
      if from.is_a?(Prism::RangeNode)
        size.nil? && (from.left.nil? || zero?(from.left))
      else
        more.empty? && zero?(from) && !size.nil? && counts?(size, call, scope, program)
      end
    end

    # Whether the size is no negative number.
    # @rbs size: Prism::Node
    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node?
    # @rbs program: Prism::Node?
    #: (Prism::Node, Prism::CallNode, Prism::Node?, Prism::Node?) -> bool
    def self.counts?(size, call, scope, program)
      case size
      when Prism::IntegerNode then !size.value.negative?
      when Prism::CallNode then SIZES.include?(size.name) && !size.receiver.nil? && size.arguments.nil? && !size.safe_navigation?
      when Prism::ConstantReadNode
        writes = program ? inside(program).select { _1.is_a?(Prism::ConstantWriteNode) && _1.name == size.name } : [] #: Array[Prism::Node]
        write = writes.first
        writes.one? && write.is_a?(Prism::ConstantWriteNode) && write.value.is_a?(Prism::IntegerNode) && !write.value.value.negative?
      when Prism::LocalVariableReadNode then !scope.nil? && shown?(size, call, scope)
      else false
      end
    end
    private_class_method :counts?

    # Whether a condition around the call says that the local is no negative
    # number, and nothing in there writes it.
    # @rbs local: Prism::LocalVariableReadNode
    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node
    #: (Prism::LocalVariableReadNode, Prism::CallNode, Prism::Node) -> bool
    def self.shown?(local, call, scope)
      inside(scope).any? do |node|
        branch, test = case node
                       when Prism::IfNode then [node.statements, node.predicate]
                       when Prism::AndNode then [node.right, node.left]
                       end
        next false unless branch && test && inside(branch).any? { _1.equal?(call) } && all(test).any? { more?(_1, local) }

        inside(node).none? { |inner| inner.class.name.to_s.match?(/LocalVariable.*(?:Write|Target)Node/) && inner.slice.start_with?(local.name.to_s) }
      end
    end
    private_class_method :shown?

    # The tests that all hold where the node does.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.all(node)
      return [*all(node.left), *all(node.right)] if node.is_a?(Prism::AndNode)

      body = node.body if node.is_a?(Prism::ParenthesesNode)
      body.is_a?(Prism::StatementsNode) && body.body.one? ? body.body.flat_map { all(_1) } : [node]
    end
    private_class_method :all

    # Whether the test asks for a local that is no negative number.
    # @rbs test: Prism::Node
    # @rbs local: Prism::LocalVariableReadNode
    #: (Prism::Node, Prism::LocalVariableReadNode) -> bool
    def self.more?(test, local)
      return false unless test.is_a?(Prism::CallNode)

      receiver = test.receiver
      return false unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == local.name
      return true if test.name == :positive? && !test.safe_navigation?

      given = test.arguments&.arguments || [] #: Array[Prism::Node]
      least = given.first
      %i[> >=].include?(test.name) && least.is_a?(Prism::IntegerNode) && !least.value.negative?
    end
    private_class_method :more?

    # The node with all in it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.inside(node) = [node, *node.compact_child_nodes.flat_map { inside(_1) }]
    private_class_method :inside

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.zero?(node) = node.is_a?(Prism::IntegerNode) && node.value.zero?
    private_class_method :zero?
  end
end
