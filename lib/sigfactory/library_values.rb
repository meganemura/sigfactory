# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "booted/side_by_side"
require_relative "literal"
require_relative "trees"

module Sigfactory
  # Pure: the texts of the libraries and the names of class methods of the
  # app in, the constants, globals, and class variables that may hold one of
  # the names out, each by its last name, since only the run says which one
  # a path reaches. A library may set a constant to a name and send it from
  # another file, `x.send(Actions::DEFAULT, rows)`, and neither text shows
  # both. LibraryCalls asks this where a call takes its name from one.
  #
  # A name that goes from text to text in any other way, as an argument or
  # in an object, is not seen.
  #
  # It knows Prism and nothing of gems, files, or the booted app.
  LibraryValues = Data.define(
    :names, #: Array[String]
    :held, #: Hash[Symbol, Set[String]]
    :any #: Set[String]
  )

  class LibraryValues
    # The nodes that read a name which other texts may write.
    WIDE = [Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::GlobalVariableReadNode, Prism::ClassVariableReadNode].freeze #: Array[Class]

    # The same for a name that one text alone writes.
    NEAR = [Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode].freeze #: Array[Class]

    # The calls that put what they get into their receiver.
    PUTS = %i[<< []= push append unshift prepend insert concat replace store merge! update add].freeze #: Array[Symbol]

    # The calls that write what WIDE reads by a name they take.
    SETS = %i[const_set class_variable_set].freeze #: Array[Symbol]

    # @rbs names: Array[String]
    #: (Array[String]) -> LibraryValues
    def self.none(names) = new(names:, held: {}, any: Set.new)

    # Each pass reads the texts with what the passes before it found, so the
    # answer hangs neither on their order nor on how many are read at once,
    # and the next pass reads the ones that name something new.
    # @rbs texts: Array[String]
    # @rbs names: Array[String]
    #: (Array[String], Array[String]) -> LibraryValues
    def self.of(texts, names)
      found = none(names)
      about = LibraryCalls.spelling(names)
      loop do
        given = SideBySide.read(texts) { |part| part.filter_map { found.given(_1) if _1.b.match?(about) } }.flatten(1)
        before = found.any.size
        fresh = given.reduce(Set.new) { |all, one| all | found.take(one) } #: Set[Symbol]
        return found if fresh.empty? && found.any.size == before

        # What any name may hold, every constant may.
        about = found.any.size == before ? reading(fresh) : found.read
      end
    end

    # A text that reads one of these, as a pattern.
    # @rbs held: Enumerable[Symbol]
    #: (Enumerable[Symbol]) -> Regexp
    def self.reading(held) = Regexp.new("(?<![a-zA-Z0-9_$@])(?:#{held.map { Regexp.escape(_1.to_s) }.join("|")})(?![a-zA-Z0-9_])".b, Regexp::NOENCODING)

    # A text that reads one of what may hold a name, as a pattern.
    #: () -> Regexp
    def read
      return /[A-Z$@]/n unless any.empty?

      # With no \A, Ruby would try the pattern at each byte.
      held.empty? ? /\A(?!)/ : self.class.reading(held.keys)
    end

    # What one text gives to the constants and the variables that others
    # read, with "" for one whose name it computes.
    # @rbs text: String
    #: (String) -> Hash[Symbol, Set[String]]
    def given(text)
      result = Trees.parse(text)
      none = {} #: Hash[Symbol, Set[String]]
      return none unless result.success?

      Flow.new(result.value, self).given.select { |name, _| name.match?(/\A(?:[A-Z]|\$|@@|\z)/) }
    end

    # Takes what a text gives, and says what holds a name now and did not.
    # @rbs given: Hash[Symbol, Set[String]]
    #: (Hash[Symbol, Set[String]]) -> Set[Symbol]
    def take(given)
      fresh = Set.new #: Set[Symbol]
      given.each do |name, may|
        next any.merge(may) if name == :""
        next if held[name]&.superset?(may)

        held[name] = (held[name] || Set.new) | may
        fresh << name
      end
      fresh
    end

    # Where the names go in one text: from a literal, or from what holds one
    # already, up to each node whose value may be it or a part of it, and
    # from there to what the text writes with that value.
    class Flow
      # What the constants and the variables that this text writes may hold,
      # with "" for one whose name it computes.
      attr_reader :given #: Hash[Symbol, Set[String]]

      # @rbs @parents: Hash[Prism::Node, Prism::Node]
      # @rbs @gives: Hash[Prism::Node, Array[Symbol]]
      # @rbs @reads: Hash[Symbol, Array[Prism::Node]]
      # @rbs @holding: Hash[Prism::Node, Set[String]]
      # @rbs @setters: Set[Symbol]
      # @rbs @spells: bool

      # @rbs tree: Prism::Node
      # @rbs values: LibraryValues
      #: (Prism::Node, LibraryValues) -> void
      def initialize(tree, values)
        @given = {}
        @parents = {}
        @reads = {}
        @gives = {}
        @holding = {}
        [@parents, @gives, @holding].each(&:compare_by_identity)
        @setters = SETS.to_set
        @spells = false
        starts = [] #: Array[[Prism::Node, String]]
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          node.compact_child_nodes.each do |child|
            @parents[child] = node
            nodes << child
          end
          # A second name for a call that sets.
          given, old = node.is_a?(Prism::AliasMethodNode) ? [node.new_name, node.old_name] : node.is_a?(Prism::CallNode) && node.name == :alias_method ? node.arguments&.arguments : nil
          @setters << (_ = given).unescaped.to_sym if [given, old].all? { _1.respond_to?(:unescaped) } && SETS.include?((_ = old).unescaped.to_sym)
          @spells ||= !LibraryCalls.spells(node, SETS).empty? if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedSymbolNode) || node.is_a?(Prism::InterpolatedStringNode)
          starts.concat(begun(node, values).map { [node, _1] })
        end
        return if starts.empty?

        nodes.each { |node| gives(node).each { |name, from| from.each { listed(@gives, _1) << name } } }
        starts.each { |node, name| rise(node, name) }
      end

      # The names that a node's value may be, or hold.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Set[String]
      def names_in(node) = @holding.fetch(node) { Set.new }

      private

      # @rbs lists: Hash[untyped, Array[untyped]]
      # @rbs key: untyped
      #: (Hash[untyped, Array[untyped]], untyped) -> Array[untyped]
      def listed(lists, key) = lists[key] ||= []

      # @rbs node: Prism::Node
      # @rbs values: LibraryValues
      #: (Prism::Node, LibraryValues) -> Array[String]
      def begun(node, values)
        case node
        when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode then return LibraryCalls.named(node, values.names)
        when Prism::ItLocalVariableReadNode then listed(@reads, :it) << node
        else
          wide = WIDE.any? { node.is_a?(_1) }
          return [] unless wide || NEAR.any? { node.is_a?(_1) }

          name = (_ = node).name || :"" #: Symbol
          listed(@reads, name) << node
          return values.held.fetch(name, values.any).to_a if wide
        end
        []
      end

      # @rbs start: Prism::Node
      # @rbs name: String
      #: (Prism::Node, String) -> void
      def rise(start, name)
        queue = [start] #: Array[Prism::Node?]
        while (node = queue.shift)
          # A callable holds no name, and neither does a def's.
          while node && !node.is_a?(Prism::LambdaNode) && !node.is_a?(Prism::DefNode) && (@holding[node] ||= Set.new).add?(name)
            @gives[node]&.each { |to| queue.concat(@reads[to] || []) if (@given[to] ||= Set.new).add?(name) }
            node = @parents[node]
          end
        end
      end

      # The names that a node gives a value, each with what the value comes
      # from.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[[Symbol, Array[Prism::Node]]]
      def gives(node)
        case node
        when Prism::CallNode
          arguments = node.arguments&.arguments || []
          from = [node.receiver, *arguments].compact #: Array[Prism::Node]
          rows = [] #: Array[[Symbol, Array[Prism::Node]]]
          # Each element of a list is a parameter of the block.
          rows.concat([*targets(node.block.parameters), :it, :_1, :_2].map { [_1, from] }) if node.block.is_a?(Prism::BlockNode)
          # A call that sets may run by a send, whose own name may be computed.
          arguments.each_with_index do |each, at|
            word = each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) ? Literal.symbol(each.unescaped) : :""
            rows << [word, arguments.drop(at + 1)] if word && (@setters.include?(node.name) || (@spells && LibraryCalls::SENDS.include?(node.name)))
          end
          to = node.receiver
          rows << [(_ = to).name || :"", arguments] if PUTS.include?(node.name) && [*WIDE, *NEAR].any? { to.is_a?(_1) }
          rows
        when Prism::ForNode then targets(node.index).map { [_1, [node.collection]] }
        # A pattern binds parts of the value: `NAMES => [name]`.
        when Prism::MatchRequiredNode, Prism::MatchPredicateNode then bound(node.pattern).map { [_1, [node.value]] }
        when Prism::CaseMatchNode then node.conditions.flat_map { bound(_1) }.map { [_1, [node.predicate].compact] }
        when Prism::AliasGlobalVariableNode then [[(_ = node.new_name).name, [node.old_name]], [(_ = node.old_name).name, [node.new_name]]]
        when Prism::MultiWriteNode then [*node.lefts, *node.rest, *node.rights].flat_map { targets(_1) }.map { [_1, [node.value]] }
        else
          return [] unless node.respond_to?(:value) && (value = (_ = node).value).is_a?(Prism::Node)

          to = node.respond_to?(:target) ? (_ = node).target : node
          name = to.respond_to?(:name) ? (_ = to).name : nil #: untyped
          name.is_a?(Symbol) ? [[name, [value]]] : []
        end
      end

      # The locals that a pattern, or a branch of a `case`, binds.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Symbol]
      def bound(node)
        own = node.is_a?(Prism::LocalVariableTargetNode) ? [node.name] : [] #: Array[Symbol]
        own + node.compact_child_nodes.flat_map { bound(_1) }
      end

      # The names that a list of targets or of parameters binds.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Array[Symbol]
      def targets(node)
        return [] if node.nil?

        names = node.respond_to?(:name) && !node.is_a?(Prism::CallNode) ? [(_ = node).name].compact : [] #: Array[Symbol]
        names + node.compact_child_nodes.flat_map { targets(_1) }
      end
    end
  end
end
