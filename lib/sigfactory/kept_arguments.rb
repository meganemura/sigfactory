# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "receivers"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # Pure: the methods to type, every definition the texts make, and what
  # the booted app says of its writers in; the attribute writers that give
  # back the argument they are handed, out. Ruby's `attr_writer` and Active
  # Support's `mattr_writer` store the argument and return it, whatever it
  # is, so the type of such a method is `[Value] (Value) -> Value` with
  # nothing to infer. The checker reads no def of it.
  #
  # A writer answers to the same question as a def of its name and owner:
  # whether another definition may take its place (Redefined). It also asks
  # whether the macro is the one Ruby or Active Support gives.
  #
  # The checker reads the right side of `box.name = {}` with the parameter's
  # type as the type it expects. Under `untyped` it says nothing of an empty
  # hash there, and under `Value` it asks for an annotation. So a writer
  # keeps its type only where each value the texts assign is of a kind that
  # the checker reads the same way under both (open).
  module KeptArguments
    # The type a decision holds for "the argument itself". Signatures
    # writes it with its type parameter.
    TYPE = "Value" #: String

    # The name that a row has for a parameter with none, as Signatures looks
    # it up.
    UNNAMED = "" #: String

    MACROS = %w[attr_writer attr_accessor mattr_writer mattr_accessor cattr_writer cattr_accessor].freeze #: Array[String]

    # The kinds of nodes a value may hold, for the checker to read it the
    # same way whatever type it expects. A block, a lambda, a loop, a jump,
    # an empty hash, and a write of a local are not among them: there the
    # expected type settles a type variable, a hint, or the local's type.
    PLAIN = [
      Prism::AndNode, Prism::ArgumentsNode, Prism::ArrayNode, Prism::AssocNode, Prism::AssocSplatNode, Prism::BeginNode, Prism::CallNode,
      Prism::CaseNode, Prism::ConstantPathNode, Prism::ConstantReadNode, Prism::ElseNode, Prism::EmbeddedStatementsNode, Prism::FalseNode,
      Prism::FloatNode, Prism::GlobalVariableReadNode, Prism::HashNode, Prism::IfNode, Prism::ImplicitNode, Prism::InstanceVariableReadNode,
      Prism::IntegerNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::KeywordHashNode, Prism::LocalVariableReadNode,
      Prism::NilNode, Prism::OrNode, Prism::ParenthesesNode, Prism::RangeNode, Prism::RegularExpressionNode, Prism::RescueNode, Prism::SelfNode,
      Prism::SplatNode, Prism::StatementsNode, Prism::StringNode, Prism::SymbolNode, Prism::TrueNode, Prism::UnlessNode, Prism::WhenNode
    ].freeze #: Array[singleton(Prism::Node)]

    # What every class answers a macro from.
    ROOTS = %w[Module Class Object Kernel BasicObject].freeze #: Array[String]

    # among holds the definitions that count: the texts' own, and those of
    # other files that may run after the boot. ancestors gives each class
    # of the texts with the ones above it. booted gives the instance
    # writers of each class or module the app booted, with whether Ruby
    # made the method that stands there: it settles which macro ran.
    # open names the writers that some text assigns a value of another kind
    # (open).
    # @rbs methods: Array[Results::Method]
    # @rbs among: Array[Redefined::Definition]
    # @rbs open: Set[String]
    # @rbs ancestors: Hash[String, Array[String]]
    # @rbs booted: Hash[[String, String], bool]
    #: (Array[Results::Method], Array[Redefined::Definition], open: Set[String], ?ancestors: Hash[String, Array[String]], ?booted: Hash[[String, String], bool]) -> Set[[String, String, bool]]
    def self.decide(methods, among, open:, ancestors: {}, booted: {})
      writers = methods.select { _1.name.end_with?("=") && !open.include?(_1.name) }
      made = among.select { MACROS.include?(_1.label) && _1.names&.all?(String) }
      return Set.new if writers.empty? || made.empty?

      classes = ancestors.keys.to_set { _1.delete_prefix("::") }

      writers.filter_map do |method|
        owner = method.owner.delete_prefix("::")
        mine = made.select { _1.names&.include?(method.name) && _1.owners&.include?(owner) && [nil, method.singleton].include?(_1.singleton) }
        next if mine.empty?

        ruby = method.singleton ? nil : booted.fetch([method.owner, method.name], nil)
        next if ruby == false && mine.any? { _1.label.start_with?("attr_") }

        above = ancestors.fetch(method.owner, []).map { _1.delete_prefix("::") }
        next if !ruby && mine.map(&:label).uniq.any? { |macro| among.any? { |each| gives_macro?(each, macro, [owner, *above], classes) } }
        next if among.any? { |other| replaces?(other, mine, owner, method) }

        [method.owner, method.name, method.singleton] #: [String, String, bool]
      end.to_set
    end

    # The parameters with the type of the argument on the one of each such
    # writer, as its signature has it. No other type stands on that row,
    # since the writer has no body the checker reads. Ruby gives the
    # parameter of its own writer no name, so Parameters has no row for it:
    # one is added where the variable has a type, since the signature would
    # say untyped there and let any value in.
    # @rbs methods: Array[Results::Decision]
    # @rbs parameters: Array[Parameters::Decision]
    # @rbs variables: Array[Results::Variable]
    #: (Array[Results::Decision], Array[Parameters::Decision], Array[Results::Variable]) -> Array[Parameters::Decision]
    def self.taken(methods, parameters, variables)
      types = {} #: Hash[[String, String], String?]
      methods.each do |method|
        next unless method.type == TYPE && method.name.end_with?("=")

        types[[method.owner, method.singleton ? "self.#{method.name}" : method.name]] = held([method], variables).fetch(0).type
      end
      rows = parameters.map { |row| (type = types[[row.owner, row.method]]) ? row.with(type:, reason: nil) : row }
      named = parameters.to_set { [_1.owner, _1.method] }
      rows + types.filter_map do |key, type|
        next if type.nil? || type == TYPE || named.include?(key)

        Parameters::Decision.new(owner: key.fetch(0), method: key.fetch(1), parameter: UNNAMED, type:, reason: nil)
      end
    end

    # The methods, with each such writer of an object taking and giving the
    # type of the variable that it writes. A writer that takes any value
    # would let a call store what the type of the variable, and of its
    # reader, leaves out. Where the variable has no type, nothing is left
    # out, and the writer gives back what it was handed.
    # @rbs methods: Array[Results::Decision]
    # @rbs variables: Array[Results::Variable]
    #: (Array[Results::Decision], Array[Results::Variable]) -> Array[Results::Decision]
    def self.held(methods, variables)
      types = variables.to_h { [[_1.owner, _1.name], _1.type] } #: Hash[[String, String], String?]
      methods.map do |method|
        next method if method.type != TYPE || method.singleton || !method.name.end_with?("=")

        type = types[[method.owner, "@#{method.name.delete_suffix("=")}"]]
        type ? method.with(type:) : method
      end
    end

    # What the calls of Ruby's own writers store, less the type of each
    # writer in writers whose variable only the code of related classes
    # writes: a class that inherits the writer, or that includes its module.
    # There the variable has a row on that class, and the signature of the
    # writer, on another one, cannot say its type (held). It takes any
    # value, so the variable has to as well.
    # @rbs stores: Array[Parameters::Decision]
    # @rbs writers: Set[[String, String, bool]]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs hosts: Receivers::Hierarchy
    #: (Array[Parameters::Decision], Set[[String, String, bool]], Array[Results::Assignment], Receivers::Hierarchy) -> Array[Parameters::Decision]
    def self.stores(stores, writers, assignments, hosts)
      owners = assignments.group_by(&:name).transform_values { |rows| rows.map { _1.owner.to_s }.uniq }
      stores.map do |store|
        writing = owners["@#{store.method.delete_suffix("=")}"]
        next store if writing.nil? || !writers.include?([store.owner, store.method, false]) || writing.include?(store.owner)

        other = writing.sort.find { !_1.empty? && Receivers.lands?(hosts, _1.delete_prefix("::"), store.owner.delete_prefix("::")) }
        other ? store.with(type: nil, reason: "its writer takes any value, and #{other.delete_prefix("::")} writes the variable") : store
      end
    end

    # The names of the writers that some text assigns a value which the
    # checker may read in another way once the parameter has a type. The
    # receiver says nothing here: which class it is of is the checker's to
    # say. A write among several (`a.x, b.y = pair`) is not read.
    # @rbs texts: Enumerable[String]
    #: (Enumerable[String]) -> Set[String]
    def self.open(texts)
      found = Set.new #: Set[String]
      nodes = texts.map { Trees.of(_1).value } #: Array[Prism::Node]
      while (node = nodes.pop)
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode
          values = node.arguments
          found << node.name.to_s if node.attribute_write? && values && !plain?(values)
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          found << node.write_name.to_s unless plain?(node.value)
        when Prism::CallTargetNode
          found << node.name.to_s
        end
      end
      found
    end

    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def self.plain?(value)
      nodes = [value] #: Array[Prism::Node]
      nodes.all? do |node|
        nodes.concat(node.compact_child_nodes)
        next false if node.is_a?(Prism::CallNode) && node.block
        next false if node.is_a?(Prism::HashNode) && node.elements.none?(Prism::AssocNode)

        PLAIN.any? { node.is_a?(_1) }
      end
    end

    # Whether a definition may put another method in the writer's place.
    # @rbs other: Redefined::Definition
    # @rbs mine: Array[Redefined::Definition]
    # @rbs owner: String
    # @rbs method: Results::Method
    #: (Redefined::Definition, Array[Redefined::Definition], String, Results::Method) -> bool
    def self.replaces?(other, mine, owner, method)
      return false if mine.any? { _1.equal?(other) }

      row = mine.fetch(0).with(names: [method.name], owners: [owner], singleton: method.singleton)
      Redefined.same?(row, other) && mine.none? { Redefined.before?(other, _1) }
    end

    # Whether a definition may be the macro that the body of a class calls.
    # A module may be extended into any class, so a name it leaves open
    # counts; one on a class counts for that class and those below it.
    # @rbs definition: Redefined::Definition
    # @rbs macro: String
    # @rbs line: Array[String]
    # @rbs classes: Set[String]
    #: (Redefined::Definition, String, Array[String], Set[String]) -> bool
    def self.gives_macro?(definition, macro, line, classes)
      names = definition.names
      return names.any? { _1.is_a?(Regexp) ? _1.match?(macro) : _1 == macro } if names

      owners = definition.owners or return true
      return true if owners.any? { ROOTS.include?(_1) }
      return true if owners.none? { classes.include?(_1) }

      definition.singleton != false && owners.any? { line.include?(_1) }
    end
  end
end
