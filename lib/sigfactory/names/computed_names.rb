# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../literal"
require_relative "../closed_world"
require_relative "folds"
require_relative "given_names"

module Sigfactory
  # Where a text runs a method by a name it computes, by another way than a
  # send or a method object, whose arguments Assigned reads itself: a value
  # made a block, which a symbol turns into a call of its name, a fold, an
  # enumerator, a delegator, or a second name for `send`. It is pure: a tree
  # in, the places out, each with the words for it.
  #
  # A block value counts unless the text shows that it is a callable, so no
  # list of ways to compute a symbol is needed. It knows Prism and nothing of
  # Rails or files.
  class ComputedNames
    # The calls that run a method by a name they are given.
    BY_NAME = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS).to_set.freeze #: Set[Symbol]

    # The calls that run the method their last argument names, where they
    # take no block, and the ones that do so with their first.
    ENUMERATORS = %i[to_enum enum_for].freeze #: Array[Symbol]

    # The calls that define methods which run the methods they are given.
    DELEGATORS = %i[delegate instance_delegate def_delegator def_delegators def_instance_delegator def_instance_delegators single_delegate def_single_delegator def_single_delegators].freeze #: Array[Symbol]

    # The calls of libraries that send a name to an object, private methods
    # included, each with the place of the name: Action Pack's second name for
    # `send`, and the assertions of Minitest, which run `one.__send__(op, two)`.
    SENDERS = { send_action: 0, assert_operator: 1, refute_operator: 1 }.freeze #: Hash[Symbol, Integer]

    # The assertion that takes the object, the name, and the rest in a list.
    LISTED = %i[assert_send].freeze #: Array[Symbol]

    # Ruby's own compiler, whose `compile(code).eval` runs a string.
    COMPILER = "InstructionSequence" #: String

    # The names above, whose calls a text may make through the name alone.
    SPELLED = [*ENUMERATORS, *DELEGATORS, *SENDERS.keys, *LISTED].map(&:to_s).push(COMPILER).to_set.freeze #: Set[String]

    # The calls and the reads of a tree that may run any method by a name, or
    # code, that the text does not give, private ones included, and that are no
    # send of Ruby's own: each with how many arguments it hands the method, nil
    # where the text does not say, and for an enumerator, whose `each(item)`
    # hands on more than the text gives here. `to_enum(__method__)` names the def
    # around it, which only the caller knows. A name that is written may still be
    # a send, which takes the next one.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[[Prism::Node, Integer?]]
    def self.runs(tree)
      found = [] #: Array[[Prism::Node, Integer?]]
      reader = new(Set.new, Set.new)
      keys = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode then found << [node, nil] if node.name.to_s == COMPILER
        # A key names nothing.
        when Prism::AssocNode then keys << node.key
        # One of these calls by its name, as `box.method(:enum_for)` and
        # `alias walk to_enum` do: what it is given then shows nowhere.
        when Prism::SymbolNode, Prism::StringNode then found << [node, nil] if SPELLED.include?(node.unescaped) && !keys.include?(node)
        when Prism::CallNode
          given = node.arguments&.arguments || [] #: Array[Prism::Node]
          # `require "delegate"`, or `library "delegate"` in a Steepfile, names
          # a library of Ruby. One that ran the name would compute it.
          given.each { keys << _1 if _1.is_a?(Prism::StringNode) } if node.receiver.nil? && LOADERS.include?(node.name)
          # The router keeps the name of a route.
          routed(node.block) { keys << _1 } if node.name == :draw && (on = node.receiver).is_a?(Prism::CallNode) && on.name == :routes
          at = ENUMERATORS.include?(node.name) ? 0 : SENDERS.fetch(node.name, nil)
          if at
            rest = given.drop(at)
            next if ENUMERATORS.include?(node.name) && ComputedNames.own_name?(rest.first)
            next if rest.empty? && given.none? { _1.is_a?(Prism::SplatNode) } || reader.named?(rest.first)

            plain = given.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) || _1.is_a?(Prism::BlockArgumentNode) }
            found << [node, plain && !ENUMERATORS.include?(node.name) ? rest.size - 1 : nil]
          elsif LISTED.include?(node.name)
            list = given.first
            found << [node, nil] unless given.empty? || list.is_a?(Prism::ArrayNode) && reader.named?(list.elements[1])
          elsif DELEGATORS.include?(node.name) then found << [node, nil] unless given.all? { reader.delegated?(_1) }
          end
        end
      end
      found
    end

    # Whether the node is `__method__`, the name of the def around it.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.own_name?(node) = node.is_a?(Prism::CallNode) && node.name == :__method__ && node.receiver.nil?

    # The calls that take the name of a library.
    LOADERS = %i[require library].freeze #: Array[Symbol]

    # The names of the routes that a block draws: `resources :delegate`.
    # @rbs block: Prism::Node?
    # @rbs &named: (Prism::Node) -> void
    #: (Prism::Node?) { (Prism::Node) -> void } -> void
    def self.routed(block, &named)
      return unless block.is_a?(Prism::BlockNode)

      nodes = [block] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        name = node.arguments&.arguments&.first if node.is_a?(Prism::CallNode) && node.receiver.nil? && ROUTED.include?(node.name)
        named.call(name) if name
      end
    end
    private_class_method :routed

    # The calls that draw a route.
    ROUTED = %i[resources resource namespace get post put patch delete head match].freeze #: Array[Symbol]

    # The calls that give a callable, where no text defines one of the name.
    CALLABLES = %i[proc lambda].freeze #: Array[Symbol]

    # The names of the constants that hold a callable wherever a text writes
    # them. Values are what each constant is set to, by its last name.
    # @rbs values: Hash[String?, Array[Prism::Node?]]
    # @rbs defined: Set[Symbol]
    #: (Hash[String?, Array[Prism::Node?]], Set[Symbol]) -> Set[String]
    def self.callables(values, defined)
      reader = new(Set.new, defined)
      return Set.new if values.key?(nil)

      values.filter_map { |name, held| name if name && held.all? { _1 && reader.callable?(_1, _1) } }.to_set
    end

    # @rbs @constants: Set[String]
    # @rbs @defined: Set[Symbol]

    # Constants are the names `callables` gives, and defined the names the
    # texts define a method under.
    #: (Set[String], Set[Symbol]) -> void
    def initialize(constants, defined)
      @constants = constants
      @defined = defined
    end

    # The places of a tree.
    #: (Prism::Node) -> Array[[Prism::Node, String]]
    def places(tree)
      found = [] #: Array[[Prism::Node, String]]
      pending = [[tree, tree]] #: Array[[Prism::Node, Prism::Node]]
      while (pair = pending.pop)
        node, within = pair
        within = node if node.is_a?(Prism::DefNode)
        what = computed(node, within)
        found << [node, what] if what
        node.compact_child_nodes.each { pending << [_1, within] }
      end
      found
    end

    # Whether a call makes an enumerator or a delegator of a name that the text
    # does not spell there. `to_enum(__method__)` names the def around it.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def makes_unnamed?(node)
      return false unless ENUMERATORS.include?(node.name) || DELEGATORS.include?(node.name)

      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      !ComputedNames.own_name?(given.first) && given.none? { hands_on?(_1) } && !called(node, node).nil?
    end

    # Whether a value a call takes as its block is a callable, or no block,
    # as the text shows. Within is the def that holds the call, or the text.
    #: (Prism::Node?, Prism::Node) -> bool
    def callable?(node, within)
      case node
      when nil, Prism::NilNode, Prism::LambdaNode then true
      when Prism::ParenthesesNode, Prism::StatementsNode, Prism::ElseNode
        body = node.is_a?(Prism::StatementsNode) ? node.body.last : node.is_a?(Prism::ParenthesesNode) ? node.body : node.statements
        !body.nil? && callable?(body, within)
      when Prism::OrNode, Prism::AndNode then callable?(node.left, within) && callable?(node.right, within)
      when Prism::IfNode then !node.statements.nil? && callable?(node.statements, within) && callable?(node.subsequent, within)
      when Prism::ConstantReadNode, Prism::ConstantPathNode then @constants.include?(node.name.to_s)
      when Prism::LocalVariableReadNode then local?(node.name, within)
      when Prism::CallNode then made?(node, within)
      else false
      end
    end

    # What a delegator takes: names, an array of names written out, and
    # options, whose keys instance_delegate reads as names.
    #: (Prism::Node?) -> bool
    def delegated?(node)
      case node
      when Prism::SplatNode then delegated?(node.expression)
      when Prism::ArrayNode then node.elements.all? { delegated?(_1) }
      when Prism::KeywordHashNode, Prism::HashNode then node.elements.all? { _1.is_a?(Prism::AssocNode) && delegated?(_1.key) }
      else named?(node)
      end
    end

    # Whether a node spells a name, and none that runs another by its name.
    #: (Prism::Node?) -> bool
    def named?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && !hands_on?(node)

    private

    # The words for a node that runs a method by a computed name.
    #: (Prism::Node, Prism::Node) -> String?
    def computed(node, within)
      case node
      when Prism::BlockArgumentNode
        value = node.expression
        "a block that may be a computed name" unless value.is_a?(Prism::SymbolNode) ? !hands_on?(value) : callable?(value, within)
      when Prism::AliasMethodNode then "a second name for a call by a name" if hands_on?(node.old_name)
      when Prism::CallNode then called(node, within)
      end
    end

    #: (Prism::CallNode, Prism::Node) -> String?
    def called(node, within)
      arguments = node.arguments&.arguments || []
      if Folds::NAMES.include?(node.name) then "a fold by a computed name" unless Folds.names(arguments, node.block).all? { named?(_1) }
      elsif ENUMERATORS.include?(node.name) then "an enumerator of a computed name" if arguments.any? && !named?(arguments.first)
      elsif node.name == :to_proc
        receiver = node.receiver
        "a block that may be a computed name" unless receiver.nil? || (receiver.is_a?(Prism::SymbolNode) ? !hands_on?(receiver) : callable?(receiver, within))
      elsif DELEGATORS.include?(node.name) then "a delegator of a computed name" unless arguments.all? { delegated?(_1) }
      elsif ClosedWorld::METHOD_OBJECTS.include?(node.name) || node.name == :alias_method
        "a second name for a call by a name" if hands_on?(node.name == :alias_method ? arguments[1] : arguments.first)
      elsif node.name == :new && node.receiver&.slice&.delete_prefix("::") == "ERB" then "a template the text does not give" unless arguments.first.is_a?(Prism::StringNode)
      end
    end

    #: (Prism::Node?) -> bool
    def hands_on?(node)
      (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && BY_NAME.include?(Literal.symbol(node.unescaped))
    end

    # Whether a local is bound once in the def, as its own block or to a
    # callable.
    #: (Symbol, Prism::Node) -> bool
    def local?(name, within)
      return false unless GivenNames.bindings(within, name) == 1

      pending = [within] #: Array[Prism::Node]
      while (node = pending.pop)
        return true if node.is_a?(Prism::BlockParameterNode) && node.name == name
        return callable?(node.value, within) if node.is_a?(Prism::LocalVariableWriteNode) && node.name == name

        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # Whether a call gives a callable: `proc { }`, `Proc.new { }`, or a
    # method object, whose name is read where Assigned reads method objects.
    #: (Prism::CallNode, Prism::Node) -> bool
    def made?(node, within)
      return false if @defined.include?(node.name)
      return node.receiver.nil? if CALLABLES.include?(node.name)
      return !(node.arguments&.arguments || []).empty? if ClosedWorld::METHOD_OBJECTS.include?(node.name)
      return callable?(node.receiver, within) && !node.receiver.nil? if node.name == :to_proc

      node.name == :new && node.receiver&.slice&.delete_prefix("::") == "Proc"
    end
  end
end
