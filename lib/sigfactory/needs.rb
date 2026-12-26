# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "class_checks"
require_relative "library_places"
require_relative "rests"
require_relative "trees"

module Sigfactory
  # What the body of a method surely asks of each of its parameters. It is
  # pure: Ruby texts and what each call reaches in, the needs of each
  # parameter out. It knows Prism and nothing of the checker, files, or
  # Rails. A need says "a run of this method calls `sessions` on the value",
  # and "the value is a User" only where the caller says so of a place that
  # the value is handed on to, or of a test that it passed (ClassChecks).
  #
  # A need holds for every run of the body that ends without an exception.
  # So it is what all the ways out of the body have in common: the normal
  # end, each `return`, each `throw`, and each place that may run the block of
  # the caller, where a `break` ends the call. A way that ends with `raise` asks
  # for nothing, since no such run ends. A value that has not the methods of
  # a need therefore raises, or meets an exception first.
  #
  # The body is read three times for a parameter: once for a value that is
  # neither nil nor false, once for nil, once for false. `return unless x`
  # then leaves the first alone, and nil may pass where the body asks it for
  # nothing that nil does not answer.
  class Needs
    # One parameter's needs. value, null, and falsy hold the methods that a
    # run calls on it when it is a plain value, nil, or false, each with
    # whether the call comes before any call that is on something else
    # ("first"): only then does nothing else end the run ahead of it. uses
    # names what else the body does with the parameter, for a report.
    Need = Data.define(
      :value, #: Hash[String, bool]
      :null, #: Hash[String, bool]
      :falsy, #: Hash[String, bool]
      :uses #: Array[Symbol]
    )

    # A parameter by its method's key ("::Shop#price", "::Shop.find") and
    # its place: the index of a positional one, the name of a keyword, or
    # that of a rest (Rests), where a need is one of each value in it.
    # @rbs!
    #   type place = Integer | String
    #   type key = [String, place]
    #   type targets = ^(String path, Prism::CallNode call) -> Array[String]
    #   type once = ^(String path, Prism::CallNode call) -> bool
    #   type takes = ^(Prism::CallNode call, Array[String] reached) -> Hash[place, [String, bool]]
    #   type tested = ^(Prism::node condition, bool truth, ^(Prism::node) -> bool holds) -> Array[Array[String]]

    # The three values a body is read for.
    READINGS = %i[value null falsy].freeze #: Array[Symbol]

    NOTHING = {} #: Hash[String, bool]

    # What stands ahead of a type among the names of methods: the type that
    # a place takes which the value is handed on to.
    WANTED = "=" #: String

    # Whether an ask is such a type. `==` and its like are names of methods.
    # @rbs ask: String
    #: (String) -> bool
    def self.wanted?(ask) = ask.start_with?(WANTED) && !%w[== === =~].include?(ask)

    # Calls that may end the run of the methods around them where a caller
    # goes on: `throw`, `Fiber.yield`, and the end of a thread.
    LEAVES = %i[throw yield exit exit! abort kill terminate].to_set.freeze #: Set[Symbol]

    # The exception that a transaction takes without a word.
    ROLLBACK = "Rollback" #: String

    # What a way through the body has asked so far. asked is nil on a way
    # that no run ends on. names holds the locals that hold the parameter.
    # quiet says that no call but the ones on the parameter ran before.
    # ended holds what a way that stopped had asked by then. passing holds the
    # variables that a second run of the method that wrote them may write
    # again, and stale the names that may hold another value since some code
    # has run: a read of one asks nothing for sure.
    class Way
      attr_accessor :asked #: Hash[String, bool]?
      attr_accessor :names #: Set[Symbol]
      attr_reader :quiet #: bool
      attr_accessor :stale #: Set[Symbol]
      attr_reader :passing #: Set[Symbol]
      attr_accessor :ended #: Hash[String, bool]

      # @rbs @quiet: bool

      #: (Hash[String, bool]? asked, Set[Symbol] names, bool quiet, ?Hash[String, bool] ended, ?passing: Set[Symbol], ?stale: Set[Symbol]) -> void
      def initialize(asked, names, quiet, ended = NOTHING, passing: Set.new, stale: Set.new)
        @asked = asked
        @names = names
        @quiet = quiet
        @ended = ended
        @passing = passing
        @stale = stale
      end

      #: () -> Way
      def copy = Way.new(@asked&.dup, @names.dup, @quiet, @ended, passing: @passing, stale: @stale.dup)

      # Code that the text does not show may have run, the parameter's own
      # methods aside.
      #: (bool value) -> bool
      def quiet=(value)
        stir unless value
        @quiet = value
      end

      # Some code has run, and may have run the method that stores again.
      #: () -> void
      def stir
        @stale |= @names & @passing
      end

      #: () -> bool
      def ended? = @asked.nil?

      # A run may end here, ahead of whatever another way asks later.
      #: () -> void
      def stop
        @ended = @asked || @ended
        @asked = nil
        @quiet = false
      end

      # What two ways that meet both asked.
      #: (Way other) -> Way
      def meet(other)
        names = @names & other.names
        mine, others = @asked, other.asked
        quiet = @quiet && other.quiet
        return Way.new(others && first_of(others, @ended), other.names.dup, quiet, Needs.common([@ended, other.ended]), passing: @passing, stale: other.stale.dup) unless mine
        return Way.new(first_of(mine, other.ended), @names.dup, quiet, passing: @passing, stale: @stale.dup) unless others

        Way.new(Needs.common([mine, others]), names, quiet, passing: @passing, stale: @stale | other.stale)
      end

      private

      # What a way asked, beside one that ended by itself: a run that took
      # the other way ended ahead of what only this one asks.
      #: (Hash[String, bool] asked, Hash[String, bool] ended) -> Hash[String, bool]
      def first_of(asked, ended) = asked.to_h { |name, first| [name, first && ended.key?(name)] }
    end

    # Reads one def's body for one parameter and one of the three values.
    class Reading
      # @rbs @reading: Symbol
      # @rbs @passed: ^(Prism::CallNode, ^(Prism::node) -> bool) -> [Hash[String, bool], Set[String]]
      # @rbs @told: ^(Prism::CallNode) -> bool
      # @rbs @replaced: ^(Symbol) -> bool
      # @rbs @listed: ^(Symbol) -> bool
      # @rbs @apart: ^(String) -> bool
      # @rbs @once: ^(Prism::CallNode) -> bool
      # @rbs @held: Set[Symbol]
      # @rbs @given: bool
      # @rbs @ends: Array[Way]
      # @rbs @flags: Hash[Symbol, bool]
      # @rbs @jumps: Array[Way]
      # @rbs @shared: Set[Symbol]
      # @rbs @uses: Rests::Uses?
      # @rbs @leaving: Set[Symbol]
      # @rbs @through: Through?
      # @rbs @block: Symbol?
      # @rbs @tested: tested

      # The variables that hold the parameter on every run that ends.
      attr_reader :kept #: Set[Symbol]

      # The calls with no receiver that no run ends normally after.
      RAISES = %i[raise fail exit abort exit!].freeze #: Array[Symbol]

      # The calls on any value that run no code of the app, where the app
      # gives the name no method of its own.
      QUESTIONS = %i[! nil? equal? is_a? kind_of? instance_of? object_id].freeze #: Array[Symbol]

      # The nodes that run no code of anyone's: literals and reads.
      STILL = [
        Prism::ArgumentsNode, Prism::BackReferenceReadNode, Prism::ClassVariableReadNode, Prism::ConstantReadNode, Prism::FalseNode, Prism::FloatNode,
        Prism::ForwardingArgumentsNode, Prism::GlobalVariableReadNode, Prism::ImaginaryNode, Prism::InstanceVariableReadNode, Prism::IntegerNode, Prism::ItLocalVariableReadNode,
        Prism::LocalVariableReadNode, Prism::NilNode, Prism::NumberedReferenceReadNode, Prism::RationalNode, Prism::RegularExpressionNode, Prism::SelfNode,
        Prism::SourceEncodingNode, Prism::SourceFileNode, Prism::SourceLineNode, Prism::StringNode, Prism::SymbolNode, Prism::TrueNode,
        # Those whose parts all run, once, in order, and then no code.
        Prism::ArrayNode, Prism::AssocNode, Prism::ElseNode, Prism::HashNode, Prism::ImplicitNode, Prism::InstanceVariableWriteNode, Prism::KeywordHashNode, Prism::ParenthesesNode, Prism::StatementsNode
      ].freeze #: Array[singleton(Prism::Node)]

      # Those whose parts all run, once, in order, and that may then call
      # something the text does not show, such as a conversion.
      CALLING = [
        Prism::AssocSplatNode, Prism::ClassVariableWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::ConstantPathNode, Prism::EmbeddedStatementsNode, Prism::EmbeddedVariableNode,
        Prism::ForwardingSuperNode, Prism::GlobalVariableWriteNode, Prism::GlobalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InterpolatedStringNode,
        Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode, Prism::MatchWriteNode, Prism::MultiWriteNode, Prism::RangeNode, Prism::SplatNode, Prism::SuperNode,
        Prism::XStringNode, Prism::YieldNode
      ].freeze #: Array[singleton(Prism::Node)]

      # Those of them that may run the block that the caller gave.
      RUNNING = [Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode].freeze #: Array[singleton(Prism::Node)]

      # Those that take their value only where the variable is empty, or
      # only where it is not.
      MAYBE = [
        Prism::ClassVariableAndWriteNode, Prism::ClassVariableOrWriteNode, Prism::GlobalVariableAndWriteNode, Prism::GlobalVariableOrWriteNode,
        Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOrWriteNode
      ].freeze #: Array[singleton(Prism::Node)]

      # What the ways that were read ask, all of them together: a run may
      # take a way that asks none of it.
      attr_reader :some #: Set[String]

      # @rbs reading: Symbol -- one of READINGS
      # @rbs passed: ^(Prism::CallNode, ^(Prism::node) -> bool) -> [Hash[String, bool], Set[String]] -- what the methods that a call reaches ask of the parameter, on every way and on some
      # @rbs replaced: ^(Symbol) -> bool -- whether the app may give the name a method of its own
      # @rbs listed: ^(Symbol) -> bool -- the same for a method of the list or the hash that a rest is
      # @rbs once: ^(Prism::CallNode) -> bool -- whether the call runs its block once, before it returns
      # @rbs flags: Hash[Symbol, bool] -- the truth of the other parameters that is known
      # @rbs through: Through? -- how the def goes on through the variables that keep the parameter
      # @rbs told: ^(Prism::CallNode) -> bool -- whether a test has told the class of the parameter before a call on it
      # @rbs uses: Rests::Uses? -- what the def does with each value, where the parameter is a rest
      # @rbs leaving: Set[Symbol] -- the names of the methods that may end a loop around them
      # @rbs apart: ^(String) -> bool -- whether a constant is a class of exceptions that a missing method raises none of
      # @rbs tested: tested -- the classes, or nil, that a value has where a condition came out so
      #: (Symbol reading, ^(Prism::CallNode, ^(Prism::node) -> bool) -> [Hash[String, bool], Set[String]] passed, ^(Symbol) -> bool replaced, ^(Prism::CallNode) -> bool once, ?listed: ^(Symbol) -> bool, ?flags: Hash[Symbol, bool], ?told: ^(Prism::CallNode) -> bool, ?uses: Rests::Uses?, ?leaving: Set[Symbol], ?through: Through?, ?apart: ^(String) -> bool, ?tested: tested) -> void
      def initialize(reading, passed, replaced, once, listed: replaced, flags: {}, told: ->(_) { false }, uses: nil, leaving: LEAVES, through: nil, apart: ->(_) { false }, tested: ->(_, _, _) { [] })
        @tested = tested
        @uses = uses
        @apart = apart
        @leaving = leaving
        @reading = reading
        @passed = passed
        @replaced = replaced
        @listed = listed
        @once = once
        @flags = flags
        @told = told
        @some = Set.new
        @through = through
        @kept = Set.new
        @ends = [] #: Array[Way]
        @jumps = [] #: Array[Way]
        @shared = Set.new #: Set[Symbol]
        @block = nil
        @held = Set.new #: Set[Symbol]
        @given = false
      end

      # @rbs definition: Prism::DefNode
      # @rbs name: Symbol
      #: (Prism::DefNode definition, Symbol name) -> Hash[String, bool]
      def of(definition, name)
        # A block that writes a local may run at any later call, so such a
        # name never holds the parameter for sure.
        @shared = Needs.written_in_blocks(definition)
        @block = definition.parameters&.block&.then { _1.name if _1.is_a?(Prism::BlockParameterNode) }
        # No local holds a value of a rest but the parameter of a loop over it.
        way = Way.new({}, @uses ? Set.new : Set[name] - @shared, true, passing: @through&.passing || Set.new)
        @held = way.names.dup
        # A default runs only where no argument came, so it asks nothing for
        # sure, but it may write the parameter and may end the run.
        defaults = (definition.parameters&.optionals || []) + (definition.parameters&.keywords || [])
        defaults.each do |parameter|
          next unless parameter.is_a?(Prism::OptionalParameterNode) || parameter.is_a?(Prism::OptionalKeywordParameterNode)

          lose(parameter.value, way) unless plain?(parameter.value)
        end
        read(definition.body, way)
        ended = (@ends + [way]).reduce { |one, other| one.meet(other) }
        @kept = variables(ended)
        asked = ended.asked || {}
        # An ensure may end in a throw, in place of the exception that a
        # missing method raised, so there is no telling how the run ends.
        Needs.ensured(definition).any? { Needs.escapes?(_1) } ? asked.transform_values { false } : asked
      end

      private

      #: (Prism::node? node, Way way) -> void
      def read(node, way)
        return if node.nil? || way.ended?
        return read_stored(node, way) if @through&.stored&.written(node)&.any?
        return read_other(node, way) if @through&.loose&.any? && Needs.variable_written(node)&.then { written(node).include?(_1) }

        if STILL.any? { node.is_a?(_1) }
          @ends << way.copy if node.is_a?(Prism::ForwardingArgumentsNode) || (node.is_a?(Prism::LocalVariableReadNode) && node.name == @block)
          read_children(node, way)
          # A constant may load its file, and a hash asks a key for its hash.
          way.stir if node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::HashNode) && !node.elements.all? { _1.is_a?(Prism::AssocNode) && plain_key?(_1.key) })
          return
        end

        if CALLING.any? { node.is_a?(_1) }
          read_children(node, way)
          # `"#{x}"` calls to_s.
          @some << "to_s" if node.is_a?(Prism::EmbeddedStatementsNode) && (last = node.statements&.body&.last) && holds?(last, way)
          way.names -= written(node)
          way.quiet = false
          # The block of the caller may leave with a `break`.
          @ends << way.copy if RUNNING.any? { node.is_a?(_1) }
          return
        end
        if MAYBE.any? { node.is_a?(_1) }
          other = way.copy
          read_children(node, other)
          become(way, way.meet(other))
          way.quiet = false
          return
        end

        case node
        when Prism::InterpolatedRegularExpressionNode
          # With /o the parts run once in the life of the process.
          node.once? ? lose(node, way) : read_children(node, way)
          way.quiet = false
        when Prism::LambdaNode
          # It may run at any later call, where a throw leaves the method.
          @ends << way.copy if throws?(node)
          way.names -= written(node)
        when Prism::IfNode then branch(node.predicate, node.statements, node.subsequent, way)
        when Prism::UnlessNode then branch(node.predicate, node.else_clause, node.statements, way)
        when Prism::AndNode then read_either(node, true, way)
        when Prism::OrNode then read_either(node, false, way)
        when Prism::WhileNode, Prism::UntilNode
          # `begin ... end while x.y` runs the body first, which may leave.
          node.begin_modifier? ? lose(node, way) : read_loop(node, node.predicate, node.statements, way)
        when Prism::ForNode then read_loop(node, node.collection, node.statements, way)
        when Prism::CaseNode then read_case(node, way)
        when Prism::CaseMatchNode then read_patterns(node, way)
        when Prism::BeginNode then read_begin(node, way)
        when Prism::RescueModifierNode then read_rescued(node, way)
        when Prism::ReturnNode then read_children(node, way); leave(way)
        when Prism::BreakNode, Prism::NextNode
          read_children(node, way)
          jump(way)
        when Prism::RedoNode, Prism::RetryNode
          # The body runs again, with another value where the name was written
          # since, so what it asks then says nothing of the parameter.
          way.names == @held && !@given ? jump(way) : leave(way)
        when Prism::LocalVariableWriteNode then read(node.value, way); give(node.name, holds?(node.value, way), way, stale: stale?(node.value, way))
        when Prism::LocalVariableOperatorWriteNode
          held = way.names.include?(node.name)
          read(node.value, way)
          held && ask(node.binary_operator, way, sure: !way.stale.include?(node.name))
          way.quiet = false unless held
          give(node.name, false, way)
        when Prism::LocalVariableOrWriteNode then read_kept(node, @reading == :value, way)
        when Prism::LocalVariableAndWriteNode then read_kept(node, @reading != :value, way)
        when Prism::MatchRequiredNode, Prism::MatchPredicateNode
          read(node.value, way)
          lose(node.pattern, way)
        when Prism::CallNode then read_call(node, way)
        when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode
          read_updated(node, node.read_name, node.write_name, node.safe_navigation?, [], way)
        when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode
          read_updated(node, :[], :[]=, false, node.arguments&.arguments || [], way)
        else lose(node, way)
        end
      end

      # A write that keeps the parameter in a variable, among others of the
      # same line it may be. No code of anyone's runs where the values are
      # still and only variables take them.
      #: (Prism::node node, Way way) -> void
      def read_stored(node, way)
        stores = @through&.stored&.written(node) || []
        held = stores.select { |_, value| holds?(value, way) }.map { |name, value| [name, stale?(value, way)] } #: Array[[Symbol, bool]]
        node.is_a?(Prism::MultiWriteNode) ? read(node.value, way) : read_children(node, way)
        return if way.ended?

        way.names -= written(node)
        way.quiet = false if node.is_a?(Prism::MultiWriteNode) && !node.lefts.all? { _1.is_a?(Prism::InstanceVariableTargetNode) }
        # Another value may be in the variable now.
        stores.each { |name, _| give(name, false, way) }
        held.each { |name, stale| give(name, true, way, stale:) }
      end

      # A write that may leave another value in a variable that held the
      # parameter so far.
      #: (Prism::node node, Way way) -> void
      def read_other(node, way)
        read_children(node, way) if node.is_a?(Prism::InstanceVariableWriteNode)
        lose(node, way) unless way.ended?
      end

      # The variables among the names that hold the parameter.
      #: (Way way) -> Set[Symbol]
      def variables(way) = way.names.select { _1.start_with?("@") }.to_set

      #: (Prism::node node, Way way) -> void
      def read_children(node, way) = node.compact_child_nodes.each { read(_1, way) }

      # The run ends here with no exception.
      #: (Way way) -> void
      def leave(way)
        return if way.ended?

        @ends << way.copy
        way.stop
      end

      # The block ends here, and the method goes on after the call that
      # took the block.
      #: (Way way) -> void
      def jump(way)
        return if way.ended?

        @jumps << way.copy
        way.stop
      end

      #: (Way way, Way other) -> void
      def become(way, other)
        way.asked = other.asked
        way.names = other.names
        way.quiet = other.quiet
        way.ended = other.ended
        # Set after quiet, which makes more of them stale.
        way.stale = other.stale
      end

      #: (Prism::node predicate, Prism::node? yes, Prism::node? no, Way way) -> void
      def branch(predicate, yes, no, way)
        known = truth(predicate, way)
        first = read_condition(predicate, way)
        return if way.ended?
        return read(known ? yes : no, way) unless known.nil?

        part(predicate, first, way, ->(each) { read(yes, each) }, ->(each) { read(no, each) }, still: yes.nil? || no.nil?)
      end

      # Reads a condition, and says whether what it settles of the class comes
      # ahead of anything that may end the run. One that only asks for
      # classes runs no code of anyone's.
      #: (Prism::node condition, Way way) -> bool
      def read_condition(condition, way)
        quiet, stale = way.quiet, way.stale.dup
        read(condition, way)
        return false if way.ended? || !ClassChecks.plain?(condition)

        way.stale = stale
        way.quiet = quiet
      end

      # The two ways after a condition, for each truth of it. Where one of
      # them ends, each run that goes on took the other one, so it holds what
      # the condition says of the class there: a User behind
      # `raise unless User === x`.
      # @rbs condition: Prism::node
      # @rbs first: bool
      # @rbs way: Way
      # @rbs yes: ^(Way) -> void
      # @rbs no: ^(Way) -> void
      # @rbs still: bool -- whether one of the two does nothing
      #: (Prism::node, bool, Way, ^(Way) -> void, ^(Way) -> void, still: bool) -> void
      def part(condition, first, way, yes, no, still:)
        settled = [true, false].to_h { |truth| [truth, settled(condition, truth, way)] }
        other = way.copy
        yes.call(way)
        no.call(other)
        went = !way.ended?
        one = way.ended? != other.ended?
        become(way, way.meet(other))
        return unless one

        settled.fetch(went).each { |type| way.asked&.store(type, first || way.asked&.fetch(type, false) || false) }
        way.quiet = true if first && still
      end

      # The classes that the parameter surely has where a condition came out
      # so. nil and false are read apart: where they pass, nothing is asked.
      #: (Prism::node condition, bool truth, Way way) -> Array[String]
      def settled(condition, truth, way)
        return [] if written(condition).intersect?(way.names)

        found = @tested.call(condition, truth, ->(node) { holds?(node, way) && !stale?(node, way) })
        found.filter_map do |types|
          next if @reading == :null && types.include?(ClassChecks::NIL)

          classes = types - [ClassChecks::NIL]
          classes.first if classes.one?
        end
      end

      # @rbs goes_on: bool -- the truth of the left side that reads the right
      #: (Prism::AndNode | Prism::OrNode node, bool goes_on, Way way) -> void
      def read_either(node, goes_on, way)
        known = truth(node.left, way)
        first = read_condition(node.left, way)
        return if way.ended? || known == !goes_on
        return read(node.right, way) if known == goes_on

        right = ->(truth) { ->(each) { read(node.right, each) if goes_on == truth } } #: ^(bool) -> ^(Way) -> void
        part(node.left, first, way, right.call(true), right.call(false), still: true)
      end

      # `x ||= value` writes only where x holds nothing.
      #: (Prism::LocalVariableOrWriteNode | Prism::LocalVariableAndWriteNode node, bool kept, Way way) -> void
      def read_kept(node, kept, way)
        if way.names.include?(node.name) && !way.stale.include?(node.name)
          return if kept

          read(node.value, way)
          give(node.name, false, way)
        else
          other = way.copy
          read(node.value, other)
          become(way, way.meet(other))
          give(node.name, way.stale.include?(node.name) && way.names.include?(node.name), way, stale: true)
        end
      end

      # A body that may run no time at all.
      #: (Prism::node node, Prism::node head, Prism::node? body, Way way) -> void
      def read_loop(node, head, body, way)
        way.names -= written(node)
        read(head, way)
        read(body, way.copy) unless way.ended?
        way.quiet = false
      end

      #: (Prism::CaseNode node, Way way) -> void
      def read_case(node, way)
        read(node.predicate, way)
        ways = node.conditions.map do |condition|
          condition.conditions.each_with_index do |test, index|
            # Only the first test is sure to run.
            index.zero? ? read(test, way) : lose(test, way)
          end
          way.quiet = false if node.predicate
          way.copy.tap { read(condition.statements, _1) }
        end
        read(node.else_clause, way)
        become(way, ways.reduce(way) { |one, other| one.meet(other) })
      end

      #: (Prism::CaseMatchNode node, Way way) -> void
      def read_patterns(node, way)
        read(node.predicate, way)
        way.quiet = false
        ways = node.conditions.map do |condition|
          way.names -= written(condition.pattern)
          way.copy.tap { read(condition.statements, _1) }
        end
        # With no else, a value that no pattern takes raises.
        node.else_clause ? read(node.else_clause, way) : way.stop
        become(way, ways.reduce(way) { |one, other| one.meet(other) })
      end

      # A rescue is reached from any place of the body it guards, so what
      # that body asked counts only on the way that ends it.
      #: (Prism::BeginNode node, Way way) -> void
      def read_begin(node, way)
        before = way.copy
        before.names -= written(node)
        before.quiet = false
        first = opening(node.statements)
        read(node.statements, way)
        read(node.else_clause, way)
        rescues(node.rescue_clause).each do |clause|
          other = before.copy
          # What lands here came out of that call or came later, and no missing
          # method raises it: so the value had the method. A method that gets
          # the value may raise anything for it, so only a call on it counts.
          read(first, other) if first && taken?(clause) && asks?(first, other)
          read_children(clause, other) if clause.exceptions.empty?
          clause.exceptions.each { read(_1, other) }
          read(clause.statements, other)
          become(way, way.meet(other))
        end
        ensured = node.ensure_clause&.statements or return
        # An ensure that leaves by itself drops the exception.
        @ends << before.copy if leaves?(ensured)
        read(ensured, way)
      end

      # Whether a call asks the value alone, and hands it to nothing.
      #: (Prism::CallNode call, Way way) -> bool
      def asks?(call, way)
        receiver = call.receiver
        return false unless receiver && holds?(receiver, way)

        (call.arguments&.arguments || []).none? { reads?(_1, way.names) }
      end

      # Whether a part of the code reads one of the names.
      #: (Prism::node node, Set[Symbol] names) -> bool
      def reads?(node, names)
        return names.include?(node.name) if node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::InstanceVariableReadNode)

        node.compact_child_nodes.any? { reads?(_1, names) }
      end

      # Whether a clause takes only classes that a missing method raises none of.
      #: (Prism::RescueNode clause) -> bool
      def taken?(clause) = clause.exceptions.any? && clause.exceptions.all? { constant?(_1) && @apart.call(_1.slice.delete_prefix("::")) }

      # The first call of a part that runs, where nothing runs ahead of it: an
      # exception of the part comes from this call or from what follows.
      #: (Prism::node? node) -> Prism::CallNode?
      def opening(node)
        case node
        when Prism::StatementsNode then opening(node.body.first)
        when Prism::ParenthesesNode then opening(node.body)
        when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode then opening(node.predicate)
        when Prism::AndNode, Prism::OrNode then opening(node.left)
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then opening(node.value)
        when Prism::CallNode
          receiver = node.receiver
          return opening(receiver) unless receiver.nil? || still?(receiver)

          node if !receiver.nil? && !node.safe_navigation? && (node.arguments.nil? || still?(node.arguments)) && node.block.nil?
        end
      end

      #: (Prism::node node) -> bool
      def still?(node) = STILL.any? { node.is_a?(_1) } && node.compact_child_nodes.all? { still?(_1) }

      #: (Prism::node node) -> bool
      def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

      # A rescue and the ones written after it.
      #: (Prism::RescueNode? clause) -> Array[Prism::RescueNode]
      def rescues(clause) = clause.nil? ? [] : [clause] + rescues(clause.subsequent)

      #: (Prism::RescueModifierNode node, Way way) -> void
      def read_rescued(node, way)
        other = way.copy
        other.names -= written(node)
        other.quiet = false
        read(node.expression, way)
        read(node.rescue_expression, other)
        become(way, way.meet(other))
      end

      #: (Prism::CallNode node, Way way) -> void
      def read_call(node, way)
        return read_each(node, way) if @uses&.loops&.key?(node) || @uses&.asks&.key?(node)
        # Ruby's own reader of a variable runs no code of anyone's.
        return if @through && holds?(node, way)

        receiver = node.receiver
        read(receiver, way)
        return if way.ended?

        own = !receiver.nil? && holds?(receiver, way)
        sure = own && !receiver.nil? && !stale?(receiver, way)
        if node.safe_navigation?
          return if sure && @reading == :null

          unless sure
            @some << node.name.to_s if own
            return read_unsure(node, way)
          end
        end
        block = node.block
        (node.arguments&.arguments || []).each { read(_1, way) }
        @ends << way.copy if block.is_a?(Prism::BlockArgumentNode) && block.expression.nil? && !way.ended?
        if block.is_a?(Prism::BlockArgumentNode) && (value = block.expression)
          read(value, way)
          ask(:to_proc, way, sure: !stale?(value, way)) if holds?(value, way) && @reading != :null
          # Any other value may have a to_proc of its own.
          way.quiet = false unless value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::NilNode)
        end
        return if way.ended?

        if receiver.nil? && RAISES.include?(node.name) && !@replaced.call(node.name)
          way.quiet = false
          return node.arguments&.slice.to_s.include?(ROLLBACK) ? jump(way) : way.stop
        end
        if node.name == :throw
          return leave(way) if receiver.nil? && !@replaced.call(:throw)

          @ends << way.copy
        end

        if own
          ask(node.name, way, on: node, sure:)
        else
          fresh = ->(argument) { holds?(argument, way) && !stale?(argument, way) } #: ^(Prism::node) -> bool
          asked, = @passed.call(node, fresh)
          some = @passed.call(node, ->(argument) { holds?(argument, way) }).last
          through = @through&.asks&.call(node, variables(way) - way.stale, fresh) || NOTHING
          asked.each { |name, first| ask(name.to_sym, way, first:) }
          through.each { |name, first| ask(name.to_sym, way, first:) }
          @some.merge(some)
          way.quiet = false
        end
        return unless block.is_a?(Prism::BlockNode)

        !@replaced.call(node.name) && @once.call(node) ? read_once(block, way) : read_block(block, way)
      end

      # A call that runs its block once for each value of the rest, or calls
      # one method on each. What every way through the block asks, a run that
      # goes on after the call has asked of all of them. A block that may
      # leave by itself does so ahead of the values after it. A block that
      # runs for another value first may end the run, so nothing comes first.
      #: (Prism::CallNode node, Way way) -> void
      def read_each(node, way)
        block = node.block
        way.quiet = false
        return read_block(block, way) if block.is_a?(Prism::BlockNode) && (@listed.call(node.name) || stops?(block))

        asked = {} #: Hash[String, bool]
        if block.is_a?(Prism::BlockNode)
          inside = Way.new({}, Set[@uses&.loops&.fetch(node)].compact.to_set - Needs.written_in_blocks(block), false)
          around = @jumps
          @jumps = [] #: Array[Way]
          read(block.body, inside)
          asked = @jumps.reduce(inside) { |one, other| one.meet(other) }.asked || asked
          @jumps = around
          way.names -= written(block)
        elsif (name = @uses&.asks&.fetch(node))
          asked = { name.to_s => false } unless @listed.call(node.name) || (!block.nil? && @listed.call(:to_proc)) || (name == :to_proc && @reading == :null)
          @some << name.to_s
        end
        asked.each_key { |each| way.asked&.store(each, way.asked&.fetch(each, false) || false) }
      end

      # Whether a block may end the call that runs it, or run its body again.
      #: (Prism::node node) -> bool
      def stops?(node)
        case node
        when Prism::ReturnNode, Prism::BreakNode, Prism::RedoNode, Prism::RetryNode then true
        when Prism::CallNode then @leaving.include?(node.name) || node.compact_child_nodes.any? { stops?(_1) }
        when Prism::DefNode then false
        else node.compact_child_nodes.any? { stops?(_1) }
        end
      end

      # `other&.m(...)` may not run at all.
      #: (Prism::CallNode node, Way way) -> void
      def read_unsure(node, way)
        other = way.copy
        read_children(node, other)
        become(way, way.meet(other))
        way.quiet = false
      end

      # A block runs any number of times, at once or later. What it asks is
      # not sure, but a `return` in it ends the method.
      #: (Prism::BlockNode node, Way way) -> void
      def read_block(node, way)
        way.names -= written(node)
        way.quiet = false
        inside = way.copy
        # Another object's variables may stand in a block.
        inside.names -= node.locals + variables(way).to_a
        read(node.body, inside)
      end

      # A block that runs once before the call returns, as the statements
      # around it do. A `next` or a `break` in it goes on after the call.
      #: (Prism::BlockNode node, Way way) -> void
      def read_once(node, way)
        hidden = way.names & node.locals
        way.names -= node.locals
        around = @jumps
        @jumps = [] #: Array[Way]
        read(node.body, way)
        become(way, @jumps.reduce(way) { |one, other| one.meet(other) })
        way.names |= hidden
        way.quiet = false
        @jumps = around
      end

      # `x.count += 1`, `x[:a] ||= 1`: the reader runs, then maybe the writer.
      #: (untyped node, Symbol reader, Symbol writer, bool safe, Array[Prism::node] arguments, Way way) -> void
      def read_updated(node, reader, writer, safe, arguments, way)
        read(node.receiver, way)
        return if way.ended?

        own = !node.receiver.nil? && holds?(node.receiver, way)
        still = own && !stale?(node.receiver, way)
        return if safe && still && @reading == :null

        arguments.each { read(_1, way) }
        ask(reader, way, sure: still) if own
        way.quiet = false unless own
        sure = node.is_a?(Prism::CallOperatorWriteNode) || node.is_a?(Prism::IndexOperatorWriteNode)
        other = way.copy
        read(node.value, other)
        ask(writer, other, sure: still) if own
        become(way, sure ? other : way.meet(other))
        way.quiet = false
      end

      # A part that may run or not, in an order that is not followed, and
      # that may call anything: only what it takes away counts.
      #: (Prism::node node, Way way) -> void
      def lose(node, way)
        way.names -= written(node)
        way.quiet = false
        @ends << way.copy if leaves?(node)
      end

      # sure says that the value is the parameter's, and not maybe another one
      # that a variable holds by now.
      #: (Symbol name, Way way, ?first: bool, ?on: Prism::CallNode?, ?sure: bool) -> void
      def ask(name, way, first: true, on: nil, sure: true)
        asked = way.asked or return
        asked[name.to_s] ||= first && way.quiet if sure
        way.stir unless QUESTIONS.include?(name) && !@replaced.call(name)
        # What follows a test of the class is asked of that class alone.
        @some << name.to_s unless on && @told.call(on)
      end

      #: (Symbol name, bool held, Way way, ?stale: bool) -> void
      def give(name, held, way, stale: false)
        @given ||= held
        held && !@shared.include?(name) ? way.names.add(name) : way.names.delete(name)
        stale ? way.stale.add(name) : way.stale.delete(name)
      end

      # Whether a value that holds the parameter may be another one by now.
      #: (Prism::node node, Way way) -> bool
      def stale?(node, way)
        return false if way.stale.empty?

        case node
        when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then way.stale.include?(node.name)
        when Prism::CallNode then !(name = @through&.reader&.call(node)).nil? && way.stale.include?(name)
        when Prism::ParenthesesNode, Prism::StatementsNode, Prism::OrNode, Prism::AndNode then node.compact_child_nodes.any? { stale?(_1, way) }
        else false
        end
      end

      # Whether a key of a hash is one whose hash is Ruby's own.
      #: (Prism::node node) -> bool
      def plain_key?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) || node.is_a?(Prism::IntegerNode)

      #: (Prism::node node, Way way) -> bool
      def holds?(node, way)
        case node
        when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then way.names.include?(node.name)
        when Prism::CallNode then !(name = @through&.reader&.call(node)).nil? && way.names.include?(name)
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.size == 1 && holds?(body.body.fetch(0), way)
        # `x || other` is x wherever x is neither nil nor false, and
        # `x && other` where it is one of them.
        when Prism::OrNode then @reading == :value && holds?(node.left, way)
        when Prism::AndNode then @reading != :value && holds?(node.left, way)
        else false
        end
      end

      # Whether a test holds for the value the body is read for: nil where
      # the text does not say.
      #: (Prism::node? node, Way way) -> bool?
      def truth(node, way)
        return nil if !node.nil? && stale?(node, way)

        case node
        when Prism::TrueNode then true
        when Prism::FalseNode, Prism::NilNode then false
        when Prism::LocalVariableReadNode then way.names.include?(node.name) ? @reading == :value : @flags[node.name]
        when Prism::InstanceVariableReadNode then way.names.include?(node.name) ? @reading == :value : nil
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.size == 1 ? truth(body.body.fetch(0), way) : nil
        when Prism::AndNode, Prism::OrNode
          return nil if written(node).intersect?(way.names)

          left, right = truth(node.left, way), truth(node.right, way)
          strong = node.is_a?(Prism::OrNode)
          return strong if left == strong || right == strong

          left.nil? || right.nil? ? nil : !strong
        when Prism::CallNode then @through && holds?(node, way) ? @reading == :value : call_truth(node, way)
        end
      end

      #: (Prism::CallNode node, Way way) -> bool?
      def call_truth(node, way)
        receiver = node.receiver or return nil
        return nil if @replaced.call(node.name) || stale?(receiver, way)

        if node.name == :! && node.arguments.nil?
          inner = truth(receiver, way)
          return inner.nil? ? nil : !inner unless inner == false && node.safe_navigation?

          # nil&.! gives nil, and false&.! gives true.
          return holds?(receiver, way) ? @reading != :null : nil
        end
        return nil unless holds?(receiver, way)
        return false if node.safe_navigation? && @reading == :null

        case node.name
        when :nil? then @reading == :null
        when :present? then @reading == :value ? nil : false
        when :blank? then @reading == :value ? nil : true
        when :presence then @reading == :value ? nil : false
        end
      end

      #: (Prism::node node) -> Set[Symbol]
      def written(node)
        loose = @through&.loose || Set.new
        loose.empty? ? Needs.written(node) : Needs.written(node) | (Needs.variables_written(node) & loose)
      end

      # A value that runs no code: a literal, or a read of a variable.
      #: (Prism::node node) -> bool
      def plain?(node) = STILL.any? { node.is_a?(_1) } && node.compact_child_nodes.all? { plain?(_1) }

      #: (Prism::node node) -> bool
      def throws?(node) = (node.is_a?(Prism::CallNode) && node.name == :throw) || node.compact_child_nodes.any? { throws?(_1) }

      #: (Prism::node node) -> bool
      def leaves?(node)
        return true if node.is_a?(Prism::ReturnNode) || node.is_a?(Prism::BreakNode) || node.is_a?(Prism::NextNode)
        return true if node.is_a?(Prism::CallNode) && node.name == :throw
        return false if node.is_a?(Prism::DefNode)

        node.compact_child_nodes.any? { leaves?(_1) }
      end
    end

    # How one def is read through the variables that keep its parameter
    # (Stored): stored knows the writes, reader the variable that a call on
    # self gives back, and asks what the methods that a call reaches ask of
    # the variables, where the call is on self or on the object just made.
    # passing holds the variables that code which runs may write again, and
    # loose those that the text may write another value to.
    Through = Data.define(
      :stored, #: Stored
      :reader, #: ^(Prism::CallNode) -> Symbol?
      :asks, #: ^(Prism::CallNode, Set[Symbol], ^(Prism::node) -> bool) -> Hash[String, bool]
      :passing, #: Set[Symbol]
      :loose #: Set[Symbol]
    )

    # The instance variable that a node writes.
    #: (Prism::node node) -> Symbol?
    def self.variable_written(node)
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableOrWriteNode,
           Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode then node.name
      end
    end

    # The instance variables that a part of a body writes.
    #: (Prism::node node) -> Set[Symbol]
    def self.variables_written(node)
      found = Set.new #: Set[Symbol]
      queue = [node] #: Array[Prism::node]
      while (current = queue.pop)
        next if current.is_a?(Prism::DefNode)

        name = variable_written(current)
        found << name unless name.nil?
        queue.concat(current.compact_child_nodes)
      end
      found
    end

    # The locals that a part of a body writes, in blocks and patterns too.
    #: (Prism::node node) -> Set[Symbol]
    def self.written(node)
      found = Set.new #: Set[Symbol]
      queue = [node] #: Array[Prism::node]
      while (current = queue.pop)
        case current
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode
          found << current.name
        when Prism::DefNode then next
        end
        queue.concat(current.compact_child_nodes)
      end
      found
    end

    # The ensures of a def, at any depth.
    #: (Prism::node node) -> Array[Prism::EnsureNode]
    def self.ensured(node)
      node.compact_child_nodes.flat_map { |each| each.is_a?(Prism::DefNode) ? [] : ensured(each) + (each.is_a?(Prism::EnsureNode) ? [each] : []) }
    end

    # Whether an ensure may leave by itself: by a jump, or in code it calls.
    #: (Prism::node? node) -> bool
    def self.escapes?(node)
      case node
      when nil, Prism::DefNode, Prism::LambdaNode then false
      when Prism::CallNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode, Prism::ReturnNode, Prism::BreakNode, Prism::NextNode then true
      else node.compact_child_nodes.any? { escapes?(_1) }
      end
    end

    # The locals of a def, or of a block, that a block or a lambda in it
    # writes.
    #: (Prism::DefNode | Prism::BlockNode node) -> Set[Symbol]
    def self.written_in_blocks(node)
      found = Set.new #: Set[Symbol]
      queue = node.compact_child_nodes #: Array[Prism::node]
      while (current = queue.pop)
        case current
        when Prism::DefNode then next
        when Prism::BlockNode, Prism::LambdaNode then found.merge(written(current) - current.locals)
        end
        queue.concat(current.compact_child_nodes)
      end
      found
    end

    # @rbs @targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs @once: ^(String, Prism::CallNode) -> bool
    # @rbs @replaced: ^(Symbol) -> bool
    # @rbs @listed: ^(Symbol) -> bool
    # @rbs @apart: ^(String) -> bool
    # @rbs @checks: ClassChecks?
    # @rbs @blank: ^(String) -> bool
    # @rbs @takes: ^(Prism::CallNode, Array[String]) -> Hash[place, [String, bool]]
    # @rbs @wants: ^(String, Prism::CallNode, Array[place]) -> Array[[String, bool]]
    # @rbs @looks: ^(Prism::CallNode) -> bool
    # @rbs @library: ^(String, place, Array[String]?) -> LibraryPlaces::Place?
    # @rbs @told: ^(String, Prism::CallNode, place?) -> bool
    # @rbs @asked: Hash[[String, place, Symbol], Hash[String, bool]]
    # @rbs @some: Hash[[String, place, Symbol], Set[String]]
    # @rbs @callers: Hash[String, Set[String]]
    # @rbs @uses: Hash[[String, Integer, String], Rests::Uses]
    # @rbs @bound: bool -- whether a text reads a frame through a block
    # @rbs @flagged: bool -- whether a text may have a list end with the keywords of a call
    # @rbs @leaving: Set[Symbol]
    # @rbs @stored: Stored?
    # @rbs @wanted: Hash[String, Set[Symbol]]
    # @rbs @fresh: Array[String]
    # @rbs @objects: Hash[String, [Array[String], Set[Symbol]]]
    # @rbs @left: Hash[[String, place, Symbol], Set[Symbol]]

    # A method of the app: its def, its file, and its key.
    Method = Data.define(
      :key, #: String
      :path, #: String
      :node #: Prism::DefNode
    )

    attr_reader :methods #: Hash[String, Array[Method]]

    # @rbs texts: Hash[String, String]
    # @rbs targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs once: ^(String, Prism::CallNode) -> bool -- whether the call runs its block once, before it returns
    # @rbs replaced: ^(Symbol) -> bool -- whether the app may give a name of Ruby's own a method of its own
    # @rbs listed: ^(Symbol) -> bool -- the same on an Array or a Hash of Ruby's own, as a rest is
    # @rbs others: Array[String] -- the app's texts that hold none of the methods
    # @rbs takes: ^(Prism::CallNode, Array[String]) -> Hash[place, [String, bool]] -- the class that a library raises without, for each place of a call that takes one, and nil and false beside it
    # @rbs wants: ^(String, Prism::CallNode, Array[place]) -> Array[[String, bool]] -- the types that the places of a call take, without nil, and whether they take it too (PassedOn)
    # @rbs library: ^(String, place, Array[String]?) -> LibraryPlaces::Place? -- what a method of Ruby or a library asks of the value at a place of a call that has one of the shapes
    # @rbs stored: Stored? -- the variables that keep a parameter of the methods of the same texts
    # @rbs told: ^(String, Prism::CallNode, place?) -> bool -- whether the checker knows a class for the receiver of a call, or for the argument at a place
    # @rbs apart: ^(String) -> bool -- whether a constant is a class of exceptions that a missing method raises none of
    # @rbs looks: ^(Prism::CallNode) -> bool -- whether a call only looks for its first argument in a hash (PlainHashes)
    # @rbs checks: ClassChecks? -- what a test of a value's class says of it
    # @rbs blank: ^(String) -> bool -- whether an object that runs a method may have no `raise` of Kernel's, as one of a class below BasicObject
    #: (Hash[String, String] texts, ^(String, Prism::CallNode) -> Array[String] targets, ?once: ^(String, Prism::CallNode) -> bool, ?replaced: ^(Symbol) -> bool, ?listed: ^(Symbol) -> bool, ?others: Array[String], ?takes: ^(Prism::CallNode, Array[String]) -> Hash[place, [String, bool]], ?wants: ^(String, Prism::CallNode, Array[place]) -> Array[[String, bool]], ?library: ^(String, place, Array[String]?) -> LibraryPlaces::Place?, ?told: ^(String, Prism::CallNode, place?) -> bool, ?stored: Stored?, ?apart: ^(String) -> bool, ?looks: ^(Prism::CallNode) -> bool, ?checks: ClassChecks?, ?blank: ^(String) -> bool) -> void
    def initialize(texts, targets, once: ->(_, _) { false }, replaced: ->(_) { false }, listed: replaced, others: [], takes: ->(_, _) { {} }, wants: ->(_, _, _) { [] }, library: ->(_, _, _) {}, told: ->(_, _, _) { false }, stored: nil, apart: ->(_) { false }, looks: ->(_) { false }, checks: nil, blank: ->(_) { false })
      @checks = checks
      @blank = blank
      @targets = targets
      @takes = takes
      @wants = wants
      @looks = looks
      @library = library
      @told = told
      @once = once
      @stored = stored
      @wanted = Hash.new { |hash, key| hash[key] = Set.new }
      @fresh = []
      @left = {}
      # A store is known by its node, so the defs are the ones it was read in.
      @methods = stored&.methods || Needs.defs(texts)
      @replaced = replaced
      @listed = listed
      @apart = apart
      @uses = {} #: Hash[[String, Integer, String], Rests::Uses]
      whole = texts.values + others
      @bound = whole.any? { Rests.binds?(_1) }
      @flagged = whole.any? { _1.include?("ruby2_keywords") }
      @leaving = leaving
      @asked = {} #: Hash[[String, place, Symbol], Hash[String, bool]]
      @objects = stored&.objects || {}
      # A class below may answer one of them itself.
      named = @objects.empty? ? {} : @methods.keys.group_by { _1.split("#", 2)[1] } #: Hash[String?, Array[String]]
      @objects.each_value { |keys, names| keys.each { |key| named.fetch(key.split("#", 2)[1], []).each { @wanted[_1].merge(names) } } }
      @some = {} #: Hash[[String, place, Symbol], Set[String]]
      settle
    end

    # What the runs of each public method ask of the variable that keeps a
    # parameter in every object an initialize has made, by the method's key,
    # and beside it what those that may answer in its place ask. nil where
    # not every run that ends keeps it.
    #: (String key, place place, Hash[String, Array[String]] families) -> Hash[String, Array[Hash[Symbol, Hash[String, bool]]?]]?
    def object(key, place, families)
      methods, = @objects[key]
      names = @left.fetch([key, place, :value], Set.new)
      return nil if methods.nil? || names.empty?

      methods.select { families.key?(_1) }.to_h { |each| [each, [each, *families.fetch(each)].map { through_object(_1, names) }] }
    end

    # What a method asks of variables that hold one value.
    #: (String key, Set[Symbol] names) -> Hash[Symbol, Hash[String, bool]]
    def through_object(key, names)
      READINGS.to_h do |reading|
        [reading, names.map { @asked.fetch([key, _1.to_s, reading], NOTHING) }.reduce(NOTHING) { |one, other| one.merge(other) { |_, a, b| a || b } }]
      end
    end

    # What the ways through the bodies ask of one parameter, whether or not
    # every run takes them. A part of a body that is not followed (`lose`)
    # may ask for more. nil where no def of the method takes the parameter.
    #: (String key, place place) -> Hash[Symbol, Set[String]]?
    def some(key, place)
      return nil unless @methods.key?(key)

      READINGS.to_h { |reading| [reading, @some.fetch([key, place, reading], Set.new)] }
    end

    # Why nothing is known of the values of a rest, nil where every read of
    # it is followed.
    #: (String key, place place) -> String?
    def unfollowed(key, place)
      @methods.fetch(key, []).each do |each|
        line = uses(each, place)&.lost or next
        return "the read of it at #{each.path}:#{line} may change it or hand it on whole, and sigfactory then follows no value in it"
      end
      nil
    end

    # The needs of one parameter, nil where no def of the method takes it.
    #: (String key, place place) -> Hash[Symbol, Hash[String, bool]]?
    def of(key, place)
      return nil unless @methods.key?(key)

      READINGS.to_h { |reading| [reading, @asked.fetch([key, place, reading], NOTHING)] }
    end

    # The needs of one parameter where another one, by its place, is known to
    # be true or false in a test. nil where a def of the method takes no such
    # parameters, or may hold something else in the other one's name.
    #: (String key, place place, place flag, bool truth) -> Hash[Symbol, Hash[String, bool]]?
    def given(key, place, flag, truth)
      names = beside(key, place, flag) or return nil
      READINGS.to_h do |reading|
        [reading, Needs.common(names.map { |definition, name, other| read(definition, name, reading, { other => truth }).first })]
      end
    end

    # What some way through the bodies asks of it there.
    #: (String key, place place, place flag, bool truth) -> Set[String]
    def some_given(key, place, flag, truth)
      (beside(key, place, flag) || []).flat_map { |definition, name, other| READINGS.flat_map { |reading| read(definition, name, reading, { other => truth }).last.to_a } }.to_set
    end

    # Whether a name may hold another value than the parameter's somewhere in
    # the def: a write, or a block that has a local of the name.
    #: (Prism::DefNode node, Symbol name) -> bool
    def self.rewritten?(node, name)
      queue = node.compact_child_nodes #: Array[Prism::node]
      while (current = queue.pop)
        case current
        when Prism::DefNode then next
        when Prism::BlockNode, Prism::LambdaNode then return true if current.locals.include?(name)
        end
        queue.concat(current.compact_child_nodes)
      end
      written(node.body || node).include?(name) || (!node.parameters.nil? && written(node.parameters).include?(name))
    end

    # The parameters of a def that hold one argument each, by their place.
    # With a required one after them, which argument an optional one gets
    # depends on how many a call passes.
    #: (Prism::DefNode node) -> Hash[place, Symbol]
    def self.places(node)
      parameters = node.parameters or return {}
      found = {} #: Hash[place, Symbol]
      leading = parameters.posts.empty? ? parameters.requireds + parameters.optionals : parameters.requireds
      leading.each_with_index do |parameter, index|
        case parameter
        when Prism::RequiredParameterNode, Prism::OptionalParameterNode then found[index] = parameter.name
        end
      end
      parameters.keywords.each do |parameter|
        found[parameter.name.to_s] = parameter.name
      end
      found
    end

    # Those, and the rests, whose needs are ones of each value they hold.
    #: (Prism::DefNode node) -> Hash[place, Symbol]
    def self.all_places(node) = places(node).merge(Rests.places(node))

    private

    # The defs of a method, each with the names of two parameters, nil where
    # one takes no such parameters or may write the second.
    #: (String key, place place, place flag) -> Array[[Method, Symbol, Symbol]]?
    def beside(key, place, flag)
      found = (@methods[key] || []).map do |definition|
        places = Needs.places(definition.node)
        name, other = places[place], places[flag]
        return nil if name.nil? || other.nil? || Needs.rewritten?(definition.node, other)

        [definition, name, other]
      end #: Array[[Method, Symbol, Symbol]]
      found unless found.empty?
    end

    # A callee's needs flow into its callers, so a method whose needs grew
    # has its callers read again. Every reading starts from needs that hold
    # and gives needs that hold, and no reading takes one away.
    #: () -> void
    def settle
      @callers = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[String, Set[String]]
      waiting = @methods.keys
      while (key = waiting.shift)
        changed = read_again(key)
        waiting.concat(@fresh.uniq - waiting)
        @fresh.clear
        waiting.concat(@callers[key].to_a - waiting) if changed
      end
    end

    # Reads the defs of a method, and says whether a parameter is asked for
    # more than before.
    #: (String key) -> bool
    def read_again(key)
      changed = false
      defs = @methods.fetch(key)
      places = defs.map { |each| Needs.all_places(each.node).merge(@wanted.fetch(key, Set.new).to_h { [_1.to_s, _1] }) }
      (places.first || {}).each do |place, _|
        next unless places.all? { _1.key?(place) }

        READINGS.each do |reading|
          found = defs.zip(places).map do |definition, held|
            name = held&.fetch(place)
            uses = uses(definition, place)
            next [NOTHING, Set.new] if name.nil? || uses&.lost

            asked, some = read(definition, name, reading, {}, uses)
            [uses && open_end?(definition, place) ? NOTHING : asked, some]
          end #: Array[[Hash[String, bool], Set[String]]]
          common = Needs.common(found.map(&:first))
          some = found.map(&:last).reduce(Set.new) { |all, each| all | each }
          next if common == @asked.fetch([key, place, reading], NOTHING) && some == @some.fetch([key, place, reading], Set.new)

          @asked[[key, place, reading]] = common
          @some[[key, place, reading]] = some
          changed = true
        end
      end
      changed
    end

    #: (Method definition, Symbol name, Symbol reading, Hash[Symbol, bool] flags, ?Rests::Uses? uses) -> [Hash[String, bool], Set[String]]
    def read(definition, name, reading, flags, uses = nil)
      through = uses ? nil : through(definition, reading)
      handed = lambda do |call, holds|
        asked, some = passed(definition, call, holds, reading), sometimes(definition, call, holds, reading)
        next [asked, some] unless uses&.splats&.key?(call)

        all, more = spread(definition, call, name, reading)
        [asked.merge(all) { |_, a, b| a || b }, some | more]
      end #: ^(Prism::CallNode, ^(Prism::node) -> bool) -> [Hash[String, bool], Set[String]]
      replaced = @blank.call(definition.key) ? ->(name) { Reading::RAISES.include?(name) || @replaced.call(name) } : @replaced #: ^(Symbol) -> bool
      reader = Reading.new(reading, handed, replaced, ->(call) { @once.call(definition.path, call) }, listed: @listed, flags:, told: ->(call) { @told.call(definition.path, call, nil) }, uses:, leaving: @leaving, through:, apart: @apart,
                                                                                                                                             tested: ->(condition, truth, holds) { @checks&.told(definition.path, definition.node, condition, truth, &holds) || [] })
      asked = reader.of(definition.node, name)
      leave(definition, name, reading, reader.kept) if through
      [asked, reader.some | (uses ? Set.new : kept_some(definition, name, reading))]
    end

    # The variables that each run of a method which ends has put a parameter
    # in, by the parameter's place. They do not grow with what is asked.
    #: (Method definition, Symbol name, Symbol reading, Set[Symbol] kept) -> void
    def leave(definition, name, reading, kept)
      return if name.start_with?("@") || definition.node.name != :initialize || @methods.fetch(definition.key).size > 1

      place = Needs.places(definition.node).key(name) or return
      spot = [definition.key, place, reading] #: [String, place, Symbol]
      return if @left.key?(spot)

      @left[spot] = kept
      @fresh.concat(@callers[definition.key].to_a)
    end

    # What some method of the class asks of a variable that the def puts the
    # parameter in.
    #: (Method definition, Symbol name, Symbol reading) -> Set[String]
    def kept_some(definition, name, reading)
      all = Set.new #: Set[String]
      (@stored&.keepers(definition, name) || []).each do |defs, variable|
        defs.each do |each|
          @callers[each.key] << definition.key
          @fresh << each.key if @wanted[each.key].add?(variable)
          all.merge(@some.fetch([each.key, variable.to_s, reading], []))
        end
      end
      all
    end

    # What a def is read with through the variables, nil where no parameter
    # is kept in one.
    #: (Method definition, Symbol reading) -> Through?
    def through(definition, reading)
      stored = @stored
      return nil if stored.nil?

      Through.new(stored:, reader: ->(call) { stored.reader(definition.path, call) },
                  asks: ->(call, variables, holds) { through_variables(definition, call, variables, holds, reading) },
                  passing: stored.passing(definition.key.partition("#").first), loose: stored.loose(definition.key.partition("#").first))
    end

    # What the methods that a call surely reaches ask of the variables that
    # hold the parameter: on self those that hold it by now, and on
    # `C.new(x)` those that initialize has put it in.
    #: (Method definition, Prism::CallNode call, Set[Symbol] variables, ^(Prism::node) -> bool holds, Symbol reading) -> Hash[String, bool]
    def through_variables(definition, call, variables, holds, reading)
      made = call.receiver
      own = made.nil? || made.is_a?(Prism::SelfNode)
      variables = made.is_a?(Prism::CallNode) && made.name == :new ? left(definition, made, holds, reading) : Set.new unless own
      return NOTHING if variables.empty?

      reached = @targets.call(definition.path, call)
      return NOTHING if reached.empty?

      asked = Needs.common(reached.map do |key|
        next NOTHING unless key.include?("#") && @methods.key?(key)

        @callers[key] << definition.key
        variables.map do |name|
          @fresh << key if @wanted[key].add?(name)
          @asked.fetch([key, name.to_s, reading], NOTHING)
        end.reduce { |one, other| one.merge(other) { |_, a, b| a || b } } || NOTHING
      end)
      # A place that the variable is handed on to has a type, and nothing here
      # says that the class does no other thing with the value.
      asked = asked.reject { |name, _| Needs.wanted?(name) }
      # What initialize does stands between the call and the methods.
      asked = asked.transform_values { false } unless own
      call.block ? asked.select { |_, first| first } : asked
    end

    # The variables that hold the parameter in the object that a `new` gives.
    #: (Method definition, Prism::CallNode made, ^(Prism::node) -> bool holds, Symbol reading) -> Set[Symbol]
    def left(definition, made, holds, reading)
      none = Set.new #: Set[Symbol]
      places = Needs.handed(made, holds)
      reached = @targets.call(definition.path, made)
      return none if places.empty? || reached.empty? || made.safe_navigation? || !reached.all? { _1.end_with?("#initialize") }

      reached.each { @callers[_1] << definition.key }
      reached.map { |key| places.map { |place| @left.fetch([key, place, reading], none) }.reduce(none, :|) }.reduce(:&) || none
    end

    # Whether a run may come back before it has asked each value of a rest,
    # by code of the caller's. The list may end with the keywords of the call
    # as one Hash, which another method takes apart again.
    #: (Method definition, place place) -> bool
    def open_end?(definition, place) = Rests.yields?(definition.node) || (place == Rests::LIST && @flagged)

    # The names of the methods that may end a run around them, with no
    # exception that a missing method would raise too: by a call of LEAVES,
    # or by a call of one of these names.
    #: () -> Set[Symbol]
    def leaving
      callers = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[Symbol, Set[Symbol]]
      waiting = LEAVES.to_a
      @methods.each_value do |defs|
        defs.each do |each|
          queue = [each.node.body].compact #: Array[Prism::node]
          while (current = queue.pop)
            callers[current.name] << each.node.name if current.is_a?(Prism::CallNode)
            queue.concat(current.compact_child_nodes)
          end
        end
      end
      found = Set.new #: Set[Symbol]
      while (name = waiting.pop)
        waiting.concat(callers.fetch(name, Set.new).to_a) if found.add?(name)
      end
      found
    end

    public

    # What a def does with each value of a rest, nil for another place.
    #: (Method definition, place place) -> Rests::Uses?
    def uses(definition, place)
      return nil unless place.is_a?(String) && Rests::BOTH.include?(place) && Rests.places(definition.node).key?(place)

      @uses[[definition.path, definition.node.location.start_offset, place]] ||= begin
        found = Rests.uses(definition.node, place)
        block = Needs.blocks(definition.node).first if @bound
        block && found.lost.nil? ? found.with(lost: block.location.start_line) : found
      end
    end

    # The blocks and lambdas in a def.
    #: (Prism::DefNode node) -> Array[Prism::node]
    def self.blocks(node)
      found = [] #: Array[Prism::node]
      queue = node.compact_child_nodes #: Array[Prism::node]
      while (current = queue.shift)
        next if current.is_a?(Prism::DefNode)

        found << current if current.is_a?(Prism::BlockNode) || current.is_a?(Prism::LambdaNode)
        queue.concat(current.compact_child_nodes)
      end
      found
    end

    private

    # What the methods that a call surely reaches ask of every value of a
    # rest that it hands on by a splat, and what some way through them asks.
    # A value may get to any parameter that the splat fills, so only what all
    # of these ask is sure.
    #: (Method definition, Prism::CallNode call, Symbol name, Symbol reading) -> [Hash[String, bool], Set[String]]
    def spread(definition, call, name, reading)
      place = Rests.places(definition.node).key(name).to_s
      some = Set.new #: Set[String]
      reached = @targets.call(definition.path, call)
      reached.each { @callers[_1] << definition.key }
      asked = reached.map do |key|
        landed(key, call, place).map do |each|
          each.nil? ? NOTHING : @some.fetch([key, each, reading]) { sometimes_listed(key, each, reading, call) }.then { some.merge(_1) } && @asked.fetch([key, each, reading]) { listed(key, each, reading, call) }
        end
      end.flatten #: Array[Hash[String, bool]]
      sure = !asked.empty? && call.block.nil? && Rests.whole?(call, place, name)
      [sure ? Needs.common(asked).transform_values { false } : NOTHING, some]
    end

    public

    # The parameters of a method that the values of a rest may get to, nil
    # among them where the text does not settle that. A library's method has
    # a row for the whole of its keyword rest.
    #: (String key, Prism::CallNode call, String place) -> Array[place?]
    def landed(key, call, place)
      defs = @methods.fetch(key, nil)
      return [place == Rests::KEYS ? place : nil] if defs.nil?

      index = Rests.ahead(call) || (place == Rests::KEYS ? 0 : nil)
      defs.flat_map { |each| (index && Rests.landing(each.node, place, index)) || [nil] }.uniq
    end

    private

    # What some way through a method that a call may reach asks of the
    # parameter it hands on.
    #: (Method definition, Prism::CallNode call, ^(Prism::node) -> bool holds, Symbol reading) -> Set[String]
    def sometimes(definition, call, holds, reading)
      places = Needs.handed(call, holds).reject { @told.call(definition.path, call, _1) }
      return Set.new if places.empty?

      # A hash looks for a key by its hash, which a BasicObject has not.
      found = Set.new(@looks.call(call) && places.include?(0) ? ["hash"] : []) #: Set[String]
      @targets.call(definition.path, call).flat_map { |key| places.map { |place| @some.fetch([key, place, reading]) { sometimes_listed(key, place, reading, call) } } }.reduce(found) { |all, each| all | each }
    end

    # What a parameter is where a call leaves it out, nil where a call may
    # not.
    # @rbs node: Prism::DefNode
    # @rbs place: place
    #: (Prism::DefNode, place) -> Prism::node?
    def self.default(node, place)
      name = places(node)[place]
      [*node.parameters&.optionals, *node.parameters&.keywords].each do |parameter|
        case parameter
        when Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode then return parameter.value if parameter.name == name
        end
      end
      nil
    end

    # The argument of a call that a place gets, where the text shows which.
    #: (Prism::CallNode call, place place) -> Prism::node?
    def self.argument(call, place)
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      return nil if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      keywords = [] #: Array[Prism::node]
      arguments.each { keywords.concat(_1.elements) if _1.is_a?(Prism::KeywordHashNode) }
      return (arguments[place] unless arguments[place].is_a?(Prism::KeywordHashNode)) if place.is_a?(Integer)

      found = keywords.select { !_1.is_a?(Prism::AssocNode) || !_1.key.is_a?(Prism::SymbolNode) || _1.key.unescaped == place }
      found.first&.then { _1.value if _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) } if found.one?
    end

    # What all of several ways or bodies ask for.
    #: (Array[Hash[String, bool]] found) -> Hash[String, bool]
    def self.common(found)
      found.reduce { |one, other| one.filter_map { |name, first| [name, first && other.fetch(name)] if other.key?(name) }.to_h } || NOTHING
    end

    # What the methods a call surely reaches ask of the parameter it hands on.
    # A block that the call takes may leave it before the method has asked
    # for all, so only what comes first counts there.
    #: (Method definition, Prism::CallNode call, ^(Prism::node) -> bool holds, Symbol reading) -> Hash[String, bool]
    def passed(definition, call, holds, reading)
      places = Needs.handed(call, holds)
      return NOTHING if places.empty?

      reached = @targets.call(definition.path, call)
      return NOTHING if reached.empty?

      reached.each { @callers[_1] << definition.key }

      asked = Needs.common(reached.map do |key|
        places.map { |place| @asked.fetch([key, place, reading]) { listed(key, place, reading, call) } }.reduce { |one, other| one.merge(other) { |_, a, b| a || b } } || NOTHING
      end)
      # Nil and false are taken beside the class.
      asked = asked.merge(@takes.call(call, reached).slice(*places).values.to_h) { |_, a, b| a || b } if reading == :value
      # No type of a place says that another value raises there. That one
      # comes first says that the value is as the caller gave it.
      @wants.call(definition.path, call, places).each { |type, null| asked = { "#{WANTED}#{type}" => true, **asked } unless null && reading == :null }
      call.block ? asked.select { |name, first| first && !Needs.wanted?(name) } : asked
    end

    # What a method of Ruby or a library asks at a place. Another part of it
    # may end the run ahead of that.
    # @rbs key: String
    # @rbs place: place
    # @rbs reading: Symbol
    # @rbs call: Prism::CallNode
    #: (String, place, Symbol, Prism::CallNode) -> Hash[String, bool]
    def listed(key, place, reading, call)
      row = @library.call(key, place, Needs.shapes(call))
      return NOTHING if row.nil? || row.any || (reading == :null && row.passes.include?("nil")) || (reading == :falsy && row.passes.include?("false"))

      row.asks.to_h { [_1, false] }
    end

    # What some way through a method of Ruby or a library asks at a place.
    # @rbs key: String
    # @rbs place: place
    # @rbs reading: Symbol
    # @rbs call: Prism::CallNode
    #: (String, place, Symbol, Prism::CallNode) -> Set[String]
    def sometimes_listed(key, place, reading, call)
      row = @library.call(key, place, Needs.shapes(call))
      row&.any ? row.asks.to_set : listed(key, place, reading, call).keys.to_set
    end

    # The shapes that a call may have (LibraryPlaces::Place): how many
    # arguments it hands on and whether a block, both ways where a value
    # stands for the block, since it may be nil. Nil where a splat or a
    # keyword is among them: `Integer(value, exception: false)` takes a nil.
    #: (Prism::CallNode call) -> Array[String]?
    def self.shapes(call)
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      return nil if arguments.any? { [Prism::SplatNode, Prism::ForwardingArgumentsNode, Prism::KeywordHashNode].include?(_1.class) }

      case call.block
      when nil then [arguments.size.to_s]
      when Prism::BlockNode then ["#{arguments.size}&"]
      else [arguments.size.to_s, "#{arguments.size}&"]
      end
    end

    # The places of the arguments that hand the parameter on, up to a splat.
    # A later key of the same name, or a splat of keywords, may take the
    # place of an earlier one, and an argument that writes a local, the
    # block's included, may take the parameter out of it or put it there.
    #: (Prism::CallNode call, ^(Prism::node) -> bool holds) -> Array[place]
    def self.handed(call, holds)
      found = [] #: Array[place]
      return found if [call.arguments, (call.block if call.block.is_a?(Prism::BlockArgumentNode))].compact.any? { !written(_1).empty? }

      (call.arguments&.arguments || []).each_with_index do |argument, index|
        case argument
        when Prism::SplatNode, Prism::ForwardingArgumentsNode then return found
        when Prism::KeywordHashNode
          argument.elements.each do |element|
            key = element.key if element.is_a?(Prism::AssocNode)
            unless element.is_a?(Prism::AssocNode) && key.is_a?(Prism::SymbolNode)
              found.reject! { _1.is_a?(String) }
              next
            end

            value = element.value
            value = value.value if value.is_a?(Prism::ImplicitNode)
            found.delete(key.unescaped)
            found << key.unescaped if holds.call(value)
          end
        else found << index if holds.call(argument)
        end
      end
      found
    end

    # The defs of the texts, by the key of the method. A text that does not
    # parse gives none.
    #: (Hash[String, String] texts) -> Hash[String, Array[Method]]
    def self.defs(texts)
      found = {} #: Hash[String, Array[Method]]
      texts.each do |path, text|
        result = Trees.of(text)
        collect(result.value, path, [], false, found) if result.success?
      end
      found
    end

    #: (Prism::node node, String path, Array[String] nesting, bool singleton, Hash[String, Array[Method]] found) -> void
    def self.collect(node, path, nesting, singleton, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        inside = name.start_with?("::") ? [name.delete_prefix("::")] : nesting + [name]
        node.body&.compact_child_nodes&.each { collect(_1, path, inside, false, found) }
      when Prism::SingletonClassNode
        node.body&.compact_child_nodes&.each { collect(_1, path, nesting, true, found) } if node.expression.is_a?(Prism::SelfNode)
      when Prism::DefNode
        own = singleton || node.receiver.is_a?(Prism::SelfNode)
        return if node.receiver && !node.receiver.is_a?(Prism::SelfNode)

        key = "::#{nesting.join("::")}#{own ? "." : "#"}#{node.name}"
        (found[key] ||= []) << Method.new(key:, path:, node:)
      when Prism::ConstantWriteNode
        # The body of a class that Data.define, Struct.new, or Class.new
        # makes and a constant names.
        made = node.value
        if made.is_a?(Prism::CallNode) && made.block.is_a?(Prism::BlockNode) && MAKERS.include?([made.receiver&.slice&.delete_prefix("::"), made.name])
          made.block.body&.compact_child_nodes&.each { collect(_1, path, nesting + [node.name.to_s], false, found) }
        end
      when Prism::CallNode
        node.arguments&.arguments&.each { collect(_1, path, nesting, singleton, found) }
        # Active Support puts the block's methods in a module of this name.
        # Any other block may run with another self.
        if node.receiver.nil? && node.name == :class_methods && node.block.is_a?(Prism::BlockNode)
          node.block.body&.compact_child_nodes&.each { collect(_1, path, nesting + ["ClassMethods"], false, found) }
        end
      when Prism::BlockNode, Prism::LambdaNode then nil
      else node.compact_child_nodes.each { collect(_1, path, nesting, singleton, found) }
      end
    end

    MAKERS = [["Data", :define], ["Struct", :new], ["Class", :new]].freeze #: Array[[String, Symbol]]
  end
end
