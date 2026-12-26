# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../binding_uses"
require_relative "form_writes"
require_relative "../outline"
require_relative "../trees"

module Sigfactory
  # Finds where the app's code may hand a GraphQL resolver or an input
  # object a value that the booted app's declarations do not say
  # (GraphqlArguments): a call of `resolve` that is not graphql-ruby's, a
  # call into the middle of it, a declaration that changes after the boot,
  # and a query that runs with no validation. Pure: texts in, places out.
  # It knows Prism and nothing of files or Steep.
  #
  # A call counts by its name alone, since a text cannot say what the
  # receiver is, and a call that hands on what the text does not spell
  # counts as one that hands on anything.
  class GraphqlUses
    # What a place takes away.
    ANY = "any" #: String -- every type
    NIL = "nil" #: String -- a nil may come in anywhere
    INPUTS = "inputs" #: String -- the readers of input objects
    ENUMS = "enums" #: String -- the arguments of an enum
    ARGUMENT = "argument" #: String -- followed by the name of the argument
    RESOLVE = "resolve" #: String -- a keyword of any resolve, followed by its name, or ANY
    WRITTEN = "written" #: String -- a keyword that the def of resolve writes, as Owner#name
    DEFAULT = "default" #: String -- as Owner#name, what the def itself gives an argument left out
    CALLED = "called" #: String -- a call of resolve that may leave a keyword out
    UNSEEN = "unseen" #: String -- a `visible?` that the booted app does not show
    DEFINED = "defined" #: String -- followed by the class or module that a text gives a resolve

    # The methods that change an argument, a field, or a schema that has been
    # read. The words that other libraries use too count as a call here, and
    # as a name only where some call takes its method from a value.
    DECLARING = %i[argument prepare default_value field extras extension extensions rescue_from use].freeze #: Array[Symbol]
    # The ones only graphql-ruby has.
    OWN = %i[add_argument remove_argument default_value= loads argument_class field_class input_object_class input_type resolve_method resolver_method
             add_field trace_with trace_class trace_mode query_class validate_max_errors= validate_max_errors replace_null_with_default allow_legacy_invalid_variable_usages].freeze #: Array[Symbol]
    # What only the library's own code reads or calls.
    HIDDEN = %w[own_arguments own_values prepared_arguments prepared_arguments= resolve_with_support call_resolve overwrite_argument deconstruct_keys
                execute_next multiplex_next load_and_authorize_value coerce_into_values].freeze #: Array[String]
    VARIABLES = %w[@prepared_arguments @own_arguments @own_values @own_fields @prepare @default_value @loads @replace_null_with_default @extras @extensions @ruby_style_hash].freeze #: Array[String]
    SPELLED = (OWN.map(&:to_s) + HIDDEN - %w[loads deconstruct_keys]).freeze #: Array[String]
    CODE = /(?:\A|[^\w.#:-])argument[ (]+:|\b(?:#{(OWN.reject { _1.end_with?("=") } + HIDDEN.reject { _1.end_with?("=") } - [:loads]).join("|")})\b|\.resolve\s*\(|validate:|instance_variable_[gs]et/ #: Regexp
    WORDS = FormWrites::Words.new(changers: DECLARING + OWN, naming: %i[argument remove_argument], bare: [], hidden: HIDDEN, variables: VARIABLES, spelled: SPELLED, code: CODE,
                                   renaming: %w[as loads], blocks: %i[field argument]) #: FormWrites::Words
    # The one method that changes an enum's values, which many objects have.
    ENUM = FormWrites::Words.new(changers: %i[value enum_value_class], naming: [], bare: [], hidden: %w[enum_values], variables: %w[@value], spelled: %w[enum_value_class enum_values], code: /\benum_values?\b/, renaming: [], blocks: %i[value]) #: FormWrites::Words

    # The calls that take `validate: false` for a thing of their own.
    VALIDATING = %i[save save! add_foreign_key foreign_key add_reference add_belongs_to references belongs_to has_one has_many has_and_belongs_to_many
                    has_one_attached has_many_attached add_check_constraint check_constraint validates_constraint add_column enum attribute].freeze #: Array[Symbol]
    # The names that turn a validation off, or run a query with none.
    UNVALIDATED = %w[validate= static_validator static_validator= validate_update run_graphql_field @validate @static_validator].freeze #: Array[String]
    # The options of a query and of a schema that do.
    UNCHECKING = %w[static_validator validate_update].freeze #: Array[String]
    # A text that names the class of queries, so that a class some value
    # holds may be it.
    QUERY = /GraphQL::Query\b(?!::)|\bquery_class\b|\bquery\.class\b/ #: Regexp
    # The calls that define a method by a name, or run a text that does.
    DEFINERS = (%i[define_method define_singleton_method alias_method attr_reader attr_accessor delegate def_delegator def_instance_delegator def_delegators def_instance_delegators] +
                ClosedWorld::STRING_EVALS + ClosedWorld::SENDS).freeze #: Array[Symbol]
    # What hides a declaration from a query.
    VISIBLE = "visible?" #: String
    # What makes an input object by itself.
    MAKING = %w[coerce_input coerce_isolated_input ruby_kwargs ruby_kwargs:].freeze #: Array[String]
    RUNNING = %i[execute multiplex].freeze #: Array[Symbol]
    # The ones that take the options of each query as a list of hashes.
    LISTS = %i[multiplex run_all].freeze #: Array[Symbol]
    # The delegators that give `resolve` another name, by how many arguments
    # say it keeps its own.
    RENAMING = %i[def_delegator def_instance_delegator def_single_delegator alias_method].freeze #: Array[Symbol]
    # The class of a literal that a def gives a keyword left out.
    LITERALS = {
      Prism::NilNode => "nil", Prism::TrueNode => "bool", Prism::FalseNode => "bool", Prism::IntegerNode => "::Integer", Prism::FloatNode => "::Float",
      Prism::StringNode => "::String", Prism::InterpolatedStringNode => "::String", Prism::SymbolNode => "::Symbol"
    }.freeze #: Hash[singleton(Prism::Node), String]

    # What the caller knows of the booted app, by last names.
    Known = Data.define(
      :writes, #: FormWrites::Known -- the classes of the schemas, the resolvers, the types, and their arguments
      :schemas, #: Set[String]
      :inputs #: Set[String]
    )

    # Each place that takes something away, by what it takes, and each
    # default of a def (DEFAULT) by its class.
    # @rbs texts: Hash[String, String]
    # @rbs known: Known
    #: (Hash[String, String], Known) -> Hash[String, String]
    def self.of(texts, known)
      found = {} #: Hash[String, String]
      FormWrites.of(texts, known.writes, words: WORDS).each do |name, place|
        # The keyword of `orderId` is `order_id`.
        found[name&.match?(/\A[a-z_][a-z0-9_]*\z/) ? "#{ARGUMENT} #{name}" : ANY] ||= place
      end
      FormWrites.of(texts, known.writes, words: ENUM).each_value { |place| found[ENUMS] ||= place }
      readings = texts.sort.map { |path, text| new(path, text, known).tap(&:read) }
      # A call that takes its method from a value may take any name that a
      # text spells.
      spelled = readings.map(&:spelled).reduce(Set.new, :|) #: Set[String]
      querying = texts.each_value.any? { _1.match?(QUERY) }
      readings.each do |reading|
        reading.found.each { |key, value| found[key] = key.start_with?(DEFAULT) && found.fetch(key, value) != value ? "" : found.fetch(key, value) }
        found[NIL] ||= reading.opened.to_s if querying && reading.opened
        found[CALLED] ||= reading.bare.to_s if reading.bare && spelled.include?("resolve")
        line = reading.computed or next
        found[ANY] ||= line if DECLARING.any? { spelled.include?(_1.to_s) }
        found[ENUMS] ||= line if spelled.include?("value")
        found[UNSEEN] ||= line if spelled.include?(VISIBLE)
        found["#{RESOLVE} #{ANY}"] ||= line if spelled.include?("resolve")
      end
      found
    end

    # What a value that a def gives by default adds to the types an argument
    # has: the value itself beside the values of an enum, and else its class.
    # @rbs reads: Array[String]
    # @rbs default: String
    #: (Array[String], String) -> Array[String]
    def self.with_default(reads, default)
      classed = { ":" => "::Symbol", "\"" => "::String" }[default[0].to_s] unless default.start_with?("::") || reads.any? { !_1.start_with?("::") && _1 != "bool" }
      reads | [classed || default]
    end

    # Whether a text that no reader compiled holds a word of these.
    # @rbs text: String
    #: (String) -> bool
    def self.names?(text) = text.match?(CODE) || UNVALIDATED.any? { text.include?(_1) } || MAKING.any? { text.include?(_1) }

    # @rbs @path: String
    # @rbs @tree: Prism::Node
    # @rbs @known: Known
    # @rbs @late: Array[Range[Integer]]
    # @rbs @names: Array[String]
    # @rbs @defs: Array[Prism::DefNode]
    # @rbs @mixins: Array[bool]
    # @rbs @calls: Array[Symbol]
    # @rbs @labels: Set[Prism::Node]

    attr_reader :found #: Hash[String, String]
    # The names a symbol or a string spells, but as the label of a value.
    attr_reader :spelled #: Set[String]
    # The first call that takes its method from a value and hands on
    # keywords, or what the text does not spell.
    attr_reader :computed #: String?
    # The first one that hands on nothing.
    attr_reader :bare #: String?
    # The first `new` whose class and options the text does not spell.
    attr_reader :opened #: String?

    # @rbs path: String
    # @rbs text: String
    # @rbs known: Known
    #: (String, String, Known) -> void
    def initialize(path, text, known)
      @path = path
      @tree = Trees.parse(text).value
      @known = known
      @late = known.writes.ran.include?(path) ? ClosedWorld.skipped(text, known.writes.boot) : [0..text.bytesize]
      @found = {}
      @spelled = Set.new
      @computed = nil
      @bare = nil
      @opened = nil
      @names = []
      @defs = []
      @mixins = []
      @calls = []
      labels = Set.new #: Set[Prism::Node]
      @labels = labels.compare_by_identity
    end

    #: () -> void
    def read = walk(@tree)

    private

    # @rbs what: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> void
    def take(what, node) = @found[what] ||= at(node)

    #: (Prism::Node) -> String
    def at(node) = "#{@path}:#{node.location.start_line}"

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def walk(node)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        made(node.superclass, node) if node.is_a?(Prism::ClassNode)
        within(@mixins, node.is_a?(Prism::ModuleNode)) do
          within(@names, node.constant_path.slice.delete_prefix("::")) { node.compact_child_nodes.each { walk(_1) } }
        end
        return
      when Prism::DefNode
        defined(node)
        within(@defs, node) { node.compact_child_nodes.each { walk(_1) } }
        return
      when Prism::CallNode
        call(node)
        within(@calls, node.name) { node.compact_child_nodes.each { walk(_1) } }
        return
      when Prism::SuperNode then handed(node.arguments&.arguments || [], node) if resolving?
      when Prism::ForwardingSuperNode then passed_up(node)
      when Prism::AliasMethodNode
        take("#{RESOLVE} #{ANY}", node) if spelling(node.old_name) == "resolve"
        take(UNSEEN, node) if spelling(node.new_name) == VISIBLE && unseen?(node)
      when Prism::AssocNode then pair(node)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then written_by(node.write_name, node)
      when Prism::CallTargetNode then written_by(node.name, node)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode
        take(NIL, node) if node.name == :@static_validator || (node.name == :@validate && @names.last.to_s.end_with?("Query"))
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode then name(node)
      end
      node.compact_child_nodes.each { walk(_1) }
    end

    # @rbs [T] stack: Array[T]
    # @rbs value: T
    # @rbs &block: () -> void
    #: [T] (Array[T], T) { () -> void } -> void
    def within(stack, value)
      stack.push(value)
      yield
    ensure
      stack.pop
    end

    # A schema or a resolver that code makes after the boot was not asked.
    # A resolver's arguments are calls of `argument`, which FormWrites holds.
    # @rbs above: Prism::Node?
    # @rbs node: Prism::Node
    #: (Prism::Node?, Prism::Node) -> void
    def made(above, node)
      return unless above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode)

      take(ANY, node) if late?(node) && @known.schemas.include?(above.name.to_s)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def late?(node) = @late.any? { _1.cover?(node.location.start_offset) }

    # Whether what a text defines here may reach a declaration of GraphQL
    # after the boot: in a module that such code mixes in, or in such code
    # itself, unless that is the body of a class of another name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def unseen?(node)
      name = @names.last&.split("::")&.last
      mixed = @known.writes.mixed
      return true if (@mixins.last || @calls.any?) && (mixed.nil? || mixed.include?(name.to_s))

      late?(node) && (name.nil? || @calls.any? || @defs.any? || (node.is_a?(Prism::DefNode) && !node.receiver.nil?) || @known.writes.family.include?(name))
    end

    #: () -> bool
    def resolving? = @defs.empty? || @defs.last&.name == :resolve

    # What the def of a resolve does with its own keywords, and a method that
    # loads an argument which the booted app did not have.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> void
    def defined(node)
      name = node.name.to_s
      take("#{ARGUMENT} #{name.delete_prefix("load_")}", node) if name.start_with?("load_") && late?(node)
      take(UNSEEN, node) if name == VISIBLE && unseen?(node)
      return unless name == "resolve"

      owner = @names.join("::")
      take("#{DEFINED} #{owner}", node) unless node.receiver
      written = writes(node.body) | writes(node.parameters)
      framed = framed?(node)
      (node.parameters&.keywords || []).each do |keyword|
        said = keyword.name.to_s
        take("#{WRITTEN} #{owner}##{said}", node) if framed || written.include?(said)
        next unless keyword.is_a?(Prism::OptionalKeywordParameterNode)

        given = literal(keyword.value)
        key = "#{DEFAULT} #{owner}##{said}"
        @found[key] = @found.fetch(key, given) == given ? given : ""
      end
    end

    # What a default gives: a symbol or a string itself, where RBS writes it
    # as Ruby does, and else its class.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def literal(node)
      return node.is_a?(Prism::SymbolNode) ? ":#{node.unescaped}" : "\"#{node.unescaped}\"" if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.match?(/\A[a-z_][a-zA-Z0-9_]*\z/)

      LITERALS.fetch(node.class, "")
    end

    # A write by an attribute that is no call: `query.validate &&= false`, or
    # one of several targets.
    # @rbs name: Symbol
    # @rbs node: Prism::Node
    #: (Symbol, Prism::Node) -> void
    def written_by(name, node)
      take(NIL, node) if UNVALIDATED.include?(name.to_s)
      take(INPUTS, node) if MAKING.include?(name.to_s.delete_suffix("="))
      take(ANY, node) if [*DECLARING, *OWN].include?(name) || [*DECLARING, *OWN].include?(name.to_s.delete_suffix("=").to_sym)
      take(ENUMS, node) if name == :value=
    end

    # The locals a body, or a default of a def's parameters, writes, in its
    # blocks too.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Set[String]
    def writes(node)
      return Set.new if node.nil?

      own = case node
            when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
              [node.name.to_s]
            end #: Array[String]?
      node.compact_child_nodes.reduce(own.to_a.to_set) { |all, child| all | writes(child) }
    end

    # Whether a def takes its own frame as a Binding or runs a string in it,
    # which may write any of its locals by name. A send by a name the text
    # does not spell takes every resolve's types already.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def framed?(node)
      if node.is_a?(Prism::CallNode)
        return true if frame?(node.name)
        return true if BindingUses.handed(node).any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && frame?(_1.unescaped.to_sym) }
      end
      node.compact_child_nodes.any? { framed?(_1) }
    end

    # @rbs name: Symbol
    #: (Symbol) -> bool
    def frame?(name) = name == :binding || BindingUses::EVALS.include?(name)

    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> bool
    def reads?(node, name)
      return false if node.nil?

      (node.is_a?(Prism::LocalVariableReadNode) && node.name.to_s == name) || node.compact_child_nodes.any? { reads?(_1, name) }
    end

    # A bare super hands up each keyword as it stands there, and the hash of
    # the rest as what any code did to it.
    # @rbs node: Prism::ForwardingSuperNode
    #: (Prism::ForwardingSuperNode) -> void
    def passed_up(node)
      return unless resolving?

      definition = @defs.last or return take("#{RESOLVE} #{ANY}", node)
      parameters = definition.parameters or return
      written = writes(definition.body) | writes(parameters)
      framed = framed?(definition)
      parameters.keywords.each do |keyword|
        changed = framed || written.include?(keyword.name.to_s) || (keyword.is_a?(Prism::OptionalKeywordParameterNode) && !keyword.value.is_a?(Prism::NilNode))
        take("#{RESOLVE} #{keyword.name}", node) if changed
      end
      rest = parameters.keyword_rest
      take(CALLED, node) if rest.nil?
      return unless rest.is_a?(Prism::KeywordRestParameterNode) && (name = rest.name&.to_s)

      take("#{RESOLVE} #{ANY}", node) if framed || written.include?(name) || reads?(definition.body, name) || reads?(parameters, name)
    end

    # What a call of resolve hands on. With no keyword it hands on nothing,
    # but three values are the way into a field: object, arguments, context.
    # @rbs given: Array[Prism::Node]
    # @rbs node: Prism::Node
    #: (Array[Prism::Node], Prism::Node) -> void
    def handed(given, node)
      return take("#{RESOLVE} #{ANY}", node) if open?(given)

      take(CALLED, node) if given.all?(Prism::KeywordHashNode)
      labels = options(given).filter_map { |pair| pair.is_a?(Prism::AssocNode) ? [spelling(pair.key)] : nil }.flatten(1)
      labels.each { |label| take("#{RESOLVE} #{label || ANY}", node) }
    end

    # Whether a call hands on what its text does not spell, or enough for a
    # field.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def open?(given)
      plain = given.reject { _1.is_a?(Prism::KeywordHashNode) }
      plain.size >= 3 || plain.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) } || splat?(given)
    end

    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def splat?(given) = options(given).any?(Prism::AssocSplatNode)

    # The keywords of a call, and the hashes it spreads into them.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Prism::AssocNode | Prism::AssocSplatNode]
    def options(given) = given.flat_map { |node| node.is_a?(Prism::KeywordHashNode) ? node.elements : [] }

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> void
    def call(node)
      given = node.arguments&.arguments || []
      name = node.name
      if (ClosedWorld::SENDS + ClosedWorld::TRIES).include?(name) && (first = given.first)
        said = spelling(first)
        given = given.drop(1)
        if said.nil?
          @bare ||= at(node) if given.empty?
          @computed ||= at(node) unless given.empty?
          return
        end
        @labels << first
        name = said.to_sym
        take(DECLARING.include?(name) ? ANY : ENUMS, node) if !given.empty? && [*DECLARING, :value].include?(name)
      elsif ClosedWorld::METHOD_OBJECTS.include?(name) && (first = given.first)
        said = spelling(first)
        @labels << first
        @computed ||= at(node) if said.nil?
        take("#{RESOLVE} #{ANY}", node) if said == "resolve"
        take(ANY, node) if DECLARING.map(&:to_s).include?(said)
        take(ENUMS, node) if said == "value"
        return
      end
      # The name of the def around it, which a call may take as a value.
      @spelled << @defs.last.name.to_s if %i[__method__ __callee__].include?(name) && @defs.any?
      return handed(given, node) if name == :resolve
      return renamed(given, node) if RENAMING.include?(name) || name == :delegate
      return take(NIL, node) if UNVALIDATED.include?(name.to_s)
      return take(INPUTS, node) if MAKING.include?(name.to_s)

      run(name, given, node)
    end

    # Whether a query runs with options that the text does not spell, and
    # whether code makes a schema or an input object by itself.
    # @rbs name: Symbol
    # @rbs given: Array[Prism::Node]
    # @rbs node: Prism::CallNode
    #: (Symbol, Array[Prism::Node], Prism::CallNode) -> void
    def run(name, given, node)
      receiver = node.receiver
      last = receiver.name.to_s if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
      hidden = splat?(given) || given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      hidden ||= LISTS.include?(name) && (name == :multiplex || last == "Interpreter") && !given.reject { _1.is_a?(Prism::KeywordHashNode) }.all? { listed?(_1) || _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }
      take(NIL, node) if hidden && (RUNNING.include?(name) || name == :run_all || (name == :new && last.to_s.end_with?("Query")))
      # A class of the app that the text names is no query, unless its name
      # says so. `new` with no receiver makes one of the class around it.
      @opened ||= at(node) if hidden && name == :new && receiver && !(last && @known.writes.held.include?(last)) && !receiver.is_a?(Prism::SelfNode)
      take(ANY, node) if name == :from_definition
      return unless %i[new allocate].include?(name)

      made(given.first, node) if last == "Class"
      take(INPUTS, node) if last && @known.inputs.include?(last)
    end

    # Whether a value is a list of hashes whose every key the text spells, so
    # an option that turns the validation off is one that `pair` reads: a
    # literal, a map whose block ends with one, or a local that holds one.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def listed?(node)
      case node
      when Prism::ArrayNode then node.elements.all? { hashed?(_1) }
      when Prism::CallNode
        body = node.block.is_a?(Prism::BlockNode) ? node.block.body : nil
        node.name == :map && body.is_a?(Prism::StatementsNode) && hashed?(body.body.last) && !leaves?(body)
      when Prism::LocalVariableReadNode
        scope = @defs.last || @tree
        uses = held(scope, node.name)
        uses.any?(Prism::LocalVariableWriteNode) && uses.all? do |use|
          use.equal?(node) || (use.is_a?(Prism::LocalVariableWriteNode) && !use.value.is_a?(Prism::LocalVariableReadNode) && listed?(use.value))
        end
      else false
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def hashed?(node) = node.is_a?(Prism::HashNode) && node.elements.all? { _1.is_a?(Prism::AssocNode) && !spelling(_1.key).nil? }

    # Whether a block may give a value by next or break.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def leaves?(node) = node.is_a?(Prism::NextNode) || node.is_a?(Prism::BreakNode) || node.compact_child_nodes.any? { leaves?(_1) }

    # Each node that names a local.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Array[Prism::Node]
    def held(node, name)
      own = case node
            when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
                 Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode,
                 Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
              node.name == name ? [node] : []
            else []
            end #: Array[Prism::Node]
      own + node.compact_child_nodes.flat_map { held(_1, name) }
    end

    # @rbs given: Array[Prism::Node]
    # @rbs node: Prism::CallNode
    #: (Array[Prism::Node], Prism::CallNode) -> void
    def renamed(given, node)
      names = given.map { spelling(_1) }
      return unless names.include?("resolve")

      own = case node.name
            when :delegate then options(given).none? { |pair| !pair.is_a?(Prism::AssocNode) || spelling(pair.key) == "prefix" }
            when :alias_method then names.first == "resolve"
            else given.size == 2
            end
      take("#{RESOLVE} #{ANY}", node) unless own
    end

    # @rbs node: Prism::AssocNode
    #: (Prism::AssocNode) -> void
    def pair(node)
      key = node.key
      said = spelling(key) or return
      @labels << key
      return take(INPUTS, node) if said == "ruby_kwargs"
      return unless said == "validate" || UNCHECKING.include?(said)

      take(NIL, node) unless (node.value.is_a?(Prism::TrueNode) && said != "static_validator") || VALIDATING.include?(@calls.last)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def name(node)
      return if @labels.include?(node)

      text = spelling(node) || Outline.code(node) or return
      @spelled << text if text.match?(/\A\w+[=?!]?\z/)
      take(CALLED, node) if text == "resolve"
      text.scan(/\bload_(\w+)/) { |(loaded)| take("#{ARGUMENT} #{loaded}", node) } if DEFINERS.include?(@calls.last) && late?(node)
      take(UNSEEN, node) if text.match?(/\bvisible\?/) && DEFINERS.include?(@calls.last) && unseen?(node)
      return take(NIL, node) if UNVALIDATED.include?(text)
      return take(INPUTS, node) if MAKING.include?(text)

      take(ANY, node) if Outline.code(node) && ClosedWorld::STRING_EVALS.include?(@calls.last) && GraphqlUses.names?(text)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def spelling(node) = Outline.spelled(node)&.scrub
  end
end
