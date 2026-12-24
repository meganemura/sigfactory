# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: a call in, the methods that it puts another body in place of for a
  # while, as a test does with Minitest's `stub`, Mocha's `stubs` and
  # `expects`, or RSpec's `receive`, out. `GitHubBub.stub(:get, answer)`
  # makes `GitHubBub.get` give the answer, and every method that calls it
  # runs on that value, so a type of the method must hold for it too. Every
  # rule asks Redefined, which reads each stub as one more definition of the
  # name, so none reads the calls of a test library itself.
  #
  # A stub that can only raise gives no value and is none: `raises(Error)`,
  # `and_raise`, `never`, `not_to receive(:get)`, or a block that raises. So
  # is one that calls the method it stands for (`and_call_original`).
  #
  # It knows Prism and nothing of files, Steep, or Rails.
  module Stubs
    # A stub: the object or class it is for as the text writes it (nil where
    # it writes none), whether it is on the instances of that class, the
    # names, nil where the text does not spell one, and the call of a test
    # library that makes it.
    Stub = Data.define(
      :receiver, #: Prism::Node?
      :instances, #: bool
      :names, #: Array[String]?
      :call #: Prism::CallNode
    )

    ON_OBJECT = %i[stub stubs expects should_receive stub_any_instance].freeze #: Array[Symbol]
    RECEIVES = %i[receive receive_messages receive_message_chain].freeze #: Array[Symbol]
    # What RSpec puts in front of a `receive`, by whether it is on the
    # object itself or on every instance of a class.
    FOR = { allow: false, expect: false, allow_any_instance_of: true, expect_any_instance_of: true }.freeze #: Hash[Symbol, bool]
    SAYS = %i[to to_not not_to].freeze #: Array[Symbol]
    # The calls behind a stub that leave it with no value of its own. One
    # behind them, such as `raises(Error).then.returns(1)`, may add one.
    VALUELESS = %i[raises and_raise throws and_throw never and_call_original].freeze #: Array[Symbol]
    # The calls behind a stub that say how often it runs, and with what.
    COUNTS = %i[with once twice thrice times at_least at_least_once at_most at_most_once exactly in_sequence ordered when].freeze #: Array[Symbol]

    # The calls of RSpec that make an object of its own, which answers for no
    # method of the app. A `class_double` may take the place of a constant.
    DOUBLES = %i[double instance_double spy instance_spy].freeze #: Array[Symbol]

    # The locals of a text that hold a double wherever the text writes them.
    # Any other node that names the local, such as a parameter, a rescue, or
    # a match, may give it another object, and so may `binding`.
    # @rbs root: Prism::Node?
    #: (Prism::Node?) -> Set[Symbol]
    def self.doubled(root)
      held = Set.new #: Set[Symbol]
      other = Set.new #: Set[Symbol]
      nodes = [root].compact #: Array[Prism::Node]
      while (node = nodes.shift)
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode
          made = node.value
          double = made.is_a?(Prism::CallNode) && made.receiver.nil? && made.block.nil? && DOUBLES.include?(made.name)
          (double ? held : other) << node.name
        when Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode,
             Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
          other << node.name
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
          name = node.name
          other << name if name
        when Prism::CallNode
          return Set.new if node.block.nil? && %i[binding eval instance_eval class_eval module_eval].include?(node.name)
        end
      end
      held - other
    end

    # The stubs that the call makes. seen holds the calls that an earlier
    # answer spoke for, since a stub's own call stands inside the ones that
    # say what it gives: the caller asks from the outside in.
    # @rbs node: Prism::CallNode
    # @rbs seen: Set[Integer]
    #: (Prism::CallNode, Set[Integer]) -> Array[Stub]
    def self.of(node, seen)
      return [] if seen.include?(node.node_id)
      return said(node, seen) if SAYS.include?(node.name) && (on = node.receiver).is_a?(Prism::CallNode) && on.receiver.nil? && FOR.key?(on.name)

      behind, stub = chain(node)
      return [] unless stub

      seen << stub.node_id
      behind.each { seen << _1.node_id }
      return [] if valueless?(behind, stub)

      ON_OBJECT.include?(stub.name) ? [on_object(stub)] : received(stub, nil, false)
    end

    # `allow(Shop).to receive(:name).and_return("a")`.
    # @rbs node: Prism::CallNode
    # @rbs seen: Set[Integer]
    #: (Prism::CallNode, Set[Integer]) -> Array[Stub]
    def self.said(node, seen)
      on = node.receiver
      return [] unless on.is_a?(Prism::CallNode)

      receiver = on.arguments&.arguments&.first
      (node.arguments&.arguments || []).flat_map do |given|
        behind, stub = given.is_a?(Prism::CallNode) ? chain(given) : [[], nil]
        next [] unless stub && RECEIVES.include?(stub.name)

        seen << stub.node_id
        behind.each { seen << _1.node_id }
        node.name != :to || valueless?(behind, stub) || raises?(node.block) ? [] : received(stub, receiver, FOR.fetch(on.name))
      end
    end
    private_class_method :said

    # The call that makes a stub at the start of a chain of calls, with the
    # calls behind it, the last one first.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> [Array[Prism::CallNode], Prism::CallNode?]
    def self.chain(node)
      behind = [] #: Array[Prism::CallNode]
      call = node
      loop do
        return [behind, call] if call.receiver.nil? ? RECEIVES.include?(call.name) && call.arguments : ON_OBJECT.include?(call.name) && call.arguments

        behind << call
        receiver = call.receiver
        return [[], nil] unless receiver.is_a?(Prism::CallNode)

        call = receiver
      end
    end
    private_class_method :chain

    # @rbs behind: Array[Prism::CallNode]
    # @rbs stub: Prism::CallNode
    #: (Array[Prism::CallNode], Prism::CallNode) -> bool
    def self.valueless?(behind, stub)
      told = behind.map(&:name) - COUNTS
      return told.all? { VALUELESS.include?(_1) } unless told.empty?

      block = behind.filter_map(&:block).first
      return raises?(block || stub.block) if RECEIVES.include?(stub.name)

      stub.name == :stub && raises?((stub.arguments&.arguments || [])[1])
    end
    private_class_method :valueless?

    # Whether the block or lambda does nothing but raise.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.raises?(node)
      node = node.block if node.is_a?(Prism::CallNode) && node.receiver.nil? && %i[lambda proc].include?(node.name)
      return false unless node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)

      body = node.body
      only = body.body if body.is_a?(Prism::StatementsNode)
      last = only&.first
      only&.size == 1 && last.is_a?(Prism::CallNode) && last.receiver.nil? && last.name == :raise
    end
    private_class_method :raises?

    # @rbs stub: Prism::CallNode
    #: (Prism::CallNode) -> Stub
    def self.on_object(stub)
      receiver = stub.receiver
      every = stub.name == :stub_any_instance
      if receiver.is_a?(Prism::CallNode) && receiver.name == :any_instance
        receiver = receiver.receiver
        every = true
      end
      Stub.new(receiver: receiver, instances: every, names: names(stub.arguments&.arguments&.first), call: stub)
    end
    private_class_method :on_object

    # A chain such as `receive_message_chain(:orders, :first)` replaces the
    # first name on the object, and the others on what the one before gives.
    # @rbs stub: Prism::CallNode
    # @rbs receiver: Prism::Node?
    # @rbs instances: bool
    #: (Prism::CallNode, Prism::Node?, bool) -> Array[Stub]
    def self.received(stub, receiver, instances)
      first, *rest = stub.arguments&.arguments || [] #: Array[Prism::Node]
      spelled = names(first)
      if stub.name == :receive_message_chain && spelled&.one?
        head, *others = spelled.first.to_s.split(".")
        rest_names = others + rest.flat_map { names(_1) || [] }
        found = [Stub.new(receiver: receiver, instances: instances, names: [head.to_s], call: stub)]
        found << Stub.new(receiver: nil, instances: false, names: rest_names, call: stub) unless rest_names.empty?
        return found
      end
      [Stub.new(receiver: receiver, instances: instances, names: spelled, call: stub)]
    end
    private_class_method :received

    # The names that the argument spells: one, or the keys of a hash
    # (`stubs(name: "a", total: 1)`).
    # @rbs argument: Prism::Node?
    #: (Prism::Node?) -> Array[String]?
    def self.names(argument)
      case argument
      when Prism::SymbolNode, Prism::StringNode then [argument.unescaped]
      when Prism::HashNode, Prism::KeywordHashNode
        found = argument.elements.map { names(_1.key)&.first if _1.is_a?(Prism::AssocNode) }
        found.compact if found.none?(&:nil?)
      end
    end
    private_class_method :names
  end
end
