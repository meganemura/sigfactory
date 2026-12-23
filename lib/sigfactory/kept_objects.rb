# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Says whether a text keeps an object of a library that it makes, or only
  # calls it: `Vips::Image.new_from_file(path).width` keeps none. What a call
  # on such an object gives is taken for another one, unless the caller names
  # the method as one that gives something plain, and a local that is given
  # one is followed by its name through the whole text.
  #
  # Pure: the nodes of a text and the places that make an object in, an
  # answer out. It lists the uses that keep nothing, so any other use keeps
  # the object. It knows Prism and no library.
  class KeptObjects
    # @rbs @parents: Hash[Prism::Node, Prism::Node]
    # @rbs @reads: Hash[Symbol, Array[Prism::Node]]
    # @rbs @asked: Array[String]
    # @rbs @plain: Regexp
    # @rbs @followed: Array[Symbol]

    # The calls that drop what their block gives.
    DROPS = %i[after assert_raise assert_raises before it setup specify teardown test].freeze #: Array[Symbol]

    # asked are the names whose very answer the object changes, so a call of
    # one on it counts as a use that keeps it.
    # @rbs nodes: Array[Prism::Node]
    # @rbs asked: Array[String]
    # @rbs plain: Regexp
    #: (Array[Prism::Node], asked: Array[String], plain: Regexp) -> void
    def initialize(nodes, asked:, plain:)
      @parents = {} #: Hash[Prism::Node, Prism::Node]
      @parents.compare_by_identity
      nodes.each { |node| node.compact_child_nodes.each { @parents[_1] = node } }
      @reads = {} #: Hash[Symbol, Array[Prism::Node]]
      nodes.each { |node| (@reads[node.name] ||= []) << node if node.is_a?(Prism::LocalVariableReadNode) }
      @asked = asked
      @plain = plain
      @followed = [] #: Array[Symbol]
    end

    # Whether the text may keep what the node gives.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def kept?(node)
      above = @parents[node]
      case above
      when Prism::CallNode then above.receiver.equal?(node) ? called?(above) : true
      when Prism::LocalVariableWriteNode then local?(above.name) || kept?(above)
      when Prism::ParenthesesNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode then above.is_a?(Prism::ParenthesesNode) || !asks?(above, node) ? kept?(above) : true
      when Prism::StatementsNode then above.body.last.equal?(node) ? last?(above) : false
      else true
      end
    end

    # What holds a node, nil for the root.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def above(node) = @parents[node]

    private

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def called?(call)
      block = call.block
      return true if @asked.include?(call.name.to_s) || block.is_a?(Prism::BlockArgumentNode) || (block.is_a?(Prism::BlockNode) && !block.parameters.nil?)
      return false if call.name.match?(@plain)

      kept?(call)
    end

    # @rbs name: Symbol
    #: (Symbol) -> bool
    def local?(name)
      return false if @followed.include?(name)

      @followed << name
      @reads.fetch(name, []).any? { kept?(_1) }
    end

    # Whether the node is the condition.
    # @rbs above: Prism::Node
    # @rbs node: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def asks?(above, node) = (above.is_a?(Prism::IfNode) || above.is_a?(Prism::UnlessNode)) && above.predicate.equal?(node)

    # Whether what a list of statements ends with is kept.
    # @rbs statements: Prism::StatementsNode
    #: (Prism::StatementsNode) -> bool
    def last?(statements)
      above = @parents[statements]
      case above
      when Prism::ProgramNode, Prism::ClassNode, Prism::ModuleNode then false
      when Prism::BlockNode then !((call = @parents[above]).is_a?(Prism::CallNode) && call.receiver.nil? && DROPS.include?(call.name))
      when Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::ParenthesesNode then kept?(above)
      else true
      end
    end
  end
end
