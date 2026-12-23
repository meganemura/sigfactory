# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Says whether a text keeps an object of a library that it makes, or only
  # calls it: `Vips::Image.new_from_file(path).width` keeps none. What a call
  # on such an object gives is taken for another one, unless the caller names
  # the method as one that gives something plain, and a local that is given
  # one is followed by its name through the whole text. An object handed to a
  # call that joins it into another such object, as `image.insert(logo, 0, 0)`,
  # is kept only where what the call gives is.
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
    # @rbs @joins: Regexp
    # @rbs @made: String?
    # @rbs @writes: Hash[Symbol, Array[Prism::Node]]
    # @rbs @derived: Hash[Symbol, bool]

    # The calls that drop what their block gives.
    DROPS = %i[after assert_raise assert_raises before it setup specify teardown test].freeze #: Array[Symbol]

    # The calls whose block has the object for its self.
    RUNS = %i[instance_eval instance_exec].freeze #: Array[Symbol]
    NOTHING = /(?!)/ #: Regexp

    # asked are the names whose very answer the object changes, so a call of
    # one on it counts as a use that keeps it. joins are the calls that put
    # an object handed to them into the one they are called on, where that is
    # made by a call on the constant written as made.
    # @rbs nodes: Array[Prism::Node]
    # @rbs asked: Array[String]
    # @rbs plain: Regexp
    # @rbs joins: Regexp
    # @rbs made: String?
    #: (Array[Prism::Node], asked: Array[String], plain: Regexp, ?joins: Regexp, ?made: String?) -> void
    def initialize(nodes, asked:, plain:, joins: NOTHING, made: nil)
      @parents = {} #: Hash[Prism::Node, Prism::Node]
      @parents.compare_by_identity
      nodes.each { |node| node.compact_child_nodes.each { @parents[_1] = node } }
      @reads = {} #: Hash[Symbol, Array[Prism::Node]]
      nodes.each { |node| (@reads[node.name] ||= []) << node if node.is_a?(Prism::LocalVariableReadNode) }
      @asked = asked
      @plain = plain
      @followed = [] #: Array[Symbol]
      @joins = joins
      @made = made
      @writes = {} #: Hash[Symbol, Array[Prism::Node]]
      nodes.each { |node| (name = KeptObjects.written(node)) && (@writes[name] ||= []) << node }
      @derived = {} #: Hash[Symbol, bool]
    end

    # Whether the text may keep what the node gives.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def kept?(node)
      above = @parents[node]
      case above
      when Prism::CallNode then above.receiver.equal?(node) ? called?(above) : true
      when Prism::ArgumentsNode then !joined?(above)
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

    # The local that a node gives a value, nil for another node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def self.written(node)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode, Prism::BlockLocalVariableNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode,
           Prism::BlockParameterNode
        node.name
      end
    end

    private

    # Whether the arguments are those of a call that joins them into an
    # object this text is asked about, whose own uses are then what counts.
    # @rbs arguments: Prism::ArgumentsNode
    #: (Prism::ArgumentsNode) -> bool
    def joined?(arguments)
      call = @parents[arguments]
      call.is_a?(Prism::CallNode) && call.name.match?(@joins) && (receiver = call.receiver) ? derived?(receiver) : false
    end

    # Whether a node surely gives an object made from the constant: a call on
    # one, or a local that every write gives one.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def derived?(node)
      if node.is_a?(Prism::CallNode)
        receiver = node.receiver or return false
        # A call on the class makes one, as `new_from_buffer` does.
        return node.name.start_with?("new") if @made && receiver.slice.delete_prefix("::") == @made

        return !node.name.match?(@plain) && derived?(receiver)
      end
      return false unless node.is_a?(Prism::LocalVariableReadNode)

      name = node.name
      return @derived.fetch(name) if @derived.key?(name)

      # A write from the local itself, as `image = image.flatten`, stands on
      # the others.
      @derived[name] = true
      writes = @writes.fetch(name, [])
      @derived[name] = writes.any? && writes.all? { |write| write.is_a?(Prism::LocalVariableWriteNode) && derived?(write.value) }
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def called?(call)
      block = call.block
      return true if RUNS.include?(call.name) || @asked.include?(call.name.to_s) || block.is_a?(Prism::BlockArgumentNode) || (block.is_a?(Prism::BlockNode) && !block.parameters.nil?)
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
