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
      @memo[name] = reads?(body, path) && !(body && changes_inputs?(body, path))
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

    # A memo may retry after nil or false. A branch on a slot the
    # method changes can take a different path on the second call.
    # Count reads in tests, not every use of a temporary or a counter.
    #: (Prism::Node, String) -> bool
    def changes_inputs?(body, path)
      return false unless Trees.nodes(body).any? { _1.is_a?(Prism::InstanceVariableOrWriteNode) }

      seen = Set.new #: Set[String]
      pending = [[body, path]] #: Array[[Prism::Node, String]]
      pending.each do |tree, file|
        statements = tree.is_a?(Prism::StatementsNode) ? tree.body : [tree]
        next if statements.empty?

        last = statements.fetch(-1)

        # Check only branches of the result. Resetting a counter before
        # returning a different slot does not change that result.
        tested = Set.new #: Set[Symbol]
        locals = Set.new #: Set[Symbol]
        Trees.nodes(last).each do |branch|
          next unless branch.is_a?(Prism::IfNode) || branch.is_a?(Prism::UnlessNode) || branch.is_a?(Prism::CaseNode)

          # Two different reads may supply the very same value. Only
          # treat an explicit nil alternative as evidence here.
          arms = case branch
                 when Prism::IfNode
                   other = branch.subsequent
                   next unless other.is_a?(Prism::ElseNode)

                   [branch.statements, other.statements]
                 when Prism::UnlessNode then [branch.statements, branch.else_clause&.statements]
                 else branch.conditions.grep(Prism::WhenNode).map(&:statements) + [branch.else_clause&.statements]
                 end
          ends = arms.filter_map { _1&.body&.last }
          next unless ends.any? { _1.is_a?(Prism::NilNode) } && ends.any? { !_1.is_a?(Prism::NilNode) }

          predicate = branch.predicate
          next unless predicate

          Trees.nodes(predicate).each do |read|
            tested << read.name if read.is_a?(Prism::InstanceVariableReadNode)
            locals << read.name if read.is_a?(Prism::LocalVariableReadNode)
          end
        end
        captured = Set.new #: Set[Symbol]
        statements.each do |statement|
          write = statement
          loop do
            current = write
            break unless current.is_a?(Prism::ParenthesesNode) && (items = current.body).is_a?(Prism::StatementsNode) && items.body.one?

            write = items.body.fetch(0)
          end
          if write.is_a?(Prism::LocalVariableWriteNode) && locals.include?(write.name)
            Trees.nodes(write.value).each { captured << _1.name if _1.is_a?(Prism::InstanceVariableReadNode) }
          end
          next unless write.is_a?(Prism::InstanceVariableWriteNode) || write.is_a?(Prism::InstanceVariableOrWriteNode)

          # A test after a definite copy sees the new value. A test
          # before the write or a toggle can depend on the old one.
          return true if captured.include?(write.name)
          next unless tested.include?(write.name)

          return true if Trees.nodes(write.value).any? { _1.is_a?(Prism::InstanceVariableReadNode) && _1.name == write.name }
        end
        Trees.nodes(tree).each do |part|
          next unless part.is_a?(Prism::CallNode)

          receiver = part.receiver
          loop do
            current = receiver
            break unless current.is_a?(Prism::ParenthesesNode) && (group = current.body).is_a?(Prism::StatementsNode) && group.body.one?
            receiver = group.body.first
          end
          next if receiver && !receiver.is_a?(Prism::SelfNode)

          @calls.fetch([file, part.location.start_line, part.name.to_s], []).each do |call|
            call.reached.each do |target|
              next unless seen.add?(target)

              source, definition = @defs[target]
              next unless source && definition

              value = definition.body
              pending << [value, source] if value
            end
          end
        end
      end
      false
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
      when Prism::InstanceVariableOrWriteNode
        # The enclosing method checks the inputs of memo assignments.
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
