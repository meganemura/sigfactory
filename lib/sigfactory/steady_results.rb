# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "changed_reads"
require_relative "doubts/collection_flow"
require_relative "repeated_reads"
require_relative "results"

module Sigfactory
  # Says of a method whose result can be nil whether two calls in a row give
  # the same value while nothing changes an object in between.
  #
  # `note ? note.upcase : ""` is right where `note` is `@note`, and a checker
  # refuses it unless the signature marks `note` pure: it takes any method to
  # give another value the second time. Signatures writes the mark from what
  # this says. The checker then keeps the test past a call that does change
  # the value, so RepeatedReads names each read where anything between the two
  # may, and `check` refuses that one. A mark on a body that does more than
  # read would hide a nil, so a body gets one only where everything in it is
  # listed here. The rounds of body inference read signatures without the
  # marks, so no type stands on one.
  #
  # The alternative was to leave a result untyped where a caller tests it and
  # calls it again. That loses a type that is true.
  #
  # Pure: the defs' trees, the checker's calls, and the decisions in, the
  # decisions out. It knows Prism and nothing of the checker or files.
  class SteadyResults
    # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
    # @rbs @defs: Hash[String, [String, Prism::DefNode]?]
    # @rbs @known: Set[String]
    # @rbs @memo: Hash[String, bool]
    # @rbs @written: Hash[[String, Integer, String], Integer]

    # What a method of a value (RepeatedReads::VALUES) does besides reading
    # it: it changes a text in place, or runs a name or a block that this does
    # not follow. A name that ends in `!` or `=` is one too.
    CHANGES = (RepeatedReads::IN_PLACE.to_a + %i[force_encoding encode! instance_variable_set send public_send __send__ instance_eval instance_exec
                                                 method extend define_singleton_method singleton_class tap then yield_self]).freeze #: Array[Symbol]

    # The reads of a collection that give the same answer while no object
    # changes.
    COLLECTION_READS = (CollectionFlow::PLACE_READS - %i[cycle]).freeze #: Array[Symbol]

    # A type whose every class is one of Ruby's own collections.
    COLLECTION = /\A(?:\[.*\]|\{.*\}|::(?:Array|Hash|Set|Range)\[.*\])\z/m #: Regexp

    # The class of ENV, as RBS names it, and what reads it.
    ENVIRONMENT = "::RBS::Unnamed::ENVClass" #: String
    ENVIRONMENT_READS = %i[[] fetch key? has_key? include? member?].freeze #: Array[Symbol]

    # The decisions with steady on each method that is, and pure on those of
    # them whose type has nil, where a caller's test needs it.
    # defs holds each def by the name of its method (`::Desk#note`), nil where
    # the texts define it twice, and known the readers that give the same
    # value with no def to read: those Ruby makes from attr_reader, and those
    # the signatures mark pure already. families holds the methods that
    # override a method or that it overrides, since one of them may answer.
    # @rbs decisions: Array[Results::Decision]
    # @rbs defs: Hash[String, [String, Prism::DefNode]?]
    # @rbs calls: Array[Parameters::Call]
    # @rbs known: Set[String]
    # @rbs families: Hash[String, Array[String]]
    #: (Array[Results::Decision], Hash[String, [String, Prism::DefNode]?], Array[Parameters::Call], Set[String], Hash[String, Array[String]]) -> Array[Results::Decision]
    def self.mark(decisions, defs, calls, known, families)
      steady = new(defs, calls, known)
      decisions.map do |decision|
        next decision if decision.singleton || decision.pure

        name = "#{decision.owner}##{decision.name}"
        next decision unless [name, *families.fetch(name, [])].all? { steady.steady?(_1) }

        decision.with(pure: nilable?(decision.type), steady: true)
      end
    end

    # Whether the type has nil and another class: of nil alone a test says
    # nothing.
    # @rbs type: String?
    #: (String?) -> bool
    def self.nilable?(type) = !type.nil? && type != "nil" && (type.end_with?("?") || type.match?(/(?:\A|\| |\()nil(?:\z| \||\))/))

    # @rbs defs: Hash[String, [String, Prism::DefNode]?]
    # @rbs calls: Array[Parameters::Call]
    # @rbs known: Set[String]
    #: (Hash[String, [String, Prism::DefNode]?], Array[Parameters::Call], Set[String]) -> void
    def initialize(defs, calls, known)
      @defs = defs
      @calls = ChangedReads.places(calls)
      @known = known
      @memo = {}
      @written = {}
    end

    # Whether the method takes nothing and its body only reads.
    # @rbs name: String
    #: (String) -> bool
    def steady?(name)
      return true if @known.include?(name)
      return @memo.fetch(name) if @memo.key?(name)

      # A method that reaches itself is not followed.
      @memo[name] = false
      path, node = @defs[name]
      return false if path.nil? || node.nil? || node.parameters

      count(node.body, path)
      body = node.body
      memo = single(body)
      if memo.is_a?(Prism::InstanceVariableOrWriteNode)
        # A false or nil value runs the right side again. It must be
        # repeatable without consulting the slot just written.
        value = memo.value
        return @memo[name] = reads?(value, path) && independent?(value, memo.name, path)
      end
      @memo[name] = reads?(body, path)
    end

    private

    # Counts the calls of each name on each line, since the checker's rows
    # say no more than that of the place.
    # @rbs node: Prism::Node?
    # @rbs path: String
    #: (Prism::Node?, String) -> void
    def count(node, path)
      return if node.nil?

      if node.is_a?(Prism::CallNode)
        place = [path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
        @written[place] = @written.fetch(place, 0) + 1
      end
      node.compact_child_nodes.each { count(_1, path) }
    end

    # Parentheses do not add another expression.
    #: (Prism::Node?) -> Prism::Node?
    def single(node)
      case node
      when Prism::StatementsNode then single(node.body.first) if node.body.one?
      when Prism::ParenthesesNode then single(node.body)
      else node
      end
    end

    # A reader on self can supply the value if it reads another slot.
    #: (Prism::Node, Symbol, String, ?Set[String]) -> bool
    def independent?(node, name, path, seen = Set.new)
      return false if node.is_a?(Prism::InstanceVariableReadNode) && node.name == name
      return false if node.is_a?(Prism::SelfNode)

      if node.is_a?(Prism::CallNode) && (!node.receiver || node.receiver.is_a?(Prism::SelfNode))
        return false if node.arguments || node.block

        calls = @calls.fetch([path, node.location.start_line, node.name.to_s], [])
        return !calls.empty? && calls.flat_map(&:reached).all? do |method|
          next false if seen.include?(method)

          file, definition = @defs[method]
          next @known.include?(method) && "@#{node.name}" != name unless definition && file

          value = definition.body
          value && independent?(value, name, file, seen | [method])
        end
      end
      node.compact_child_nodes.all? { independent?(_1, name, path, seen) }
    end

    # Whether the node only reads, and gives the same value again.
    # @rbs node: Prism::Node?
    # @rbs path: String
    #: (Prism::Node?, String) -> bool
    def reads?(node, path)
      case node
      when nil, Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode,
           Prism::RegularExpressionNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode,
           Prism::InstanceVariableReadNode
        return true
      when Prism::StatementsNode, Prism::ParenthesesNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::AndNode, Prism::OrNode, Prism::ReturnNode,
           Prism::ArgumentsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::RangeNode, Prism::CaseNode, Prism::WhenNode,
           Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::EmbeddedStatementsNode, Prism::LocalVariableWriteNode
        # What is around the parts reads and changes nothing itself.
      when Prism::CallNode
        return false unless call?(node, path)
      when Prism::BlockNode
        return reads?(node.body, path)
      when Prism::BlockArgumentNode
        name = CollectionFlow.literal_name(node.expression)
        return !name.nil? && !changes?(name) && COLLECTION_READS.include?(name)
      else return false
      end
      node.compact_child_nodes.all? { |part| (part.is_a?(Prism::SelfNode) && node.is_a?(Prism::CallNode) && part.equal?(node.receiver)) || reads?(part, path) }
    end

    # Whether a call only reads, by the methods that the checker reached with
    # it and the type of its receiver.
    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def call?(node, path)
      # A fresh array has fixed ends. Sampling is deterministic only
      # when there is a single element and no splat can expand it.
      array = node.receiver
      if array.is_a?(Prism::ArrayNode) && !node.arguments && !node.block && !@defs.key?("::Array##{node.name}")
        return true if %i[first last].include?(node.name)
        return true if node.name == :sample && array.elements.one? && !array.elements.first.is_a?(Prism::SplatNode)
      end
      place = [path, node.location.start_line, node.name.to_s] #: [String, Integer, String]
      rows = @calls.fetch(place, []) #: Array[Parameters::Call]
      # A call that the checker gave no row is one it does not know.
      return false if rows.size < @written.fetch(place, 0) || rows.any? { _1.reached.empty? }

      reached = rows.flat_map(&:reached).uniq
      return true if node.arguments.nil? && node.block.nil? && (reached == ["::Kernel#class"] || reached.all? { steady?(_1) })
      # The app may define a method on a class of Ruby's too.
      return false if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) || changes?(node.name) || reached.any? { @defs.key?(_1) }

      types = rows.map { _1.receiver_type.to_s }
      types.all? { value?(_1) } ||
        (COLLECTION_READS.include?(node.name) && types.all? { COLLECTION.match?(_1) }) ||
        (ENVIRONMENT_READS.include?(node.name) && types.all?(ENVIRONMENT))
    end

    # @rbs name: Symbol
    #: (Symbol) -> bool
    def changes?(name) = CHANGES.include?(name) || (name.end_with?("!") && name != :!) || (name.end_with?("=") && !%i[== === != <= >=].include?(name))

    # @rbs type: String
    #: (String) -> bool
    def value?(type)
      return false if type.empty?

      type.delete_prefix("(").delete_suffix(")").split(" | ").all? { |part| RepeatedReads::VALUES.include?(part) || part == "nil" || part == "bool" || part.match?(/\A(?:"[^"]*"|:\w+|-?\d+|true|false)\z/) }
    end
  end
end
