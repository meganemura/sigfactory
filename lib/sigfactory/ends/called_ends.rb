# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require "set"
require_relative "text_ends"
require_relative "../checker/declared_overloads"
require_relative "../checker/overloads"
require_relative "../parameters"
require_relative "../results"

module Sigfactory
  # The defs whose result no element of a collection decides, though the def
  # changes one: `rows << 1; batch.delete_all` gives an Integer whatever rows
  # hold. CollectionFlow and Widened ask the def as a whole, since the way of
  # an element through the code has too many forms to follow. This goes from
  # the other end: it reads what each way out gives, and takes only a form
  # whose type follows from the text and from what the signatures declare.
  #
  # A literal has its class. A call has the type its method declares, where
  # each overload that the call can reach declares one type and that type
  # names no variable of the class, so that `rows.size` counts and
  # `rows.first` does not. The receiver's class says which method that is, so
  # the receiver must be such a form too, or self, a constant, an instance
  # variable, or a parameter, whose types are decided for the whole project.
  # The way out must then give what the checker said of the def, since the
  # checker may have left out an arm it took for unreachable.
  #
  # The elements of a list that such a call gives are untyped: the class of
  # the list is all that the declaration settles.
  #
  # Pure: texts and what the checker said in, whether a def stands out. It
  # knows Prism and RBS, and nothing of files or Rails.
  module CalledEnds
    # Ruby's own classes, which RBS writes with no `::` in its own files. Any
    # other bare name may be a variable of the class.
    CORE = %w[String Symbol Integer Float Rational Complex Regexp Range Array Hash Set Time Proc Method MatchData Encoding IO File Enumerator].to_set.freeze #: Set[String]

    # Stands for the constant that a way out gives, by its last name.
    CONSTANT = "constant " #: String

    # What the checker says of the raise of Kernel, which gives no value.
    ENDS = %w[::Kernel#raise ::Kernel#fail ::Object#raise ::Object#fail].freeze #: Array[String]

    # Whether the ways out of the def give what the checker said it does.
    # @rbs node: Prism::DefNode
    # @rbs row: Results::Result
    # @rbs calls: Array[Parameters::Call] -- the calls of the def's file
    # @rbs given: Hash[String, Array[String]] -- the types of its parameters
    # @rbs declared: DeclaredOverloads
    #: (Prism::DefNode, Results::Result, Array[Parameters::Call], Hash[String, Array[String]], DeclaredOverloads) -> bool
    def self.stands?(node, row, calls, given, declared)
      said = [row.body, *row.returns].flat_map { arms(_1) }
      return false if said.empty? || said.include?(nil)

      within = calls.select { (node.location.start_line..node.location.end_line).cover?(_1.line) }
      found = Ends.new(node, within, given, declared).types or return false
      same?(found, said.compact)
    end

    # The writes of instance variables in the def whose value no element
    # decides, as line and name: `@held = Search.new` beside a list that the
    # same def changes. Each has one value on its line, and the checker says
    # of it what the text and the signatures give.
    # @rbs node: Prism::DefNode
    # @rbs rows: Array[Results::Assignment] -- the writes of the def's file
    # @rbs calls: Array[Parameters::Call]
    # @rbs given: Hash[String, Array[String]]
    # @rbs declared: DeclaredOverloads
    #: (Prism::DefNode, Array[Results::Assignment], Array[Parameters::Call], Hash[String, Array[String]], DeclaredOverloads) -> Array[[Integer, String]]
    def self.writes(node, rows, calls, given, declared)
      lines = (node.location.start_line..node.location.end_line)
      said = rows.select { lines.cover?(_1.line) }.group_by { [_1.line, _1.name] }
      values = Ends.new(node, calls.select { lines.cover?(_1.line) }, given, declared).values
      values.filter_map do |place, types|
        there = said.fetch(place, []).flat_map { arms(_1.type) }
        place if types && !there.empty? && !there.include?(nil) && same?(types, there.compact)
      end
    end

    # Whether the text gives what the checker says, where the text knows a
    # constant by its last name alone.
    # @rbs found: Array[String]
    # @rbs said: Array[String]
    #: (Array[String], Array[String]) -> bool
    def self.same?(found, said)
      constants, plain = found.partition { _1.start_with?(CONSTANT) }
      singletons, others = said.partition { _1.start_with?("singleton(") }
      plain.to_set == others.to_set &&
        constants.to_set { _1.delete_prefix(CONSTANT) } == singletons.to_set { _1[/(\w+)\)\z/, 1].to_s }
    end
    private_class_method :same?

    # The arms of a type, with nothing said of what a collection holds and a
    # literal as its class. nil among them for one that says no class.
    # @rbs text: String?
    #: (String?) -> Array[String?]
    def self.arms(text)
      return [nil] if text.nil?

      parsed = RBS::Parser.parse_type(text, require_eof: true) or return [nil]
      closed(parsed, bare: false)
    rescue RBS::ParsingError
      [nil]
    end

    # The same of a type that a signature declares: a bare name that is no
    # class of Ruby's own may be a variable. own is what `self` stands for.
    # @rbs text: String
    # @rbs own: Array[String?]
    #: (String, Array[String?]) -> Array[String?]
    def self.declared_arms(text, own)
      parsed = RBS::Parser.parse_type(text, require_eof: true) or return [nil]
      closed(parsed, bare: true, own:)
    rescue RBS::ParsingError
      [nil]
    end

    # @rbs type: untyped
    # @rbs bare: bool
    # @rbs own: Array[String?]
    #: (untyped, bare: bool, ?own: Array[String?]) -> Array[String?]
    def self.closed(type, bare:, own: [nil])
      case type
      when RBS::Types::Union then type.types.flat_map { closed(_1, bare:, own:) }.uniq
      when RBS::Types::Optional then [*closed(type.type, bare:, own:), "nil"].uniq
      when RBS::Types::Bases::Bool then ["bool"]
      when RBS::Types::Bases::Nil then ["nil"]
      when RBS::Types::Bases::Bottom then []
      when RBS::Types::Bases::Self, RBS::Types::Bases::Instance then own
      when RBS::Types::Literal then [literal(type.literal)]
      when RBS::Types::Tuple then ["::Array[untyped]"]
      when RBS::Types::Record then ["::Hash[untyped, untyped]"]
      when RBS::Types::Intersection
        # What a mailer's action gives is of two classes at once.
        each = type.types.map { _1.is_a?(RBS::Types::ClassInstance) ? closed(_1, bare:, own:) : [] }
        [each.all? { _1.size == 1 && _1.first } ? each.flatten.sort.join(" & ") : nil]
      when RBS::Types::ClassSingleton then [type.name.absolute? ? "singleton(#{type.name})" : nil]
      when RBS::Types::ClassInstance
        name = type.name.to_s
        name = CORE.include?(name) && bare ? "::#{name}" : (return [nil]) unless name.start_with?("::")
        [type.args.empty? ? name : "#{name}[#{type.args.map { "untyped" }.join(", ")}]"]
      else [nil]
      end
    end
    private_class_method :closed

    # @rbs value: untyped
    #: (untyped) -> String?
    def self.literal(value)
      case value
      when true, false then "bool"
      when String then "::String"
      when Symbol then "::Symbol"
      when Integer then "::Integer"
      end
    end
    private_class_method :literal

    # The ways out of one def, with the calls that the checker found in it.
    class Ends < TextEnds::Ends
      # @rbs @calls: Hash[[Integer, String], Array[Parameters::Call]]
      # @rbs @given: Hash[String, Array[String]]
      # @rbs @declared: DeclaredOverloads

      # @rbs node: Prism::DefNode
      # @rbs calls: Array[Parameters::Call]
      # @rbs given: Hash[String, Array[String]]
      # @rbs declared: DeclaredOverloads
      #: (Prism::DefNode, Array[Parameters::Call], Hash[String, Array[String]], DeclaredOverloads) -> void
      def initialize(node, calls, given, declared)
        super(node, Set.new)
        @calls = calls.group_by { [_1.line, _1.name] }
        @given = given
        @declared = declared
      end

      # What the ways out give, nil where one of them is no such form.
      #: () -> Array[String]?
      def types
        found&.then { |text| Results.arms(text) }
      end

      # What each write of an instance variable stores, by its line and the
      # name, nil for a value that is no such form and for a line that writes
      # the variable twice.
      #: () -> Hash[[Integer, String], Array[String]?]
      def values
        found = {} #: Hash[[Integer, String], Array[String]?]
        return found if hidden?

        @nodes.each do |node|
          case node
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode
            place = [node.location.start_line, node.name.to_s] #: [Integer, String]
            types = found.key?(place) ? [nil] : of(node.value).uniq
            found[place] = types.include?(nil) ? nil : types.compact
          when Prism::InstanceVariableTargetNode, Prism::InstanceVariableOperatorWriteNode
            found[[node.location.start_line, node.name.to_s]] = nil
          end
        end
        found
      end

      private

      # An operator such as `+=` runs a method that no row shows.
      #: (Prism::Node?) -> Array[String?]
      def of(node)
        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode then [CONSTANT + node.name.to_s]
        when Prism::OrNode
          left = of(node.left)
          left.include?(nil) ? [nil] : left - ["nil"] + of(node.right)
        when Prism::AndNode
          left = of(node.left)
          left.include?(nil) ? [nil] : (left & %w[nil bool]) + of(node.right)
        else super
        end
      end

      # The way out must give what the checker said, so a local may hold what
      # any of its writes gave: `found = find_by(...); found ||= find(...)`.
      #: (Array[String?]) -> bool
      def agree?(types) = !types.empty? && !types.include?(nil)

      # A parameter that nothing writes again has the type decided for it.
      #: (Prism::LocalVariableReadNode) -> Array[String?]
      def local(node)
        parameter?(node.name) ? @given.fetch(node.name.to_s, ["untyped"]).flat_map { CalledEnds.arms(_1) }.uniq : super
      end

      #: (Symbol) -> bool
      def parameter?(name)
        params = @def.parameters or return false
        taken = [*params.requireds, *params.optionals, *params.posts, *params.keywords] #: Array[untyped]
        return false unless taken.count { _1.respond_to?(:name) && _1.name == name } == 1

        nodes = @nodes #: Array[untyped]
        nodes.none? { (TextEnds::BINDS.include?(_1.class) || TextEnds::WRITES.include?(_1.class)) && _1.name == name }
      end

      #: (Prism::CallNode) -> Array[String?]
      def called(node)
        return super if node.attribute_write?

        rows = @calls.fetch([node.location.start_line, node.name.to_s], [])
        return [nil] if rows.empty? || rows.any? { _1.kind != "typed" }
        return [] if rows.all? { !_1.reached.empty? && (_1.reached - ENDS).empty? }
        # A break gives the call another value.
        return [nil] if node.block.is_a?(Prism::BlockNode) && below(node.block) { true }.any?(Prism::BreakNode)

        found = rows.map { answer(node, _1) }.uniq
        found.size == 1 ? found.fetch(0) : [nil]
      end

      # What a call gives by what its method declares, where the checker says
      # the same.
      # @rbs node: Prism::CallNode
      # @rbs row: Parameters::Call
      #: (Prism::CallNode, Parameters::Call) -> Array[String?]
      def answer(node, row)
        gives = CalledEnds.arms(row.gives)
        receiver = node.receiver
        on = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? [nil] : CalledEnds.arms(row.receiver_type)
        return [nil] if gives.include?(nil) || (receiver && !receiver.is_a?(Prism::SelfNode) && !holds?(receiver, on))

        texts = @declared.returns(row.reached, shapes(node)) or return [nil]
        instance = on.map { _1 && (_1[/\Asingleton\((.+)\)\z/, 1] || (return [nil] if texts.include?("instance"))) } if texts.include?("instance")
        # `Array.new` gives a class with type arguments, which the name of the
        # class alone does not write.
        named = gives.map { _1.to_s.sub(/\[.*\]\z/, "") }
        return gives if instance && instance.to_set == named.to_set && !instance.include?(nil)
        return [nil] if instance

        declared = texts.flat_map { CalledEnds.declared_arms(_1, on - ["nil"]) }.uniq
        declared |= ["nil"] if node.safe_navigation? && on.include?("nil")
        declared.to_set == gives.to_set ? gives : [nil]
      end

      # Whether the class of the receiver is sure: each class that the checker
      # says it has is one that its own form gives.
      # @rbs node: Prism::Node
      # @rbs on: Array[String?]
      #: (Prism::Node, Array[String?]) -> bool
      def holds?(node, on)
        return false if on.include?(nil)

        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::InstanceVariableReadNode then true
        else
          types = of(node)
          !types.include?(nil) && (on - types).empty?
        end
      end

      # The ways to read what the call passes: `&block` may pass none, and
      # `max(nil)` runs as `max` does, so each argument at the end that no
      # literal shows, and each such keyword, may be none too.
      #: (Prism::CallNode) -> Array[Overloads::Call]
      def shapes(node)
        given = node.arguments&.arguments || []
        hashes = given.grep(Prism::KeywordHashNode) #: Array[Prism::KeywordHashNode]
        pairs = hashes.flat_map(&:elements)
        names = pairs.map { |pair| pair.key.unescaped if pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) }
        sure = pairs.filter_map { |pair| pair.key.unescaped if pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && shown?(pair.value) }
        forwards = given.any?(Prism::ForwardingArgumentsNode)
        blocks = node.block.is_a?(Prism::BlockNode) ? [true] : (node.block || forwards ? [true, false] : [false])
        positional = given.reject { [Prism::KeywordHashNode, Prism::SplatNode, Prism::ForwardingArgumentsNode].include?(_1.class) }
        loose = positional.reverse.take_while { !shown?(_1) }.size
        blocks.product([names.compact, sure].uniq).map do |block, keywords|
          Overloads::Call.new(positionals: positional.size, splat: forwards || given.any?(Prism::SplatNode), keywords:, keyword_splat: forwards || names.include?(nil), block:, loose:)
        end
      end

      # Whether the text shows that an argument is not nil.
      #: (Prism::Node) -> bool
      def shown?(node)
        case node
        when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::InterpolatedSymbolNode, Prism::IntegerNode, Prism::FloatNode,
             Prism::ArrayNode, Prism::HashNode, Prism::RangeNode, Prism::RegularExpressionNode, Prism::TrueNode, Prism::FalseNode, Prism::LambdaNode then true
        else false
        end
      end
    end
  end
end
