# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "sources"
require_relative "values"

module Sigfactory
  module Reading
    # One body, read for one kind of receiver, arguments, and block: what it
    # gives. A local holds what all its writes give, in whatever order they
    # stand, so loops, rescues, blocks, and jumps need no rule of their own,
    # and it holds nil too where no write surely came before the read. A test
    # narrows a local only where nothing on the way writes it. Every call and
    # every variable is the reader's to answer. A body is read again while
    # what it reaches grows, and keeps what it found before.
    class Body
      LOCAL_WRITES = [
        Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
        Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
      ].freeze #: Array[singleton(Prism::Node)]
      JUMPS = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].freeze #: Array[singleton(Prism::Node)]
      # Parts whose own parts are read, and that give no value themselves.
      PARTS = [
        Prism::SplatNode, Prism::AssocSplatNode, Prism::AssocNode, Prism::KeywordHashNode, Prism::EmbeddedStatementsNode, Prism::ElseNode,
        Prism::BlockArgumentNode, Prism::ArgumentsNode, Prism::MultiTargetNode, Prism::CallTargetNode, Prism::IndexTargetNode, Prism::ImplicitNode
      ].freeze #: Array[singleton(Prism::Node)]
      # Parts with nothing to read.
      BARE = [
        Prism::LocalVariableTargetNode, Prism::InstanceVariableTargetNode, Prism::ConstantTargetNode, Prism::GlobalVariableTargetNode,
        Prism::ClassVariableTargetNode, Prism::ConstantPathTargetNode, Prism::ImplicitRestNode, Prism::ForwardingArgumentsNode, Prism::EmbeddedVariableNode
      ].freeze #: Array[singleton(Prism::Node)]
      # The class of a literal, whatever its parts give.
      LITERALS = {
        Prism::IntegerNode => "Integer", Prism::FloatNode => "Float", Prism::RationalNode => "Rational", Prism::ImaginaryNode => "Complex",
        Prism::StringNode => "String", Prism::SourceFileNode => "String", Prism::SymbolNode => "Symbol", Prism::RegularExpressionNode => "Regexp",
        Prism::InterpolatedStringNode => "String", Prism::InterpolatedSymbolNode => "Symbol", Prism::InterpolatedRegularExpressionNode => "Regexp",
        Prism::ArrayNode => "Array", Prism::HashNode => "Hash", Prism::RangeNode => "Range"
      }.freeze #: Hash[singleton(Prism::Node), String]
      # Calls that reach the locals of the body by name.
      BINDINGS = %i[binding eval instance_eval class_eval module_eval local_variable_set].freeze #: Array[Symbol]
      BINDING_WORDS = %w[binding eval local_variable_set].freeze #: Array[String]

      # Where an expression stands: the locals that a write surely came to
      # before it, and what the tests around it say of locals.
      Place = Data.define(
        :sure, #: Set[Symbol]
        :tested #: Hash[Symbol, Array[Symbol]]
      )
      NOWHERE = {} #: Hash[Symbol, Array[Symbol]]

      attr_reader :value #: Unknown | Set[Atom]

      # @rbs @reader: Reader
      # @rbs @entry: Entry
      # @rbs @node: Prism::DefNode
      # @rbs @nesting: Array[String]
      # @rbs @on: Set[Atom]
      # @rbs @self: Set[Atom]?
      # @rbs @given: Given?
      # @rbs @block: Block | :any | nil
      # @rbs @block_name: Symbol?
      # @rbs @value: Unknown | Set[Atom]
      # @rbs @returns: Unknown | Set[Atom]
      # @rbs @locals: Hash[Symbol, Unknown | Set[Atom]]
      # @rbs @jumps: Hash[Prism::Node, Unknown | Set[Atom]]
      # @rbs @shared: Set[Symbol]
      # @rbs @trapped: bool

      # @rbs reader: Reader
      # @rbs entry: Entry
      # @rbs found: Sources::Def
      # @rbs on: Set[Atom]
      # @rbs given: Given?
      # @rbs block: Block | :any | nil
      #: (Reader, Entry, Sources::Def, Set[Atom], Given?, (Block | :any)?) -> void
      def initialize(reader, entry, found, on, given, block)
        @reader = reader
        @entry = entry
        @node = found.node
        @nesting = found.nesting
        @on = on
        @self = on
        @given = given
        @block = block
        @block_name = nil
        @returns = Values::NONE
        @locals = {}
        jumps = {} #: Hash[Prism::Node, Unknown | Set[Atom]]
        @jumps = jumps.compare_by_identity
        @shared = shared
        trap = trapped
        @trapped = !trap.nil?
        @value = trap ? Values.unknown(trap) : Values::NONE
      end

      # Reads the body once, and tells the reader where its value grew. A body
      # whose value is unknown is read again too, for the variables it writes.
      #: () -> void
      def read
        return if @trapped

        sure = parameters
        last = value_of(@node.body, Place.new(sure: sure, tested: NOWHERE))
        now = [last, @returns].reduce(@value) { |all, one| Values.join(all, one) }
        @reader.move if Values.moved?(now, @value)
        @value = now
      end

      # What in the body may write a local by its name, nil where nothing does.
      #: () -> String?
      def trapped
        Sources.walk(@node) do |node|
          case node
          when Prism::CallNode
            return "#{node.name} may write a local" if BINDINGS.include?(node.name) && (node.block.nil? || node.name == :binding || node.arguments)
          when Prism::SymbolNode, Prism::StringNode
            return "it names a way to a binding" if BINDING_WORDS.include?(node.unescaped)
          end
        end
        nil
      end
      private :trapped

      # The locals that a block or a loop writes, which no test narrows.
      #: () -> Set[Symbol]
      def shared
        found = Set.new #: Set[Symbol]
        Sources.walk(@node) do |node|
          next unless node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::ForNode)

          found.merge(written(node))
        end
        found
      end
      private :shared

      # The locals that the code writes.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Array[Symbol]
      def written(node)
        found = [] #: Array[Symbol]
        Sources.walk(node) { |each| found << (_ = each).name if LOCAL_WRITES.include?(each.class) } if node
        found
      end
      private :written

      # @rbs name: Symbol
      # @rbs value: Unknown | Set[Atom]
      #: (Symbol, Unknown | Set[Atom]) -> void
      def write(name, value)
        before = @locals.fetch(name, nil)
        now = before ? Values.join(before, value) : value
        return if before && !Values.moved?(now, before)

        @locals[name] = now
        @reader.move
      end
      private :write

      # Writes what the parameters hold, and gives the names of those that
      # surely hold it.
      #: () -> Set[Symbol]
      def parameters
        targets
        sure = Set.new #: Set[Symbol]
        list = @node.parameters
        return sure unless list.is_a?(Prism::ParametersNode)

        put = lambda do |name, value|
          write(name, value)
          sure << name
        end #: ^(Symbol, Unknown | Set[Atom]) -> void
        positional = placed(list)
        list.requireds.each_with_index { |one, at| required(one, positional && positional[at], :required, at, &put) }
        optional(list, positional, sure, &put)
        list.posts.each_with_index { |one, at| required(one, positional && positional[at - list.posts.size], :post, at, &put) }
        rest = list.rest
        put.call(rest.name, Values.one("Array")) if rest.is_a?(Prism::RestParameterNode) && rest.name
        keywords(list, sure, &put)
        rest = list.keyword_rest
        put.call(rest.name, Values.one("Hash")) if rest.is_a?(Prism::KeywordRestParameterNode) && rest.name
        name = list.block&.name
        if name
          @block_name = name unless written(@node).include?(name)
          put.call(name, @block.nil? ? Values::NIL : Values.unknown("a block"))
        end
        sure
      end
      private :parameters

      # Each target of `a, @b = x, y` with what it takes, nil where the values
      # end before it, or nil where the text does not say what goes where.
      # @rbs node: Prism::MultiWriteNode
      #: (Prism::MultiWriteNode) -> Array[[Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode, Prism::Node?]]?
      def paired(node)
        value = node.value
        return nil unless value.is_a?(Prism::ArrayNode) && value.elements.none?(Prism::SplatNode) && node.rest.nil? && node.rights.empty?

        node.lefts.each_with_index.map do |target, at|
          return nil unless target.is_a?(Prism::LocalVariableTargetNode) || target.is_a?(Prism::InstanceVariableTargetNode)

          [target, value.elements[at]] #: [Prism::LocalVariableTargetNode | Prism::InstanceVariableTargetNode, Prism::Node?]
        end
      end
      private :paired

      # What a call that unpacks a value writes is not known, nor what a
      # block is given.
      #: () -> void
      def targets
        known = Set.new.compare_by_identity #: Set[Prism::Node]
        Sources.walk(@node) do |node|
          case node
          when Prism::MultiWriteNode then paired(node)&.each { known << _1[0] }
          when Prism::LocalVariableTargetNode then write(node.name, Values.unknown("a target")) unless known.include?(node)
          when Prism::InstanceVariableTargetNode then @reader.write(node, Values.unknown("a target")) unless known.include?(node)
          when Prism::BlockNode, Prism::LambdaNode
            next unless (list = node.parameters)

            node.locals.each { write(_1, Values.unknown("a block's parameter")) } unless list.is_a?(Prism::BlockParametersNode)
            Sources.walk(list) do |each|
              name = (_ = each).name if each.respond_to?(:name)
              write(name, Values.unknown("a block's parameter")) if name
            end
          end
        end
      end
      private :targets

      # The positional values by the place of the parameter, nil where the
      # call does not show which value lands where.
      # @rbs list: Prism::ParametersNode
      #: (Prism::ParametersNode) -> Array[Unknown | Set[Atom]]?
      def placed(list)
        given = @given
        keywords = given&.keywords
        return nil unless given && keywords && (keywords.empty? || list.keywords.any? || list.keyword_rest)

        given.positional if given.positional.size >= list.requireds.size + list.posts.size
      end
      private :placed

      # @rbs node: Prism::Node
      # @rbs value: (Unknown | Set[Atom])?
      # @rbs kind: Symbol
      # @rbs at: Integer
      # @rbs &put: (Symbol, Unknown | Set[Atom]) -> void
      #: (Prism::Node, (Unknown | Set[Atom])?, Symbol, Integer) { (Symbol, Unknown | Set[Atom]) -> void } -> void
      def required(node, value, kind, at, &put)
        if node.is_a?(Prism::RequiredParameterNode)
          value ||= @reader.signed.parameter(@entry, @on, :required, at) if kind == :required
          put.call(node.name, value || asked(node.name))
        else
          Sources.walk(node) do |each|
            name = each.name if each.is_a?(Prism::RequiredParameterNode) || each.is_a?(Prism::RestParameterNode)
            put.call(name, asked(name)) if name
          end
        end
      end
      private :required

      # @rbs name: Symbol
      #: (Symbol) -> Unknown
      def asked(name) = Values.unknown("the parameter #{name} of #{@entry.owner}##{@entry.name}")
      private :asked

      # @rbs list: Prism::ParametersNode
      # @rbs positional: Array[Unknown | Set[Atom]]?
      # @rbs sure: Set[Symbol]
      # @rbs &put: (Symbol, Unknown | Set[Atom]) -> void
      #: (Prism::ParametersNode, Array[Unknown | Set[Atom]]?, Set[Symbol]) { (Symbol, Unknown | Set[Atom]) -> void } -> void
      def optional(list, positional, sure, &put)
        room = positional ? positional.size - list.requireds.size - list.posts.size : 0
        list.optionals.each_with_index do |one, at|
          default = value_of(one.value, Place.new(sure: sure.dup, tested: NOWHERE))
          value = if positional then at < room ? positional.fetch(list.requireds.size + at) : default
          else Values.join(default, @reader.signed.parameter(@entry, @on, :optional, at) || asked(one.name))
          end
          put.call(one.name, value)
        end
      end
      private :optional

      # @rbs list: Prism::ParametersNode
      # @rbs sure: Set[Symbol]
      # @rbs &put: (Symbol, Unknown | Set[Atom]) -> void
      #: (Prism::ParametersNode, Set[Symbol]) { (Symbol, Unknown | Set[Atom]) -> void } -> void
      def keywords(list, sure, &put)
        given = @given&.keywords if placed(list)
        list.keywords.each do |one|
          unknown = @reader.signed.parameter(@entry, @on, :keyword, one.name) || asked(one.name)
          if one.is_a?(Prism::OptionalKeywordParameterNode)
            default = value_of(one.value, Place.new(sure: sure.dup, tested: NOWHERE))
            put.call(one.name, given ? given.fetch(one.name, default) : Values.join(default, unknown))
          else
            put.call(one.name, given&.fetch(one.name, nil) || unknown)
          end
        end
      end
      private :keywords

      # The locals that the code surely writes before it ends.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Array[Symbol]
      def surely(node)
        case node
        when Prism::LocalVariableWriteNode then [node.name, *surely(node.value)]
        when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode then [node.name]
        when Prism::StatementsNode then node.body.flat_map { surely(_1) }
        when Prism::ParenthesesNode then surely(node.body)
        when Prism::AndNode, Prism::OrNode then surely(node.left)
        when Prism::IfNode then surely(node.predicate) + (surely(node.statements) & surely(node.subsequent))
        when Prism::UnlessNode then surely(node.predicate) + (surely(node.statements) & surely(node.else_clause))
        when Prism::ElseNode then surely(node.statements)
        when Prism::CallNode
          node.safe_navigation? ? surely(node.receiver) : surely(node.receiver) + (node.arguments&.arguments || []).flat_map { surely(_1) }
        when Prism::MultiWriteNode then (node.lefts + node.rights).filter_map { _1.name if _1.is_a?(Prism::LocalVariableTargetNode) }
        when Prism::BeginNode then node.rescue_clause ? [] : surely(node.statements)
        else []
        end
      end
      private :surely

      # What the test says of locals once it has ended, where it holds and
      # where it does not. Of a local that the test itself writes, it says
      # something only where that one write is what it asks.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> [Hash[Symbol, Array[Symbol]], Hash[Symbol, Array[Symbol]]]
      def tests(node)
        writes = Hash.new { |all, name| all[name] = [] } #: Hash[Symbol, Array[Prism::Node]]
        reads = Hash.new { |all, name| all[name] = [] } #: Hash[Symbol, Array[Integer]]
        Sources.walk(node) do |each|
          if LOCAL_WRITES.include?(each.class) then writes[(_ = each).name] << each
          elsif each.is_a?(Prism::LocalVariableReadNode) then reads[each.name] << each.location.start_offset
          end
        end
        stale = writes.reject do |name, all|
          first = all.fetch(0)
          all.one? && first.is_a?(Prism::LocalVariableWriteNode) && reads[name].none? { _1 < first.location.start_offset }
        end
        yes, no = says(node)
        [yes.except(*stale.keys), no.except(*stale.keys)]
      end
      private :tests

      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> [Hash[Symbol, Array[Symbol]], Hash[Symbol, Array[Symbol]]]
      def says(node)
        case node
        when Prism::ParenthesesNode then says(alone(node))
        when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode then [{ node.name => [:truthy] }, { node.name => [:falsy] }]
        when Prism::AndNode then [both(says(node.left)[0], says(node.right)[0]), {}]
        when Prism::OrNode then [{}, both(says(node.left)[1], says(node.right)[1])]
        when Prism::CallNode
          receiver = node.receiver
          if node.name == :! && node.arguments.nil? && !node.safe_navigation? && plain_not?(receiver)
            yes, no = says(receiver)
            [no, yes]
          elsif receiver.is_a?(Prism::LocalVariableReadNode) && plain_nil?(node) then [{ receiver.name => [:nil] }, { receiver.name => [:some] }]
          else [{}, {}]
          end
        else [{}, {}]
        end
      end
      private :says

      # The one expression in parentheses.
      # @rbs node: Prism::ParenthesesNode
      #: (Prism::ParenthesesNode) -> Prism::Node?
      def alone(node)
        body = node.body
        body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
      end
      private :alone

      # Whether the call asks a local with Ruby's own `nil?`.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def plain_nil?(node) = node.name == :nil? && node.arguments.nil? && !node.safe_navigation? && plain_local?(node.receiver, :nil?)
      private :plain_nil?

      # @rbs node: Prism::Node?
      # @rbs name: Symbol
      #: (Prism::Node?, Symbol) -> bool
      def plain_local?(node, name)
        node.is_a?(Prism::LocalVariableReadNode) && @reader.classes.plainly?(@locals.fetch(node.name, Values::NONE), name, %w[Kernel NilClass BasicObject])
      end
      private :plain_local?

      # Whether `!` on what the code gives is Ruby's own.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> bool
      def plain_not?(node)
        case node
        when Prism::ParenthesesNode then plain_not?(alone(node))
        when Prism::AndNode, Prism::OrNode then plain_not?(node.left) && plain_not?(node.right)
        when Prism::LocalVariableReadNode then plain_local?(node, :!)
        when Prism::CallNode then node.name == :! ? node.arguments.nil? && plain_not?(node.receiver) : plain_nil?(node)
        else false
        end
      end
      private :plain_not?

      # @rbs one: Hash[Symbol, Array[Symbol]]
      # @rbs other: Hash[Symbol, Array[Symbol]]
      #: (Hash[Symbol, Array[Symbol]], Hash[Symbol, Array[Symbol]]) -> Hash[Symbol, Array[Symbol]]
      def both(one, other) = one.merge(other) { |_, a, b| a + b }
      private :both

      # The tests that still hold in the code: of locals that nothing in it
      # writes, nor any block.
      # @rbs tested: Hash[Symbol, Array[Symbol]]
      # @rbs nodes: Array[Prism::Node?]
      #: (Hash[Symbol, Array[Symbol]], *Prism::Node?) -> Hash[Symbol, Array[Symbol]]
      def holding(tested, *nodes)
        return tested if tested.empty?

        names = nodes.flat_map { written(_1) }
        tested.reject { |name, _| @shared.include?(name) || names.include?(name) }
      end
      private :holding

      # @rbs name: Symbol
      # @rbs at: Place
      #: (Symbol, Place) -> (Unknown | Set[Atom])
      def local(name, at)
        value = @locals.fetch(name, Values::NONE)
        value = Values.join(value, Values::NIL) unless at.sure.include?(name)
        at.tested.fetch(name, []).reduce(value) do |now, test|
          case test
          when :truthy then Values.truthy(now)
          when :falsy then Values.falsy(now)
          when :some then now.is_a?(Unknown) ? now : Values.some(now)
          else now.is_a?(Unknown) ? now : (now - Values.some(now)).freeze
          end
        end
      end
      private :local

      # @rbs node: Prism::StatementsNode
      # @rbs at: Place
      #: (Prism::StatementsNode, Place) -> (Unknown | Set[Atom])
      def statements(node, at)
        last = Values::NIL #: Unknown | Set[Atom]
        sure = at.sure.dup
        tested = at.tested
        node.body.each_with_index do |one, index|
          last = value_of(one, Place.new(sure: sure.dup, tested: tested))
          sure.merge(surely(one))
          rest = node.body.drop(index + 1)
          # `return unless x`: what comes after runs only where the test holds.
          if one.is_a?(Prism::IfNode) && one.subsequent.nil? && jumps?(one.statements) then tested = both(tested, holding(tests(one.predicate)[1], *rest))
          elsif one.is_a?(Prism::UnlessNode) && one.else_clause.nil? && jumps?(one.statements) then tested = both(tested, holding(tests(one.predicate)[0], *rest))
          end
          tested = tested.except(*written(one)) unless tested.empty?
        end
        last
      end
      private :statements

      # Whether the code ends with a jump written there.
      # @rbs node: Prism::StatementsNode?
      #: (Prism::StatementsNode?) -> bool
      def jumps?(node)
        last = node&.body&.last
        JUMPS.any? { _1 === last }
      end
      private :jumps?

      # What the expression gives.
      # @rbs node: Prism::Node?
      # @rbs at: Place
      #: (Prism::Node?, Place) -> (Unknown | Set[Atom])
      def value_of(node, at)
        case node
        when nil, Prism::NilNode then Values::NIL
        when Prism::StatementsNode then statements(node, at)
        when Prism::ParenthesesNode then value_of(node.body, at)
        when Prism::EmbeddedStatementsNode, Prism::ElseNode then value_of(node.statements, at)
        when Prism::TrueNode then Values::TRUE
        when Prism::FalseNode then Values::FALSE
        when Prism::SelfNode then itself
        when Prism::LambdaNode
          closure(node.body, at, nil) if node.body
          Values.one("Proc")
        when Prism::DefNode then Values.one("Symbol")
        when Prism::DefinedNode then Values.join(Values.one("String"), Values::NIL)
        when Prism::LocalVariableReadNode then local(node.name, at)
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode then local_write(node, at)
        when Prism::MultiWriteNode
          value = value_of(node.value, at)
          pairs = paired(node)
          pairs&.each do |target, element|
            held = element ? value_of(element, at) : Values::NIL
            target.is_a?(Prism::InstanceVariableTargetNode) ? @reader.write(target, held) : write(target.name, held)
          end
          parts(node.lefts + [node.rest] + node.rights, at) unless pairs
          value
        when Prism::InstanceVariableReadNode then variable(node.name)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode then variable_write(node, at)
        when Prism::ConstantReadNode, Prism::ConstantPathNode then @reader.constant(node.slice, @nesting)
        when Prism::IfNode, Prism::UnlessNode then branch(node, at)
        when Prism::AndNode, Prism::OrNode then either(node, at)
        when Prism::CaseNode, Prism::CaseMatchNode then cases(node, at)
        when Prism::MatchPredicateNode
          value_of(node.value, at)
          Values::BOOL
        when Prism::MatchRequiredNode
          value_of(node.value, at)
          Values::NIL
        when Prism::ReturnNode, Prism::BreakNode, Prism::NextNode then jump(node, at)
        when Prism::RedoNode, Prism::RetryNode then Values::NONE
        when Prism::BeginNode then rescued(node, at)
        when Prism::RescueModifierNode then Values.join(value_of(node.expression, at), value_of(node.rescue_expression, at.with(tested: NOWHERE)))
        when Prism::WhileNode, Prism::UntilNode, Prism::ForNode then loops(node, at)
        when Prism::CallNode then call(node, at)
        when Prism::CallOrWriteNode, Prism::IndexOrWriteNode, Prism::CallAndWriteNode, Prism::IndexAndWriteNode then call_write(node, at)
        when Prism::SuperNode, Prism::ForwardingSuperNode then above(node, at)
        when Prism::YieldNode
          parts(node.arguments&.arguments || [], at)
          yielded
        else
          return literal(node, at) if LITERALS.key?(node.class)

          parts(node.compact_child_nodes, at.with(tested: NOWHERE))
          Values.unknown(node.class.name.to_s.split("::").last.to_s.delete_suffix("Node").gsub(/(?<!^)[A-Z]/) { " #{_1}" }.downcase)
        end
      end
      private :value_of

      #: () -> (Unknown | Set[Atom])
      def itself = @self || Values.unknown("self in a block")
      private :itself

      #: () -> (Unknown | Set[Atom])
      def yielded
        block = @block
        block.is_a?(Block) ? block.value : Values.unknown("a block's value")
      end
      private :yielded

      # @rbs name: Symbol
      #: (Symbol) -> (Unknown | Set[Atom])
      def variable(name)
        on = @self
        on ? @reader.held(name, on) : Values.unknown("a variable of an unknown object")
      end
      private :variable

      # Reads parts for what they write and where they jump; what they give
      # does not count.
      # @rbs nodes: Array[Prism::Node?]
      # @rbs at: Place
      #: (Array[Prism::Node?], Place) -> void
      def parts(nodes, at)
        nodes.compact.each do |node|
          if PARTS.any? { _1 === node } then parts(node.compact_child_nodes, at)
          elsif BARE.none? { _1 === node } then value_of(node, at)
          end
          at = at.with(sure: at.sure + surely(node))
        end
      end
      private :parts

      # @rbs node: Prism::Node
      # @rbs at: Place
      #: (Prism::Node, Place) -> Set[Atom]
      def literal(node, at)
        parts(node.compact_child_nodes, at)
        Values.one(LITERALS.fetch(node.class))
      end
      private :literal

      # @rbs node: Prism::LocalVariableWriteNode | Prism::LocalVariableOrWriteNode | Prism::LocalVariableAndWriteNode | Prism::LocalVariableOperatorWriteNode
      # @rbs at: Place
      #: (Prism::LocalVariableWriteNode | Prism::LocalVariableOrWriteNode | Prism::LocalVariableAndWriteNode | Prism::LocalVariableOperatorWriteNode, Place) -> (Unknown | Set[Atom])
      def local_write(node, at)
        value = value_of(node.value, node.is_a?(Prism::LocalVariableAndWriteNode) ? at.with(tested: NOWHERE) : at)
        before = at.with(tested: NOWHERE)
        value = @reader.call(local(node.name, before), node.binary_operator, Given.new(positional: [value], keywords: {}), nil) if node.is_a?(Prism::LocalVariableOperatorWriteNode)
        write(node.name, value)
        case node
        when Prism::LocalVariableOrWriteNode then Values.join(Values.truthy(local(node.name, before)), value)
        when Prism::LocalVariableAndWriteNode then Values.join(Values.falsy(local(node.name, before)), value)
        else value
        end
      end
      private :local_write

      # @rbs node: Prism::InstanceVariableWriteNode | Prism::InstanceVariableOrWriteNode | Prism::InstanceVariableAndWriteNode | Prism::InstanceVariableOperatorWriteNode
      # @rbs at: Place
      #: (Prism::InstanceVariableWriteNode | Prism::InstanceVariableOrWriteNode | Prism::InstanceVariableAndWriteNode | Prism::InstanceVariableOperatorWriteNode, Place) -> (Unknown | Set[Atom])
      def variable_write(node, at)
        value = value_of(node.value, node.is_a?(Prism::InstanceVariableWriteNode) ? at : at.with(tested: NOWHERE))
        value = @reader.call(variable(node.name), node.binary_operator, Given.new(positional: [value], keywords: {}), nil) if node.is_a?(Prism::InstanceVariableOperatorWriteNode)
        @reader.write(node, value)
        case node
        when Prism::InstanceVariableOrWriteNode then Values.join(Values.truthy(variable(node.name)), value)
        when Prism::InstanceVariableAndWriteNode then Values.join(Values.falsy(variable(node.name)), value)
        else value
        end
      end
      private :variable_write

      # @rbs node: Prism::IfNode | Prism::UnlessNode
      # @rbs at: Place
      #: (Prism::IfNode | Prism::UnlessNode, Place) -> (Unknown | Set[Atom])
      def branch(node, at)
        value_of(node.predicate, at)
        yes, no = tests(node.predicate)
        yes, no = no, yes if node.is_a?(Prism::UnlessNode)
        around = holding(at.tested, node.predicate)
        sure = at.sure + surely(node.predicate)
        other = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
        first = value_of(node.statements, Place.new(sure: sure, tested: both(around, holding(yes, node.statements))))
        Values.join(first, value_of(other, Place.new(sure: sure, tested: both(around, holding(no, other)))))
      end
      private :branch

      # @rbs node: Prism::AndNode | Prism::OrNode
      # @rbs at: Place
      #: (Prism::AndNode | Prism::OrNode, Place) -> (Unknown | Set[Atom])
      def either(node, at)
        left = value_of(node.left, at)
        yes, no = tests(node.left)
        tested = node.is_a?(Prism::AndNode) ? yes : no
        right = value_of(node.right, Place.new(sure: at.sure + surely(node.left), tested: both(holding(at.tested, node.left), holding(tested, node.right))))
        Values.join(node.is_a?(Prism::AndNode) ? Values.falsy(left) : Values.truthy(left), right)
      end
      private :either

      # @rbs node: Prism::CaseNode | Prism::CaseMatchNode
      # @rbs at: Place
      #: (Prism::CaseNode | Prism::CaseMatchNode, Place) -> (Unknown | Set[Atom])
      def cases(node, at)
        subject = node.predicate
        value_of(subject, at) if subject
        at = Place.new(sure: at.sure + surely(subject), tested: NOWHERE)
        # `case x in` with no arm that fits raises.
        out = if node.else_clause then value_of(node.else_clause, at)
        else node.is_a?(Prism::CaseNode) ? Values::NIL : Values::NONE
        end
        node.conditions.each do |arm|
          inside = at
          if arm.is_a?(Prism::WhenNode)
            parts(arm.conditions, at)
            # A literal is equal to neither nil nor false.
            plain = arm.conditions.all? { |one| one.is_a?(Prism::StringNode) || one.is_a?(Prism::SymbolNode) || one.is_a?(Prism::IntegerNode) }
            inside = at.with(tested: holding({ subject.name => [:truthy] }, arm)) if plain && subject.is_a?(Prism::LocalVariableReadNode)
          end
          out = Values.join(out, value_of((_ = arm).statements, inside))
        end
        out
      end
      private :cases

      # @rbs node: Prism::ReturnNode | Prism::BreakNode | Prism::NextNode
      # @rbs at: Place
      #: (Prism::ReturnNode | Prism::BreakNode | Prism::NextNode, Place) -> Set[Atom]
      def jump(node, at)
        list = node.arguments&.arguments || []
        first = list.first
        several = list.size > 1 || first.is_a?(Prism::SplatNode)
        value = if several || first.is_a?(Prism::KeywordHashNode)
          parts(list, at)
          Values.one(several ? "Array" : "Hash")
        else value_of(first, at)
        end
        if node.is_a?(Prism::ReturnNode) then @returns = Values.join(@returns, value)
        else
          before = @jumps.fetch(node, nil)
          now = before ? Values.join(before, value) : value
          @reader.move if before.nil? || Values.moved?(now, before)
          @jumps[node] = now
        end
        Values::NONE
      end
      private :jump

      # The value with those of the jumps of the kind in the code. One of a
      # loop inside counts too, which only widens.
      # @rbs node: Prism::Node?
      # @rbs kind: singleton(Prism::Node)
      # @rbs value: Unknown | Set[Atom]
      #: (Prism::Node?, singleton(Prism::Node), Unknown | Set[Atom]) -> (Unknown | Set[Atom])
      def jumped(node, kind, value)
        Sources.walk(node) { |each| value = Values.join(value, @jumps.fetch(each)) if kind === each && @jumps.key?(each) } if node
        value
      end
      private :jumped

      # @rbs node: Prism::BeginNode
      # @rbs at: Place
      #: (Prism::BeginNode, Place) -> (Unknown | Set[Atom])
      def rescued(node, at)
        out = value_of(node.statements, at)
        later = at.with(tested: NOWHERE)
        out = value_of(node.else_clause, later.with(sure: at.sure + surely(node.statements))) if node.rescue_clause && node.else_clause
        clauses = [node.rescue_clause].compact #: Array[Prism::RescueNode]
        while (clause = clauses.shift)
          parts(clause.exceptions, later)
          reference = clause.reference
          sure = at.sure
          if reference.is_a?(Prism::LocalVariableTargetNode)
            write(reference.name, Values.unknown("a rescued error"))
            sure += [reference.name]
          end
          out = Values.join(out, value_of(clause.statements, later.with(sure: sure)))
          clauses << clause.subsequent if clause.subsequent
        end
        ensured = node.ensure_clause&.statements
        value_of(ensured, later) if ensured
        out
      end
      private :rescued

      # @rbs node: Prism::WhileNode | Prism::UntilNode | Prism::ForNode
      # @rbs at: Place
      #: (Prism::WhileNode | Prism::UntilNode | Prism::ForNode, Place) -> (Unknown | Set[Atom])
      def loops(node, at)
        at = at.with(tested: NOWHERE)
        if node.is_a?(Prism::ForNode)
          value_of(node.collection, at)
          value_of(node.statements, at)
          return Values.unknown("a for")
        end
        value_of(node.predicate, at)
        value_of(node.statements, node.begin_modifier? ? at : at.with(sure: at.sure + surely(node.predicate)))
        jumped(node.predicate, Prism::BreakNode, jumped(node.statements, Prism::BreakNode, Values::NIL))
      end
      private :loops

      # A block's code: its value, with self known only where the caller of
      # the block surely keeps it. It may run later, so no test around it
      # need hold any more.
      # @rbs node: Prism::Node?
      # @rbs at: Place
      # @rbs itself: Set[Atom]?
      #: (Prism::Node?, Place, Set[Atom]?) -> (Unknown | Set[Atom])
      def closure(node, at, itself)
        around = @self
        @self = itself
        value = jumped(node, Prism::NextNode, value_of(node, at.with(tested: NOWHERE)))
        @self = around
        value
      end
      private :closure

      # The values that a call passes, nil where their number is not known.
      # @rbs node: Prism::ArgumentsNode?
      # @rbs at: Place
      #: (Prism::ArgumentsNode?, Place) -> Given?
      def arguments(node, at)
        positional = [] #: Array[Unknown | Set[Atom]]
        keywords = {} #: Hash[Symbol, Unknown | Set[Atom]]?
        counted = true
        (node&.arguments || []).each do |argument|
          case argument
          when Prism::SplatNode, Prism::ForwardingArgumentsNode
            parts([argument], at)
            counted = false
          when Prism::KeywordHashNode
            argument.elements.each do |element|
              key = element.key if element.is_a?(Prism::AssocNode)
              # A key that is no symbol names no keyword.
              if key.is_a?(Prism::SymbolNode) && element.is_a?(Prism::AssocNode) && !element.value.is_a?(Prism::ImplicitNode)
                value = value_of(element.value, at)
                keywords[key.unescaped.to_sym] = value if keywords
              else
                parts([element], at)
                keywords = nil
              end
            end
          else positional << value_of(argument, at)
          end
          at = at.with(sure: at.sure + surely(argument))
        end
        Given.new(positional: positional, keywords: keywords) if counted
      end
      private :arguments

      # @rbs node: Prism::CallNode
      # @rbs at: Place
      #: (Prism::CallNode, Place) -> (Unknown | Set[Atom])
      def call(node, at)
        receiver = node.receiver
        on = receiver ? value_of(receiver, at) : itself
        at = Place.new(sure: at.sure + surely(receiver), tested: holding(at.tested, receiver))
        given = arguments(node.arguments, at)
        at = at.with(sure: at.sure + (node.arguments&.arguments || []).flat_map { surely(_1) }) unless node.safe_navigation?
        name = node.name
        block = block_of(node, on, at)
        if name == :block_given? && receiver.nil?
          return @reader.classes.plainly?(on, name, %w[Kernel]) ? Values::BOOL : Values.unknown("a block_given? of its own")
        end
        return yielded if %i[call yield].include?(name) && receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == @block_name && @block.is_a?(Block)

        if node.attribute_write?
          value = given&.positional&.last || Values.unknown("the value of a write")
          return node.safe_navigation? ? Values.join(Values::NIL, value) : value
        end
        skipped = Values::NONE
        if node.safe_navigation? && !on.is_a?(Unknown)
          skipped = Values::NIL if Values.nilable?(on)
          on = Values.some(on)
        end
        if Reader::SENDS.include?(name) && given && (word = node.arguments&.arguments&.first).is_a?(Prism::SymbolNode) && @reader.classes.plainly?(on, name, %w[Kernel BasicObject])
          name = word.unescaped.to_sym
          given = given.with(positional: given.positional.drop(1))
        end
        value = Values.join(skipped, @reader.call(on, name, given, block))
        node.block.is_a?(Prism::BlockNode) ? jumped(node.block, Prism::BreakNode, value) : value
      end
      private :call

      # @rbs node: Prism::CallNode
      # @rbs on: Unknown | Set[Atom]
      # @rbs at: Place
      #: (Prism::CallNode, Unknown | Set[Atom], Place) -> (Block | :any)?
      def block_of(node, on, at)
        block = node.block
        case block
        when Prism::BlockArgumentNode
          parts([block], at)
          :any
        when Prism::BlockNode then Block.new(value: closure(block.body, at, (@self if @reader.keeps_self?(on, node.name))))
        end
      end
      private :block_of

      # `a.b ||= c` and its kind.
      # @rbs node: Prism::CallOrWriteNode | Prism::IndexOrWriteNode | Prism::CallAndWriteNode | Prism::IndexAndWriteNode
      # @rbs at: Place
      #: (Prism::CallOrWriteNode | Prism::IndexOrWriteNode | Prism::CallAndWriteNode | Prism::IndexAndWriteNode, Place) -> (Unknown | Set[Atom])
      def call_write(node, at)
        receiver = node.receiver
        on = receiver ? value_of(receiver, at) : itself
        indexed = node.is_a?(Prism::IndexOrWriteNode) || node.is_a?(Prism::IndexAndWriteNode)
        given = indexed ? arguments((_ = node).arguments, at) : Given.new(positional: [], keywords: {})
        value = value_of(node.value, at.with(tested: NOWHERE))
        return Values.unknown("a value read and written") if node.safe_navigation? || node.is_a?(Prism::CallAndWriteNode) || node.is_a?(Prism::IndexAndWriteNode)

        read = @reader.call(on, node.is_a?(Prism::CallOrWriteNode) ? node.read_name : :[], given, nil)
        Values.join(Values.truthy(read), value)
      end
      private :call_write

      # @rbs node: Prism::SuperNode | Prism::ForwardingSuperNode
      # @rbs at: Place
      #: (Prism::SuperNode | Prism::ForwardingSuperNode, Place) -> (Unknown | Set[Atom])
      def above(node, at)
        block = node.block
        given = nil #: Given?
        given = arguments(node.arguments, at) if node.is_a?(Prism::SuperNode)
        closure(block.body, at, nil) if block.is_a?(Prism::BlockNode)
        parts([block], at) if block.is_a?(Prism::BlockArgumentNode)
        on = @self
        return Values.unknown("super in a block") unless on

        # Under an alias, Ruby still looks for the name the def was written with.
        value = @reader.call(on, @node.name, given, block ? :any : @block, after: @entry.itself ? "<#{@entry.owner}>" : @entry.owner)
        block.is_a?(Prism::BlockNode) ? jumped(block, Prism::BreakNode, value) : value
      end
      private :above
    end
  end
end
