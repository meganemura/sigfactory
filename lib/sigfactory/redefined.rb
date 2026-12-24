# frozen_string_literal: true
# rbs_inline: enabled

require_relative "literal"
require "prism"
require_relative "names/app_paths"
require_relative "names/block_symbols"
require_relative "closed_world"
require_relative "names/folds"
require_relative "names/held_constants"
require_relative "outline"
require_relative "names/ruby_calls"
require_relative "trees"
require "set"

module Sigfactory
  # The defs whose body may not be the method a call reaches, because the
  # checked texts define the same name on the same owner another way:
  # another def, define_method, an attribute macro, an alias, or a removal.
  # Ruby keeps the definition that runs last, and the checker types every
  # def body as if it were the one. Pure: texts in, places of defs out. It
  # reads only what the texts write; it knows no load order, so another
  # file's definition always counts.
  module Redefined
    # @rbs self.@read: Hash[Integer, [Array[Definition], Hash[Symbol | Regexp, Symbol], Array[String]]]?

    # Calls that define the names their arguments give.
    DEFINERS = %i[define_method attr_reader attr_writer attr_accessor attr alias_method remove_method undef_method].freeze #: Array[Symbol]
    SENDS = ClosedWorld::SENDS #: Array[Symbol]
    BODIES = ClosedWorld::BODIES #: Array[Symbol]
    EVALS = ClosedWorld::STRING_EVALS #: Array[Symbol]
    # The calls that put a module's methods ahead of a class's own:
    # `Box.prepend(M)`, and `M.prepend_features(Box)`, which prepend runs.
    PREPENDERS = %i[prepend prepend_features].freeze #: Array[Symbol]
    # A definition on a receiver the texts do not name is on either side. A
    # singleton one may be on any object, whose singleton class answers
    # ahead of its class's instance methods. One of instances may be on a
    # singleton class (`class << self; gives :size; end` with a macro that
    # calls define_method), whose instances are classes.
    # @rbs owners: Array[String]?
    # @rbs singleton: bool?
    #: (Array[String]?, bool?) -> bool?
    def self.side(owners, singleton) = owners.nil? || owners.include?(OBJECT) ? nil : singleton

    # What stands among the owners of a method put on one object that is no
    # module: it answers ahead of the methods of the object's class.
    OBJECT = "<object>" #: String

    # Calls an object answers itself that put a method ahead of its class's.
    OBJECT_DEFINERS = %i[define_singleton_method extend].freeze #: Array[Symbol]

    # Calls whose block runs later on a class the text does not name, as a
    # concern's included block runs on each class that includes it.
    HOOKS = %i[included prepended extended inherited class_methods].freeze #: Array[Symbol]
    # Active Support's and Active Model's macros, with the names each
    # defines for a name it is given ("%s").
    MACROS = {
      class_attribute: %w[%s %s= %s?],
      cattr_accessor: %w[%s %s=], mattr_accessor: %w[%s %s=], cattr_reader: %w[%s], mattr_reader: %w[%s],
      cattr_writer: %w[%s=], mattr_writer: %w[%s=],
      thread_cattr_accessor: %w[%s %s=], thread_mattr_accessor: %w[%s %s=], thread_cattr_reader: %w[%s], thread_mattr_reader: %w[%s],
      thread_cattr_writer: %w[%s=], thread_mattr_writer: %w[%s=],
      attr_internal: %w[%s %s=], attr_internal_accessor: %w[%s %s=], attr_internal_reader: %w[%s], attr_internal_writer: %w[%s=],
      attribute: %w[%s %s= %s? %s_before_type_cast %s_was %s_changed?], config_accessor: %w[%s %s=],
      delegate_missing_to: %w[method_missing respond_to_missing?]
    }.freeze #: Hash[Symbol, Array[String]]
    # The macros that define on the class and on its instances.
    BOTH_SIDES = MACROS.keys.grep(/\A(?:class_attribute|config_accessor|(?:thread_)?[cm]attr_)/).freeze #: Array[Symbol]
    METHOD_OBJECTS = ClosedWorld::METHOD_OBJECTS #: Array[Symbol]
    # Active Support's forms of a definer of Ruby's, each read as that one.
    SAME_AS = {
      redefine_method: :define_method, redefine_singleton_method: :define_singleton_method,
      remove_possible_method: :undef_method, remove_possible_singleton_method: :define_singleton_method
    }.freeze #: Hash[Symbol, Symbol]
    # Forwardable's calls, by which arguments name the methods they define:
    # each after the accessor, the last of two or three, or a hash's keys.
    # `delegate` is one of them too, where it is given no more than a hash.
    FORWARDERS = {
      def_delegators: :rest, def_instance_delegators: :rest, def_single_delegators: :rest,
      def_delegator: :last, def_instance_delegator: :last, def_single_delegator: :last,
      instance_delegate: :keys, single_delegate: :keys
    }.freeze #: Hash[Symbol, Symbol]
    # Every call the walk reads as one that defines the names it is given.
    NAMED_DEFINERS = [*DEFINERS, :define_singleton_method, :module_function, *SAME_AS.keys, *MACROS.keys, *FORWARDERS.keys, :delegate, :alias_attribute].freeze #: Array[Symbol]

    # Whether a name may be one that defines, runs code, or hands on a
    # name: a definer, an eval, a send, or a method object.
    # @rbs name: String | Regexp
    #: (String | Regexp) -> bool
    def self.runs?(name)
      every = [*NAMED_DEFINERS, *BODIES, *EVALS, *SENDS, *METHOD_OBJECTS, *PREPENDERS].map(&:to_s)
      name.is_a?(Regexp) ? every.any? { name.match?(_1) } : every.include?(name)
    end

    # Whether an argument list may hand an eval a string of code: any
    # argument but a literal that is not a string. A local, a call, or a
    # constant may hold a string.
    # @rbs arguments: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.code?(arguments)
      arguments.any? do |argument|
        !(argument.is_a?(Prism::SymbolNode) || argument.is_a?(Prism::IntegerNode) || argument.is_a?(Prism::FloatNode) ||
          argument.is_a?(Prism::NilNode) || argument.is_a?(Prism::TrueNode) || argument.is_a?(Prism::FalseNode) || own_text?(argument))
      end
    end

    # Whether a literal string, run as code, can reach no class but the
    # one it runs on: it parses, and names no constant, opens no class or
    # module, defines on no named object, calls nothing on a receiver, and
    # calls no runner, which could take a name or a string of its own.
    # @rbs argument: Prism::Node
    #: (Prism::Node) -> bool
    def self.own_text?(argument)
      return false unless argument.is_a?(Prism::StringNode)

      parsed = Prism.parse(argument.unescaped)
      return false unless parsed.success?

      nodes = [parsed.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ConstantReadNode, Prism::ConstantPathNode,
             Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::ForwardingSuperNode, Prism::SuperNode, Prism::YieldNode
          return false
        when Prism::DefNode
          return false if node.receiver
        when Prism::CallNode
          return false if node.receiver || runs?(node.name.to_s) || node.block.is_a?(Prism::BlockArgumentNode)
        end
      end
      true
    end

    # The source of an interpolated string with each interpolation replaced
    # by a placeholder identifier, and the interpolation nodes in order.
    # @rbs node: Prism::InterpolatedStringNode
    #: (Prism::InterpolatedStringNode) -> [String, Array[Prism::Node]]
    def self.interpolated_template(node)
      slots = [] #: Array[Prism::Node]
      source = node.parts.map do |part|
        if part.is_a?(Prism::StringNode)
          part.unescaped
        else
          slots << part
          "__sigfactory_i#{slots.size - 1}__"
        end
      end.join
      [source, slots]
    end

    # The local a slot reads, when it is one local and nothing else.
    # @rbs slot: Prism::Node
    #: (Prism::Node) -> Symbol?
    def self.slot_local(slot)
      return unless slot.is_a?(Prism::EmbeddedStatementsNode)

      body = slot.statements&.body || []
      node = body.first
      node.name if body.one? && node.is_a?(Prism::LocalVariableReadNode)
    end

    # Whether the block of a call runs on the class around it, or in a test,
    # whose class is below no other one.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.keeps_self?(call)
      return true if TESTS.include?(call.name) || Parameters::ITERATORS.include?(call.name.name)

      return true if call.name == :new && %w[Module Class Struct].include?(call.receiver&.slice&.delete_prefix("::"))

      # A macro of the class, as `scope :placed, -> { all } do`, holds no
      # other class than the one it is called on.
      (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && (call.arguments&.arguments || []).all? { spelled?(_1) }
    end

    # Whether a value is written out and holds no class: a literal, or a
    # lambda, which runs where it is called.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.spelled?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::RegularExpressionNode, Prism::LambdaNode then true
      when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode then node.compact_child_nodes.all? { spelled?(_1) }
      else false
      end
    end

    # The calls of a test whose block defines on the test alone.
    TESTS = (ClosedWorld::SPEC_GROUPS + ClosedWorld::SPEC_EXAMPLES + %i[test setup teardown]).to_set.freeze #: Set[Symbol]

    # Marks in a nesting for any owner and for none.
    ANY = "*" #: String
    NONE = "?" #: String
    # The owner of what a class made from nothing defines, as in
    # `Point = Struct.new(:x) do`. No module, and below no class of the texts,
    # so it answers for nothing else. No constant is written so.
    MADE = "(made)" #: String
    MARKS = [ANY, NONE, MADE].freeze #: Array[String]
    # Calls that yield each element of a literal table to their block.
    EACH = %i[each each_with_index].freeze #: Array[Symbol]
    # Those of a literal hash, whose rows are a key and a value.
    PAIRS = %i[each each_pair each_with_index].freeze #: Array[Symbol]
    KEYS = %i[each_key].freeze #: Array[Symbol]
    # The calls on a constant that leave the keys of its hash as they are.
    KEEPS = %i[keys values key? has_key? include? member? value? key [] fetch dig fetch_values values_at slice except map flat_map filter_map select filter reject find detect any? all? none? sum count size length empty?
               to_a invert merge transform_values transform_keys sort_by min_by max_by group_by partition frozen? blank? present?].freeze #: Array[Symbol]
    # Those that give the hash itself, which the code around them may change.
    SELVES = %i[each each_pair each_key each_value each_with_index].freeze #: Array[Symbol]

    # Whether every name the definition may give stands in a definition of
    # its own: a prepend puts a module of the texts ahead, whose methods the
    # texts define, and a load runs a file of the app, which the caller has
    # read with the others. modules holds the full names of the modules that
    # only the texts define (modules_in), and tree is the definition's text. A
    # name counts as the module of the innermost nesting, since a library may
    # hold one of the name further out, unless the booted app shows the module
    # further out in front of the class (ahead).
    # @rbs definition: Definition
    # @rbs modules: Set[String]
    # @rbs tree: Prism::Node
    # @rbs ahead: Hash[String, Array[String]] -- the modules prepended to each class or module
    #: (Definition, Set[String], Prism::Node, ?ahead: Hash[String, Array[String]]) -> bool
    def self.told_apart?(definition, modules, tree, ahead: {})
      return false unless definition.names.nil?
      return true if definition.label == COMPUTED_LOAD

      written = definition.label[/\Aprepend of ((?:::)?[A-Z][\w:]*)\z/, 1] or return false
      return modules.include?(written.delete_prefix("::")) if written.start_with?("::")

      nesting = nesting_at(tree, definition.offset)
      return true if modules.include?([nesting, written].compact.join("::"))

      shown = ahead.fetch(nesting.to_s, []).select { |name| name == written || name.end_with?("::#{written}") }
      shown.any? && shown.all? { modules.include?(_1) }
    end

    # The full name of the class or module whose body holds the offset, nil
    # at the top.
    # @rbs node: Prism::Node
    # @rbs offset: Integer
    # @rbs nesting: String?
    #: (Prism::Node, Integer, ?String?) -> String?
    def self.nesting_at(node, offset, nesting = nil)
      nesting = nested_name(node, nesting) if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode)
      inner = node.compact_child_nodes.find { _1.location.start_offset <= offset && offset < _1.location.end_offset }
      inner ? nesting_at(inner, offset, nesting) : nesting
    end

    # @rbs node: Prism::ModuleNode | Prism::ClassNode
    # @rbs nesting: String?
    #: (Prism::ModuleNode | Prism::ClassNode, String?) -> String
    def self.nested_name(node, nesting)
      written = node.constant_path.slice
      written.start_with?("::") ? written.delete_prefix("::") : [nesting, written].compact.join("::")
    end

    # A text without one of these words runs no other as code.
    RUNS = /\b(?:#{EVALS.join("|")}|load)\b/ #: Regexp

    # Whether a text may run another one, such as a file that it reads, with a
    # class or a module as self: an eval of code that the text does not hold,
    # or a load into a module. The top of a text is then no proof that self is
    # Ruby's main. A method of the app's own with the name `load` has a
    # constant in front of it, where Ruby's has Kernel or nothing.
    # @rbs text: String
    #: (String) -> bool
    def self.runs_text?(text)
      return false unless text.match?(RUNS)

      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        next false unless node.is_a?(Prism::CallNode)

        name, given = sent(node)
        next given.size > 1 && !own_constant?(node.receiver) if name == :load

        EVALS.include?(name) && !given.empty? && !written_code?(given.first)
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.own_constant?(node)
      (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && node.name != :Kernel
    end

    # Whether the text holds the whole of the code that it runs, but for names
    # that it fills in: a text of another file cannot stand behind a `def`, or
    # in the middle of a word.
    # @rbs code: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.written_code?(code)
      return code.is_a?(Prism::StringNode) unless code.is_a?(Prism::InterpolatedStringNode)

      code.parts.each_with_index.all? do |part, index|
        next true if part.is_a?(Prism::StringNode)

        before = code.parts[index - 1] if index.positive?
        before.is_a?(Prism::StringNode) && before.unescaped.match?(/(?:\bdef |[\w@:.])\z/)
      end
    end

    # The full names of the modules a text defines, and the last names of the
    # constants it writes: a constant may hold a module of a library under a
    # name of the app's.
    # @rbs node: Prism::Node
    # @rbs nesting: String?
    # @rbs found: [Set[String], Set[String]]
    #: (Prism::Node, ?String?, ?[Set[String], Set[String]]) -> [Set[String], Set[String]]
    def self.modules_in(node, nesting = nil, found = [Set.new, Set.new])
      case node
      when Prism::ModuleNode, Prism::ClassNode
        nesting = nested_name(node, nesting)
        found[0] << nesting if node.is_a?(Prism::ModuleNode)
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantTargetNode then found[1] << node.name.to_s
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then found[1] << node.target.name.to_s
      when Prism::ConstantPathTargetNode then found[1] << node.name.to_s
      end
      node.compact_child_nodes.each { modules_in(_1, nesting, found) }
      found
    end

    # The full names of the classes that the texts open and whose objects are
    # neither classes nor modules, as the texts or the booted app show.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[String]
    def self.plain_classes(trees)
      found = Set.new #: Set[String]
      pending = trees.map { [_1, nil] } #: Array[[Prism::Node, String?]]
      while (entry = pending.pop)
        node, nesting = entry
        if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode)
          nesting = nested_name(node, nesting)
          found << nesting if node.is_a?(Prism::ClassNode)
        end
        node.compact_child_nodes.each { pending << [_1, nesting] }
      end
      hierarchy = Hierarchy.new(trees)
      found.select { !hierarchy.module_like?(_1) && hierarchy.shown?(_1) }.to_set
    end

    # The byte ranges of a text whose code a call may run on another self
    # than the text around it says: a block or a lambda, as a callback's.
    # @rbs node: Prism::Node
    # @rbs found: Array[Range[Integer]]
    #: (Prism::Node, ?Array[Range[Integer]]) -> Array[Range[Integer]]
    def self.run_later(node, found = [])
      if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
        found << (node.location.start_offset...node.location.end_offset)
      else
        node.compact_child_nodes.each { run_later(_1, found) }
      end
      found
    end

    # One definition of a name. owners lists the names it may be on (a
    # relative constant may resolve in any enclosing namespace), or nil for
    # any owner; singleton is nil for either side; names lists the names
    # it may define, or nil for any. settled says that it runs in a class
    # body as the text loads, so its order in the file counts.
    # @rbs path: String
    # @rbs offset: Integer
    # @rbs line: Integer
    # @rbs owners: Array[String]?
    # @rbs singleton: bool?
    # @rbs names: Array[String | Regexp]?
    # @rbs label: String
    # @rbs settled: bool
    # @rbs def: bool
    Definition = Data.define(:path, :offset, :line, :owners, :singleton, :names, :label, :settled, :def)

    # What ends the label of a prepend that names its module but not what
    # it is put ahead of.
    TO_ANY = " to any class" #: String

    # Where a node sits: the namespaces around it, innermost last, the
    # side, whether it runs as the text loads, and the strings a block
    # parameter can hold where a literal table settles them. instance says
    # that self is an instance there, as in the body of an instance method,
    # where a definer called on self is the object's own method. own is
    # what self may be where the caller decides it, as in a class method,
    # which a subclass runs with itself as self, or in a module's instance
    # method, which `extend` makes any class's: nil for the namespace
    # around, else the owners, ANY alone for any. space says what the
    # namespace around makes of an instance method's self: "object" in a
    # class whose instances are no modules, "module" where they may be.
    # @rbs nesting: Array[String]
    # @rbs singleton: bool?
    # @rbs settled: bool
    # @rbs bound: Hash[Symbol, Array[String]]
    # @rbs instance: bool
    # @rbs own: Array[String]?
    # @rbs space: String
    # held says that the namespace around may have another name than the
    # one its header gives (HeldConstants).
    # @rbs held: bool
    Scope = Data.define(:nesting, :singleton, :settled, :bound, :instance, :own, :space, :held)

    # What may set a local of a def or a block before a read of it: the
    # nodes that run code there (exposures), the places of its statements,
    # and whether a loop may run one of them again.
    # @rbs exposures: Array[Prism::Node]
    # @rbs statements: Array[[Integer, Integer]]
    # @rbs loops: bool
    Guard = Data.define(:exposures, :statements, :loops)

    # Every definition the texts make, by a def or another way, with the
    # owners and names it may reach (nil for any).
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[Definition]
    def self.definitions(texts) = read(texts)[0]

    # The names the texts make aliases of a runner, each with the runner it
    # may be (WILD for any), as the walks of Redefined.definitions settled
    # them: PlainShadows reads a call by its name through them.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[Symbol | Regexp, Symbol]
    def self.runner_aliases(texts) = read(texts)[1]

    # What makes every call of the texts one that may run a runner, as a
    # clause, or nil where nothing does. A reason names it in place of the
    # calls, which are all the calls of the texts and nothing to change.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.any_call(texts)
      _, aliases, places = read(texts)
      return unless aliases.key?(WILD)
      return "the code makes aliases of aliases further than sigfactory follows them" if places.empty?

      "#{shown(places)} may give any name to a method that defines methods or runs code"
    end

    # The first places of a list, with the total where it holds more.
    # @rbs places: Array[String]
    #: (Array[String]) -> String
    def self.shown(places)
      return places.join(", ") if places.size <= SHOWN

      "#{places.first(SHOWN).join(", ")} (the first #{SHOWN} of #{places.size} places)"
    end

    # How many places a reason names.
    SHOWN = 3 #: Integer

    # How many sets of texts keep what was read of them.
    KEPT = 8 #: Integer

    # The definitions, the runners' aliases, and the places that make an
    # alias of any name, of the last sets of texts read (KEPT), kept since
    # each rule asks the same few sets in turn: the checked files, those
    # with the rest of the app's code, those with its templates.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Array[Definition], Hash[Symbol | Regexp, Symbol], Array[String]]
    def self.read(texts)
      key = [texts, GivenNames.known, GivenNames.whole?].hash #: Integer
      kept = @read ||= {} #: Hash[Integer, [Array[Definition], Hash[Symbol | Regexp, Symbol], Array[String]]]
      read = kept.delete(key) || analyze(texts)
      # One text alone, as each template is asked for, is read faster than
      # the sets it would push out.
      if texts.size > 1
        kept.shift while kept.size >= KEPT
        kept[key] = read
      end
      found, aliases, places = read
      [found.dup, aliases.dup, places]
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Array[Definition], Hash[Symbol | Regexp, Symbol], Array[String]]
    def self.analyze(texts)
      trees = [] #: Array[[String, Prism::Node]]
      texts.each do |path, text|
        result = Trees.of(text)
        trees << [path, result.value] if result.success?
      end
      tables = tables(trees.map(&:last))
      # The methods that run text as code by a name other than eval's, as
      # runners: an alias or a method object of one runs code too.
      templates = templates(trees)
      code = CODE_RUNNERS + (templates.nil? || !templates.empty? ? TEMPLATE_RUNNERS : [])
      handed = {} #: Hash[Prism::Node, Array[String]]
      trees.each { |path, tree| handed.merge!(GivenNames.reads(path, texts.fetch(path), tree)) }
      # The literal arguments of each method a string macro may be.
      macros = macro_calls(trees, handed)
      # A walk reads the aliases of runners the walk before it found, until
      # a walk finds no new one.
      aliases = {} #: Hash[Symbol | Regexp, Symbol]
      procs = runner_objects?(trees.map(&:last))
      unnamed, idle = unnamed_procs(trees, templates)
      found = [] #: Array[Definition]
      hierarchy = Hierarchy.new(trees.map(&:last), handed, blocks: texts.each_value.all? { concern_blocks?(_1) })
      prepends = [] #: Array[[Definition, Array[String]?]]
      assigned = assigned_constants(trees.map(&:last))
      wild = [] #: Array[String]
      walks = 0
      loop do
        walks += 1
        found = runners(trees, templates, aliases:, procs:, idle:) + unnamed
        pairs = [] #: Array[[Array[String | Regexp]?, Array[String | Regexp]? | Symbol, String]]
        prepends = []
        trees.each { |path, tree| Walk.new(path, tables, found, hierarchy, nil, aliases, pairs, prepends, assigned, code, macros, handed).visit(tree, Scope.new(nesting: [], singleton: false, settled: true, bound: {}, instance: false, own: nil, space: "module", held: false)) }
        seen = alias_map(pairs, procs, code)
        # A walk that takes every call for a runner reads no alias, so the
        # places come from the walk before it.
        wild |= pairs.select { |new_names, old_names, _| new_names.nil? && !stands(old_names, seen, procs, code).empty? }.map(&:last)
        break if seen == aliases || walks == 5

        # Aliases of aliases that four walks did not settle may be any.
        aliases = walks == 4 ? { WILD => WILD } : seen
      end
      found = without_options(found)
      # A gem's executable by literal names is settled only where nothing
      # may give Gem another bin_path.
      # The names of each prepend say whether that one may.
      named = handed_blocks(found, prepends, hierarchy, trees)
      if gem_bin_reopened?(named, trees)
        places = found.to_set { [_1.path, _1.offset] }
        found.concat(runners(trees, templates, aliases:, procs:, idle:, gem_bin: false).reject { places.include?([_1.path, _1.offset]) })
        named = handed_blocks(found, prepends, hierarchy, trees)
      end
      [named, aliases, wild]
    end

    # The literals in a node that name a method and run none there: a key of
    # a hash, a value that is compared (`node["action"] == "prepend"`, one
    # that a `when` gives, one in a list that `include?` asks), and the name
    # that a send gives, which the walk reads as the call itself.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.said(node)
      case node
      when Prism::AssocNode then [node.key]
      when Prism::WhenNode then node.conditions
      when Prism::CallNode
        given = node.arguments&.arguments || []
        case node.name
        when :==, :!=, :eql?, :equal? then [node.receiver, *given].compact
        when :include? then (list = node.receiver).is_a?(Prism::ArrayNode) ? list.elements : []
        # A prepend of no argument is one the walk does not read.
        when :send, :__send__, :public_send then given.size > 1 ? given.take(1) : []
        else []
        end
      else []
      end
    end

    # The values of the options that a call writes, each a literal under a
    # literal key: `app.use(Metrics, instrument: :prepend)`.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.options(call)
      options = call.arguments&.arguments&.last
      return [] unless options.is_a?(Prism::KeywordHashNode)

      options.elements.filter_map { |each| each.value if each.is_a?(Prism::AssocNode) && each.key.is_a?(Prism::SymbolNode) }
    end

    # The definitions without a prepend that the texts name only as an option
    # of a library's method, which is a word to it, as `:define_method` is
    # there. A method of the texts may run the name on.
    # @rbs found: Array[Definition]
    #: (Array[Definition]) -> Array[Definition]
    def self.without_options(found)
      return found if found.none? { _1.label.include?(" for an option of ") }

      names = found.flat_map { _1.names || [] }
      found.reject do |each|
        to = each.label[/\Aprepend(?:_features)? named as a value for an option of (.*)\z/, 1]
        to && [to, *("initialize" if to == "new")].none? { |name| names.any? { |own| own === name } }
      end
    end

    # Whether each line of the text that names class_methods calls it with
    # a block, so the text gives no other body to Active Support's method.
    # @rbs text: String
    #: (String) -> bool
    def self.concern_blocks?(text)
      return true unless text.include?("class_methods")

      text.each_line.all? { |line| !line.match?(/\bclass_methods\b/) || line.match?(/\A\s*(?:#|class_methods (?:do|\{)[^:"'%]*\Z)/) }
    end

    # The statements that give a def of their class another name.
    COPIES = %w[alias alias_method].freeze #: Array[String]

    # Whether the definition is such a statement, for one name that its text
    # writes.
    # @rbs definition: Definition
    #: (Definition) -> bool
    def self.copy?(definition) = COPIES.include?(definition.label) && definition.settled && definition.names&.size == 1 && definition.names&.first.is_a?(String)

    # The place of each def ("path", line) that another definition may
    # replace, with the reason. With static, only the definitions the text
    # settles count: one whose names or owners it leaves open (a computed
    # name, a string of code, a send, method object, or alias that may be
    # any runner, a receiver it does not name) is taken to define nothing.
    # That is the static hypothesis: the defs a static reading of the
    # source finds are the ones that answer at run time. The caller records
    # it beside every type it gives under it.
    # @rbs texts: Hash[String, String]
    # among has the definitions that count, where files beside the texts may
    # hold some too.
    # @rbs static: bool
    # @rbs among: Array[Definition]?
    #: (Hash[String, String], ?static: bool, ?among: Array[Definition]?) -> Hash[[String, Integer], String]
    def self.places(texts, static: false, among: nil)
      found = among || definitions(texts)
      found = found.reject { open?(_1) } if static
      reasons = {} #: Hash[[String, Integer], String]
      found.select { _1.def && texts.key?(_1.path) }.each do |mine|
        other = other(mine, found)
        next unless other

        why = if other.def then "a def at #{other.path}:#{other.line} defines it again"
              elsif other.label == ANY_CALL then "#{any_call(texts)}, so any call may replace it or a method it calls"
              else "#{other.label} at #{other.path}:#{other.line} may replace it"
              end
        reasons[[mine.path, mine.line]] ||= why
      end
      reasons
    end

    # The first of the definitions that may replace the one.
    # @rbs mine: Definition
    # @rbs found: Array[Definition]
    #: (Definition, Array[Definition]) -> Definition?
    def self.other(mine, found) = found.find { |each| !each.equal?(mine) && same?(mine, each) && !before?(each, mine) }

    # What ends the label of a call that runs a block it is handed as the
    # body of a class or an object (`Order.class_eval(&body)`).
    HANDED = "a block it is passed" #: String

    # The definitions with the names of each prepend (prepended), and those
    # of each call that runs a block it is handed. Such a block is one that a
    # text writes, or the lambda of one, so it defines no name but those that
    # a block of the texts defines, each of which is one of the definitions
    # already. A symbol handed as a block calls the method of its name, which
    # BlockSymbols and proc_symbol read, and a method object keeps its own
    # self. What a library writes in a block of its own is the library's
    # code, as what it does with a class it is handed.
    #
    # A block may prepend a module, whose names wait for the names here, so
    # both are read again until neither gains one.
    # @rbs found: Array[Definition]
    # @rbs prepends: Array[[Definition, Array[String]?]]
    # @rbs hierarchy: Hierarchy
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[Definition], Array[[Definition, Array[String]?]], Hierarchy, Array[[String, Prism::Node]]) -> Array[Definition]
    def self.handed_blocks(found, prepends, hierarchy, trees)
      return prepended(found, prepends, hierarchy) if found.none? { _1.label.end_with?(HANDED) }

      blocks = trees.to_h { |path, tree| [path, run_later(tree) + evaluated(tree)] }
      names = [] #: Array[String | Regexp]
      loop do
        named = prepended(found.map { _1.label.end_with?(HANDED) ? _1.with(names:) : _1 }, prepends, hierarchy)
        held = named.select { |each| !each.label.end_with?(HANDED) && blocks.fetch(each.path, []).any? { |range| range.cover?(each.offset) } }
        return prepended(found, prepends, hierarchy) if held.any? { _1.names.nil? }

        more = names | held.flat_map { _1.names || [] }
        return named if more.size == names.size

        names = more
      end
    end

    # The places of the strings that a text runs as code, whose blocks no
    # other reader places.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Range[Integer]]
    def self.evaluated(tree)
      nodes = [tree] #: Array[Prism::Node]
      nodes.filter_map do |node|
        nodes.concat(node.compact_child_nodes)
        node.location.start_offset...node.location.end_offset if node.is_a?(Prism::CallNode) && node.arguments && (ClosedWorld::STRING_EVALS + SENDS).include?(node.name)
      end
    end
    private_class_method :evaluated
    private_class_method :handed_blocks

    # The definitions with the names of each prepend: the instance methods
    # the texts define on the module it names, or any name where it names
    # a module the texts do not define, one that mixes in another, or one
    # that a definition of any name may reach. With static, the mixins and
    # definitions the texts leave open count for nothing, as the static
    # hypothesis takes them.
    # @rbs found: Array[Definition]
    # @rbs prepends: Array[[Definition, Array[String]?]]
    # @rbs hierarchy: Hierarchy
    # @rbs static: bool
    #: (Array[Definition], Array[[Definition, Array[String]?]], Hierarchy, ?static: bool) -> Array[Definition]
    def self.prepended(found, prepends, hierarchy, static: false)
      # A module gets another by `Class.new.include(M)` only once `new` has
      # been replaced. So the first text that replaces it does so with the
      # names that hold while it is Ruby's own.
      named = named_prepends(found, prepends, hierarchy, static:)
      return named if hierarchy.keeps_new?(named)

      hierarchy.replaced_new!
      named_prepends(found, prepends, hierarchy, static:)
    end

    # @rbs found: Array[Definition]
    # @rbs prepends: Array[[Definition, Array[String]?]]
    # @rbs hierarchy: Hierarchy
    # @rbs static: bool
    #: (Array[Definition], Array[[Definition, Array[String]?]], Hierarchy, static: bool) -> Array[Definition]
    def self.named_prepends(found, prepends, hierarchy, static:)
      # A mixer of the app's own on a module may put any module in.
      mixers = ClosedWorld::MIXERS.map(&:to_s)
      replaced = !static && found.any? do |each|
        each.names&.any? { |name| name.is_a?(Regexp) ? mixers.any? { name.match?(_1) } : mixers.include?(name) } && (each.owners.nil? || each.owners.any? { hierarchy.module_like?(_1) })
      end

      named = prepends.to_h do |definition, modules|
        own = modules && !replaced ? hierarchy.own_modules(modules, static:) : nil
        held = own && found.select { |each| each.singleton != true && each.owners&.any? { own.include?(_1) } }
        # With static, a definition whose names are open defines nothing.
        held = held.reject { !_1.def && _1.names.nil? } if held && static
        names = held && !held.any? { _1.names.nil? } ? (held.flat_map { _1.names || [] } | hierarchy.stray_names) : nil
        [definition.object_id, [names, names && class_names(found, own || [], hierarchy, static:)]]
      end
      found.flat_map do |each|
        next [each] unless named.key?(each.object_id)

        names, beside = named.fetch(each.object_id)
        # A prepend into a singleton class puts nothing beside it.
        next [each.with(names:)] if each.singleton || static
        # A module of unknown names may hold such methods too.
        next [each.with(names:, singleton: names ? each.singleton : nil)] if names.nil? || beside&.empty?

        [each.with(names:), each.with(names: beside, singleton: true)]
      end
    end

    # The names that Active Support puts ahead in the singleton class of what
    # one of the modules is prepended to: those of its ClassMethods and of
    # its class_methods blocks, or nil where the texts do not settle them.
    # @rbs found: Array[Definition]
    # @rbs own: Array[String]
    # @rbs hierarchy: Hierarchy
    # @rbs static: bool
    #: (Array[Definition], Array[String], Hierarchy, ?static: bool) -> Array[String]?
    def self.class_names(found, own, hierarchy, static: false)
      return if hierarchy.assigned?("ClassMethods")

      names = hierarchy.class_blocks(own) or return
      sides = own.map { "#{_1}::ClassMethods" }.select { hierarchy.module_named?(_1) }
      return names if sides.empty?

      reached = hierarchy.own_modules(sides, static:) or return
      held = found.select { |each| each.singleton != true && each.owners&.any? { reached.include?(_1) } }
      held.any? { _1.names.nil? } ? nil : names | held.flat_map { _1.names || [] } | hierarchy.stray_names
    end

    # Whether a definition leaves its names or its owners open, so only
    # what runs can say what it defines.
    # @rbs definition: Definition
    #: (Definition) -> bool
    def self.open?(definition) = !definition.def && (definition.names.nil? || definition.owners.nil?)

    # The visibility calls a new module's block may make beside its defs:
    # they change no name the module answers.
    VISIBILITY = %i[private public protected].freeze #: Array[Symbol]

    # The names a value may be, where every value it ends with is a literal.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[String]?
    def self.literal_values(node)
      case node
      when Prism::SymbolNode then [node.unescaped]
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? literal_values(body.body.first) : nil
      when Prism::IfNode, Prism::UnlessNode
        arms = [node.statements, node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause]
        values = arms.map do |arm|
          arm = arm.statements if arm.is_a?(Prism::ElseNode)
          arm.is_a?(Prism::StatementsNode) && arm.body.one? ? literal_values(arm.body.first) : (arm.is_a?(Prism::IfNode) ? literal_values(arm) : nil)
        end
        values.all? ? values.flatten.uniq : nil
      end
    end

    # The locals of a text that hold a module `Module.new` made from a
    # block of plain defs, each with the names of those defs. A prepend of
    # one puts only those names ahead, wherever it runs. A local counts
    # only where the text writes it once and reads it only as the argument
    # of a mixin, so nothing else can reach the module to add a method,
    # and not where the text may set a local by name (binding, eval).
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Hash[Symbol, Array[String]]
    def self.new_modules(tree)
      writes = Hash.new(0) #: Hash[Symbol, Integer]
      made = {} #: Hash[Symbol, Array[String]?]
      bad = Set.new #: Set[Symbol]
      open = false
      stack = [[tree, nil, nil]] #: Array[[Prism::Node, Prism::Node?, Prism::Node?]]
      while (entry = stack.pop)
        node, parent, above = entry
        case node
        when Prism::LocalVariableWriteNode
          writes[node.name] += 1
          made[node.name] = new_module_names(node.value)
        when Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
             Prism::LocalVariableTargetNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode,
             Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::RestParameterNode,
             Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
          name = node.name
          writes[name] += 2 if name
        when Prism::LocalVariableReadNode
          # Only right under the arguments of include, prepend, or extend.
          mixed = parent.is_a?(Prism::ArgumentsNode) && above.is_a?(Prism::CallNode) && %i[include prepend extend].include?(above.name)
          bad << node.name unless mixed
        when Prism::CallNode
          open = true if %i[binding local_variable_set eval].include?(node.name)
        end
        node.compact_child_nodes.each { stack << [_1, node, parent] }
      end
      return {} if open

      made.filter_map { |name, names| [name, names] if names && writes[name] == 1 && !bad.include?(name) }.to_h
    end

    # The names of the defs of a `Module.new` block that holds only plain
    # defs and visibility calls, or nil for any other value.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> Array[String]?
    def self.new_module_names(value)
      return unless value.is_a?(Prism::CallNode) && value.name == :new && value.arguments.nil?
      return unless (receiver = value.receiver) && %w[Module ::Module].include?(Outline.written(receiver))

      value.block ? names_of_block(value.block) : []
    end

    # The names of the defs of a block that holds only plain defs and
    # visibility calls, or nil for any other.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> Array[String]?
    def self.names_of_block(block)
      return unless block.is_a?(Prism::BlockNode) && block.parameters.nil?

      body = block.body
      none = [] #: Array[Prism::Node]
      statements = body.nil? ? none : (body.is_a?(Prism::StatementsNode) ? body.body : nil)
      return if statements.nil?

      names = [] #: Array[String]
      statements.each do |statement|
        if statement.is_a?(Prism::DefNode) && statement.receiver.nil? && !nests_def?(statement.body)
          names << statement.name.to_s
        elsif statement.is_a?(Prism::CallNode) && statement.receiver.nil? && VISIBILITY.include?(statement.name) && statement.block.nil? &&
              (statement.arguments.nil? || statement.arguments&.arguments&.all? { _1.is_a?(Prism::SymbolNode) })
          next
        else
          return
        end
      end
      names
    end

    # Whether a def's body holds a def or a class body, which define on
    # whatever self is when the method runs.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.nests_def?(node)
      return false if node.nil?
      return true if node.is_a?(Prism::DefNode) || node.is_a?(Prism::SingletonClassNode)

      node.compact_child_nodes.any? { nests_def?(_1) }
    end

    # Kernel#load runs a file as code, and a template's methods run its
    # text as Ruby where the texts name a template class (ERB's, Erubi's).
    CODE_RUNNERS = %i[load].freeze #: Array[Symbol]
    TEMPLATE_RUNNERS = %i[result run result_with_hash def_method def_class def_module].freeze #: Array[Symbol]
    TEMPLATES = /\b(?:ERB|Erubi|Erubis)\b/ #: Regexp

    # The calls that run text as Ruby by a name other than eval's, each a
    # definition of any name on any owner: an instruction sequence's eval
    # (`RubyVM::InstructionSequence.compile(text).eval`), a template's
    # result, run, or def_method where the texts name a template class, and
    # a `load` of a path the text does not settle (Kernel#load, which
    # Marshal's load is not), which runs a file again each time, and may
    # run one that no text is, as a script; each by a send of its literal
    # name too. A require loads a library file once: one of the texts is
    # read where it is, and another is code outside the texts, which no
    # rule here reads; that it is no file the program wrote is part of
    # ClosedWorld::METHOD_PREMISE. A load of a gem's executable by literal names
    # (`load Gem.bin_path("rake", "rake")`, as a Bundler binstub writes) is
    # the same: it runs a file of a gem, which is code outside the texts as
    # the gem's library files are, and never one of the app's own files.
    # A load of a script beside the file, by the local a Bundler binstub
    # writes it to, is settled too where the file is such a script
    # (Redefined.script_load?).
    # templates is what Redefined.templates gives: nil where any receiver
    # may hold a template. aliases and procs are what the walk found of the
    # runners' aliases and method objects; with no aliases, no load by a
    # local is settled.
    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs templates: Hash[String, Array[Symbol]]?
    # @rbs aliases: Hash[Symbol | Regexp, Symbol]?
    # @rbs procs: bool
    # @rbs gem_bin: bool
    # @rbs idle: Set[Prism::Node] -- the block arguments that run nothing (BlockSymbols)
    #: (Array[[String, Prism::Node]], Hash[String, Array[Symbol]]?, ?aliases: Hash[Symbol | Regexp, Symbol]?, ?procs: bool, ?gem_bin: bool, ?idle: Set[Prism::Node]) -> Array[Definition]
    def self.runners(trees, templates, aliases: nil, procs: true, gem_bin: true, idle: Set.new)
      found = [] #: Array[Definition]
      paths = trees.map { |path, _| File.expand_path(path, "/") }
      code = RUNNERS + CODE_RUNNERS + (templates.nil? || !templates.empty? ? TEMPLATE_RUNNERS : [])
      own = defined_names(trees.map(&:last))
      answered = nil #: Set[Prism::Node]?
      trees.each do |path, tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          # A runner's name made a proc (`each(&:result)`,
          # `:define_method.to_proc.call(Box, :x) { }`) runs it on whatever
          # the proc is called with, any name on any owner.
          if (symbol = proc_symbol(node)) && code.include?(symbol)
            next if idle.include?(node)

            found << Definition.new(path:, offset: node.location.start_offset, line: node.location.start_line, owners: nil, singleton: nil,
                                    names: nil, label: "to_proc of #{symbol}", settled: false, def: false)
            next
          end
          next unless node.is_a?(Prism::CallNode)

          arguments = node.arguments&.arguments || []
          name = node.name
          # A send of a literal name is the call of that name.
          sent = ""
          if %i[send __send__ public_send].include?(name) && (literal = literal_name(arguments.first))
            sent = "#{name} of "
            name = literal
            arguments = arguments.drop(1)
          end
          label = case name
                  when :eval then "eval of an instruction sequence" if arguments.empty? && node.receiver
                  when :result, :run, :result_with_hash, :def_method, :def_class, :def_module then "#{name} of a template" if template?(node.receiver, templates, path)
                  when :load
                    # The call may reach a def of the class it is in.
                    if name == node.name && kernel?(node.receiver) && (answered ||= OwnLoads.new(trees.map(&:last)).calls).include?(node) then nil
                    elsif kernel?(node.receiver) && !into_main?(arguments) then "load into a module"
                    elsif kernel?(node.receiver) && computed?(arguments.first) && !(gem_bin && gem_bin?(arguments.first)) &&
                       !(aliases && !procs && script_load?(arguments.first, tree, path, paths, aliases)) &&
                       !(arguments.first.is_a?(Prism::CallNode) && (file = AppPaths.new(path, tree, linked: true, own:).placed(arguments.first)) && paths.include?("/#{file}"))
                      COMPUTED_LOAD
                    end
                  end
          next unless label

          found << Definition.new(path:, offset: node.location.start_offset, line: node.location.start_line, owners: nil, singleton: nil,
                                  names: nil, label: "#{sent}#{label}", settled: false, def: false)
        end
      end
      found
    end

    # The places that make a proc of a value whose name the texts do not
    # show (BlockSymbols), each a definition of any name on any owner, since
    # the name may be one of the runners. With them, the block arguments that
    # name a runner and run nothing.
    # @rbs trees: Array[[String, Prism::Node]]
    # @rbs templates: Hash[String, Array[Symbol]]?
    #: (Array[[String, Prism::Node]], Hash[String, Array[Symbol]]?) -> [Array[Definition], Set[Prism::Node]]
    def self.unnamed_procs(trees, templates)
      code = CODE_RUNNERS + (templates.nil? || !templates.empty? ? TEMPLATE_RUNNERS : [])
      symbols = BlockSymbols.new(trees) { |name| runs?(name) || code.include?(Literal.symbol(name)) }
      found = symbols.places.map do |path, node|
        Definition.new(path:, offset: node.location.start_offset, line: node.location.start_line, owners: nil, singleton: nil,
                       names: nil, label: "a proc of a name the text does not give", settled: false, def: false)
      end
      [found, symbols.idle]
    end
    private_class_method :unnamed_procs

    # Whether a load with the arguments gives the defs at the top of the file
    # to Object or to a module that nothing else holds. `load path, Late`
    # gives them to Late, and so may a value the text does not show: no text
    # then says what Late defines, whichever file the path names.
    # @rbs arguments: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.into_main?(arguments)
      arguments.drop(1).all? { _1.is_a?(Prism::TrueNode) || _1.is_a?(Prism::FalseNode) || _1.is_a?(Prism::NilNode) }
    end
    private_class_method :into_main?

    # Whether one of the trees defines a name (AppPaths.defined), read when
    # the first is asked for.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> ^(String) -> bool
    def self.defined_names(trees)
      own = nil #: Set[String]?
      ->(name) { (own ||= AppPaths.defined(trees)).include?(name) }
    end

    # The files among the texts that a load in one of them runs, by a path
    # that the text settles (AppPaths). A load of any other path is a
    # definition of its own (COMPUTED_LOAD).
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.loaded(texts)
      found = Set.new #: Set[String]
      calls = texts.filter_map { |path, text| [path, Trees.of(text).value] if text.match?(/\bload\b/) } #: Array[[String, Prism::Node]]
      own = defined_names([]) #: ^(String) -> bool
      calls.each do |path, tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode)

          given = node.arguments&.arguments || []
          given = given.drop(1) if %i[send __send__ public_send].include?(node.name) && literal_name(given.first) == :load
          next unless given.size < (node.arguments&.arguments || []).size || node.name == :load

          argument = given.first
          named = argument.is_a?(Prism::StringNode) ? argument.unescaped.delete_prefix("./") : argument && AppPaths.new(path, tree, linked: true, own:).placed(argument)
          found << named if named && texts.key?(named)
        end
      end
      found
    end

    # The name a node makes a proc of: a block argument of a literal
    # symbol, or to_proc called on one.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def self.proc_symbol(node)
      held = case node
             when Prism::BlockArgumentNode then node.expression
             when Prism::CallNode then node.receiver if node.name == :to_proc
             end
      literal_name(held) if held.is_a?(Prism::SymbolNode)
    end

    # Whether a receiver may hold a template: any receiver where templates
    # is nil, else a template made in place (`ERB.new(text)`) or a local
    # of the file that only ever holds one.
    # @rbs receiver: Prism::Node?
    # @rbs templates: Hash[String, Array[Symbol]]?
    # @rbs path: String
    #: (Prism::Node?, Hash[String, Array[Symbol]]?, String) -> bool
    def self.template?(receiver, templates, path)
      return false if receiver.nil?
      return true if templates.nil?

      made?(receiver) || receiver.is_a?(Prism::LocalVariableReadNode) && (templates[path] || []).include?(receiver.name)
    end

    # Whether a node makes a template: `new` on a template class.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.made?(node)
      node.is_a?(Prism::CallNode) && node.name == :new && !(receiver = node.receiver).nil? &&
        TEMPLATE_CLASSES.include?(Outline.written(receiver).to_s.delete_prefix("::"))
    end

    # The calls on a template that hand it to no other code: its runners
    # and the setters of where its text came from, directly or by a send
    # of the literal name. Any other, as `dup` or `tap`, may pass it on.
    TEMPLATE_USES = %i[filename= lineno= location= src encoding].freeze #: Array[Symbol]

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.template_use?(call)
      name = call.name
      if %i[send __send__ public_send].include?(name)
        literal = literal_name(call.arguments&.arguments&.first)
        return false unless literal

        name = literal
      end
      (TEMPLATE_RUNNERS + TEMPLATE_USES).include?(name) && call.block.nil?
    end

    # The template classes whose objects run their text as Ruby.
    TEMPLATE_CLASSES = %w[ERB Erubi::Engine Erubis::Eruby].freeze #: Array[String]

    # Where the texts hold templates: for each file that makes one, the
    # locals that hold one, or nil where a template may reach a receiver
    # the texts do not follow. A file follows a template only where every
    # name of a template class in it is ERB::Util, whose helpers escape
    # text and run none, or a `new` whose template is the receiver of a
    # call or the value of a local that is read only as the receiver of
    # calls, where the write is a statement whose value nothing takes. Any
    # other mention, as a subclass, a constant held in a value,
    # or the class's name in a string, may hand a template to
    # any receiver. The word that opens and closes a heredoc (`<<~ERB`) is no
    # part of its string and names nothing, and neither does a word in a text
    # for people or a shell (`step "Style: ERB"`).
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[[String, Prism::Node]]) -> Hash[String, Array[Symbol]]?
    def self.templates(trees)
      found = {} #: Hash[String, Array[Symbol]]
      trees.each do |path, tree|
        text = tree.slice
        total = text.scan(TEMPLATES).size
        next if total.zero?

        # A comment runs nothing, so a name in one is no use of the class.
        total -= Prism.parse_comments(text).sum { _1.slice.scan(TEMPLATES).size }
        total -= heredoc_words(tree).sum { _1.scan(TEMPLATES).size } if total.positive? && text.include?("<<")
        total -= prose(tree, trees).sum { _1.scan(TEMPLATES).size } if total.positive?
        next if total.zero?

        seen = 0
        dropped = dropped_writes(tree)
        locals = [] #: Array[Symbol]
        reads = [] #: Array[[Prism::LocalVariableReadNode, Prism::Node?]]
        stack = [[tree, nil, nil]] #: Array[[Prism::Node, Prism::Node?, Prism::Node?]]
        while (entry = stack.pop)
          node, parent, above = entry
          reads << [node, parent] if node.is_a?(Prism::LocalVariableReadNode)
          if (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && !parent.is_a?(Prism::ConstantPathNode) &&
             (written = Outline.written(node).to_s.delete_prefix("::")).match?(TEMPLATES)
            seen += node.slice.scan(TEMPLATES).size
            next if written == "ERB::Util" || written.start_with?("ERB::Util::")
            return nil unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && made?(parent)

            if above.is_a?(Prism::CallNode) && above.receiver.equal?(parent) && template_use?(above)
              found[path] ||= []
            elsif above.is_a?(Prism::LocalVariableWriteNode) && above.value.equal?(parent) && dropped.any? { _1.equal?(above) }
              locals << above.name
              found[path] ||= []
            else
              return nil
            end
            next
          end
          node.compact_child_nodes.each { stack << [_1, node, parent] }
        end
        # A name the walk did not account for is in a string.
        return nil unless seen == total

        reads.each do |read, parent|
          next unless locals.include?(read.name)
          return nil unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(read) && template_use?(parent)
        end
        (found[path] ||= []).concat(locals.uniq) unless locals.empty?
      end
      found
    end

    # The words that open and close the heredocs of a text.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.heredoc_words(tree)
      words = [] #: Array[String]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode
          opening = node.opening_loc&.slice
          words.push(opening, node.closing_loc&.slice.to_s) if opening&.start_with?("<<")
        end
      end
      words
    end
    private_class_method :heredoc_words

    # The strings of a text that name no class: a command for a shell, and a
    # text for people. A constant's name holds no space, but code can cut one
    # out of a longer string (`"ERB,Haml".split(",")`), so a text for people
    # is only what stands as an argument of a call with no receiver whose
    # method the app does not write (`step "Style: ERB"`, `raise "No ERB"`).
    # @rbs tree: Prism::Node
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Prism::Node, Array[[String, Prism::Node]]) -> Array[String]
    def self.prose(tree, trees)
      found = [] #: Array[String]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        strings = case node
                  when Prism::XStringNode, Prism::InterpolatedXStringNode then [node]
                  when Prism::CallNode
                    next unless node.receiver.nil? && !EVALS.include?(node.name) && !SENDS.include?(node.name)

                    node.arguments&.arguments || next
                  else next
                  end
        parts = strings.flat_map do |string|
          case string
          when Prism::StringNode, Prism::XStringNode then [string.content_loc.slice]
          when Prism::InterpolatedStringNode, Prism::InterpolatedXStringNode then string.parts.filter_map { _1.content_loc.slice if _1.is_a?(Prism::StringNode) }
          else []
          end
        end
        parts = parts.select { _1.match?(TEMPLATES) }
        next if parts.empty? || parts.none? { _1.b.strip.match?(/[^\w:]/n) }

        found.concat(parts) unless node.is_a?(Prism::CallNode) && trees.any? { |_, each| each.slice.match?(/(?:\b(?:def|alias)\s+(?:self\.)?|:["']?)#{Regexp.escape(node.name.name)}(?![\w?!])/) }
      end
      found
    end
    private_class_method :prose

    # The local writes of a text whose own value nothing takes: a statement
    # that is not the last of its body, or any statement at the top of the
    # file. The last statement of a def, a block, a lambda, a class body, or
    # a begin is the value of that body, and a write inside another
    # expression (`other = (t = ERB.new(...))`) is that expression's value,
    # so the template written there may reach any receiver.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::LocalVariableWriteNode]
    def self.dropped_writes(tree)
      found = [] #: Array[Prism::LocalVariableWriteNode]
      top = tree.is_a?(Prism::ProgramNode) ? tree.statements : nil
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::StatementsNode)

        body = node.body
        body.each_with_index do |statement, index|
          next unless statement.is_a?(Prism::LocalVariableWriteNode)

          found << statement if node.equal?(top) || index < body.size - 1
        end
      end
      found
    end

    # The names each send of a
    # computed name may send, by path and line, where the name is the key a
    # block takes from attachment_reflections
    # (`record.attachment_reflections.each { |name, _| record.send(name) }`):
    # such a key is the name of an attachment some Active Record class of
    # the booted app declares (names, which the attachment names contract
    # reads). The key must be the block's first parameter of two or more
    # for each and each_pair, or its first for each_key and keys.each, and
    # the block never writes it. Nothing is settled where a text may give
    # attachment_reflections other keys after the boot (attachments_moved?)
    # or makes a binding. A line where any send is not settled so is left
    # out.
    # A computed instance_variable_set on self counts only outside plain:
    # the names of the classes and modules no Active Record object is an
    # instance of or mixes in, whose own variables no reader of
    # attachment_reflections reads.
    # @rbs texts: Hash[String, String]
    # @rbs names: Array[String]
    # @rbs plain: Set[String]
    #: (Hash[String, String], Array[String], ?Set[String]) -> Hash[[String, Integer], Array[String]]
    def self.attachment_sends(texts, names, plain = Set.new)
      return {} if names.empty?

      trees = [] #: Array[[String, Prism::Node]]
      texts.each do |path, text|
        result = Trees.of(text)
        trees << [path, result.value] if result.success?
      end
      return {} if trees.any? { |_, tree| binds?(tree) }

      attaching = trees.flat_map { |_, tree| attaching_modules(tree) }.to_set
      return {} if trees.any? { |_, tree| attachments_moved?(tree, nil, false, attaching, plain, nil) }

      found = {} #: Hash[[String, Integer], Array[String]]
      open = Set.new #: Set[[String, Integer]]
      trees.each { |path, tree| key_sends_in(tree, path, [], names, found, open) }
      found.reject { |key, _| open.include?(key) }.transform_values(&:uniq)
    end

    # The reads of the hash attachment_reflections gives that change
    # nothing, so a call on it that is none of them may change its keys.
    ATTACHMENT_READS = %i[each each_pair each_key each_value keys values key? include? [] fetch dig size length empty? any?].freeze #: Array[Symbol]
    # The names whose call, def, or mention may give attachment_reflections
    # another value or another reader.
    ATTACHMENT_WRITERS = %w[attachment_reflections= add_attachment_reflection @attachment_reflections].freeze #: Array[String]
    # The calls that add an attachment to the class they run on.
    ATTACHING = %i[has_one_attached has_many_attached].freeze #: Array[Symbol]
    # The blocks a class or module body runs as it loads, or as a module
    # it makes is mixed in, where a call of ATTACHING is still one of the
    # boot's.
    AT_LOAD = %i[included prepended class_eval on_load].freeze #: Array[Symbol]
    # The calls whose block runs on another self.
    REBINDS = %i[instance_eval instance_exec class_eval class_exec module_eval module_exec define_method define_singleton_method on_load].freeze #: Array[Symbol]

    # The last names of the modules whose text calls one of ATTACHING, so a
    # mix-in of one after the boot adds an attachment.
    # @rbs node: Prism::Node
    # @rbs within: String?
    #: (Prism::Node, ?String?) -> Array[String]
    def self.attaching_modules(node, within = nil)
      case node
      when Prism::ModuleNode, Prism::ClassNode
        within = node.constant_path.slice.split("::").last
      when Prism::CallNode
        return [within].compact + node.compact_child_nodes.flat_map { attaching_modules(_1, within) } if ATTACHING.include?(node.name) && node.receiver.nil?
      end
      node.compact_child_nodes.flat_map { attaching_modules(_1, within) }
    end

    # Whether a text may give attachment_reflections other keys or another
    # reader after the boot: a write of it (its writer, Active Storage's
    # add_attachment_reflection, its instance variable) or any mention of
    # those names or of the reader as a value, a def of the reader, a call
    # of the reader whose hash is not the receiver of a read that changes
    # nothing, a call of ATTACHING in a def, a lambda, or a block a load
    # does not run, a mix-in of a module that calls one in a def, and
    # instance_variable_set or remove_instance_variable by a name the text
    # does not give, unless on self in a def of a class or module of plain
    # (nesting is the one the text is in) where no block may have given
    # self another object.
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs late: bool
    # @rbs attaching: Set[String]
    # @rbs plain: Set[String]
    # @rbs nesting: String?
    #: (Prism::Node, Prism::Node?, bool, Set[String], Set[String], String?) -> bool
    def self.attachments_moved?(node, parent, late, attaching, plain, nesting)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice.delete_prefix("::")
        nesting = nesting && !node.constant_path.slice.start_with?("::") ? "#{nesting}::#{written}" : written
      when Prism::SingletonClassNode
        nesting = nil
      when Prism::DefNode
        return true if node.name.to_s.start_with?("attachment_reflections")

        late = true
      when Prism::LambdaNode
        late = true
      when Prism::BlockNode
        late = true unless parent.is_a?(Prism::CallNode) && AT_LOAD.include?(parent.name) && !late
        nesting = nil if parent.is_a?(Prism::CallNode) && REBINDS.include?(parent.name)
          when Prism::SymbolNode, Prism::StringNode then
        return true if ATTACHMENT_WRITERS.include?(node.unescaped) || node.unescaped == "attachment_reflections"
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOperatorWriteNode,
           Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableTargetNode
        return true if node.name == :@attachment_reflections
      when Prism::CallNode
        return true if ATTACHMENT_WRITERS.include?(node.name.to_s)
        return true if node.name == :attachment_reflections && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && ATTACHMENT_READS.include?(parent.name))
        return true if late && ATTACHING.include?(node.name)
        return true if late && %i[include prepend extend].include?(node.name) && (node.arguments&.arguments || []).any? { attaching.include?(_1.slice.split("::").last) }

        if %i[instance_variable_set remove_instance_variable].include?(node.name)
          first = node.arguments&.arguments&.first
          literal = (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && first.unescaped != "@attachment_reflections"
          on_self = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          return true unless literal || (on_self && nesting && plain.include?(nesting))
        end
      end
      node.compact_child_nodes.any? { attachments_moved?(_1, node, late, attaching, plain, nesting) }
    end

    # @rbs node: Prism::Node
    # @rbs path: String
    # @rbs scopes: Array[Symbol?]
    # @rbs names: Array[String]
    # @rbs found: Hash[[String, Integer], Array[String]]
    # @rbs open: Set[[String, Integer]]
    #: (Prism::Node, String, Array[Symbol?], Array[String], Hash[[String, Integer], Array[String]], Set[[String, Integer]]) -> void
    def self.key_sends_in(node, path, scopes, names, found, open)
      case node
      when Prism::DefNode
        node.compact_child_nodes.each { key_sends_in(_1, path, [], names, found, open) }
        return
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        if SENDS.include?(node.name) && !first.nil? && !first.is_a?(Prism::SymbolNode) && !first.is_a?(Prism::StringNode)
          key = [path, node.location.start_line] #: [String, Integer]
          read = first.is_a?(Prism::LocalVariableReadNode) && first.depth < scopes.size ? scopes[-1 - first.depth] : nil
          read && first.is_a?(Prism::LocalVariableReadNode) && read == first.name ? (found[key] ||= []).concat(names) : open << key
        end
        block = node.block
        if block.is_a?(Prism::BlockNode)
          node.compact_child_nodes.each { key_sends_in(_1, path, scopes, names, found, open) unless _1.equal?(block) }
          taken = attachment_key(node)
          block.compact_child_nodes.each { key_sends_in(_1, path, [*scopes, taken], names, found, open) }
          return
        end
      when Prism::LambdaNode
        node.compact_child_nodes.each { key_sends_in(_1, path, [*scopes, nil], names, found, open) }
        return
      end
      node.compact_child_nodes.each { key_sends_in(_1, path, scopes, names, found, open) }
    end

    # The parameter of a call's block that takes a key of the hash
    # attachment_reflections gives, where the block never writes it.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Symbol?
    def self.attachment_key(call)
      block = call.block
      return unless block.is_a?(Prism::BlockNode)

      receiver = call.receiver
      keys = call.name == :each && receiver.is_a?(Prism::CallNode) && receiver.name == :keys && receiver.arguments.nil?
      hash = keys && receiver.is_a?(Prism::CallNode) ? receiver.receiver : receiver
      return unless hash.is_a?(Prism::CallNode) && hash.name == :attachment_reflections && hash.arguments.nil? && hash.block.nil?

      parameters = block.parameters
      list = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters : nil
      requireds = list&.requireds || []
      least = keys || call.name == :each_key ? 1 : 2
      return unless %i[each each_pair each_key].include?(call.name) && requireds.size >= least

      param = requireds.first
      return unless param.is_a?(Prism::RequiredParameterNode)

      nodes = [block.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode
          return if node.name == param.name
        end
      end
      param.name
    end

    # The calls that hand out a binding or set a local by name.
    BINDERS = %w[binding local_variable_set].freeze #: Array[String]

    # Whether a text calls one of BINDERS or names one as a value (an
    # alias, a send, a method object of it).
    # The value a call passes for a keyword, where its last argument is a
    # hash of literal keys that names it.
    # @rbs arguments: Array[Prism::Node]
    # @rbs name: Symbol
    #: (Array[Prism::Node], Symbol) -> Prism::Node?
    def self.keyword_value(arguments, name)
      last = arguments.last
      return unless last.is_a?(Prism::KeywordHashNode)

      # Ruby takes the last of two, and a reader of the text may miss one.
      pair, twice = last.elements.select { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) && _1.key.unescaped == name.to_s }
      pair.value if pair.is_a?(Prism::AssocNode) && twice.nil?
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.binds?(node)
      case node
      when Prism::CallNode then return true if BINDERS.include?(node.name.to_s)
      when Prism::SymbolNode, Prism::StringNode then return true if BINDERS.include?(node.unescaped)
      end
      node.compact_child_nodes.any? { binds?(_1) }
    end

    # For each method a def of the texts makes, the positional arguments
    # of every call of its name, where the texts show every way to reach
    # it: one def of the name, every call passes plain positional
    # arguments, no text names the method as a value (a symbol or a string
    # of its name, as a send, a method object, or an alias needs) or holds
    # its name as a word in a string an eval may run, no
    # method object takes a name the text does not give, and no send of a
    # name the text does not give passes a count of arguments the method
    # takes (Ruby refuses any other count before the body runs), and Ruby
    # does not call the name by itself (RubyCalls). A method
    # missing from the table may be reached some other way. handed has the
    # names that a read a send calls by can give (GivenNames.reads).
    # @rbs trees: Array[[String, Prism::Node]]
    # procs has the constants that hold a proc of code (proc_constants).
    # @rbs handed: Hash[Prism::Node, Array[String]]
    # @rbs procs: Set[Symbol]
    #: (Array[[String, Prism::Node]], ?Hash[Prism::Node, Array[String]], ?Set[Symbol]) -> Hash[Symbol, Array[Array[Prism::Node]]]
    def self.macro_calls(trees, handed = {}, procs = Set.new)
      defs = Hash.new(0) #: Hash[Symbol, Integer]
      arities = {} #: Hash[Symbol, [Integer, Integer?]]
      # The counts each send of a computed name may pass: nil for any.
      passed = [] #: Array[Range[Integer]?]
      calls = {} #: Hash[Symbol, Array[Array[Prism::Node]]]
      named = Set.new #: Set[String]
      open = Set.new #: Set[Symbol]
      trees.each do |_, tree|
        return {} if computed_proc?(tree, nil, 0, procs) || ComputedNames.runs(tree).any?

        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
            # The name of a fold or of to_proc as a value: a method object,
            # an alias, or a send can run it (`names.method(:reduce).call(x)`)
            # with a name that no call of the text shows.
            case node.unescaped
            when "inject", "reduce" then passed << (1..1)
            when "to_proc" then return {}
            end
          end
          case node
          when Prism::DefNode
            defs[node.name] += 1
            arities[node.name] = arity(node)
          when Prism::SymbolNode
            named << node.unescaped
          when Prism::StringNode, Prism::XStringNode
            # A string may be code an eval runs (`eval("C.mk(:x)")`,
            # `class_eval("mk(:x)")`), whose calls of the macro no tree
            # shows: a name a string holds as a word counts as named.
            named << node.unescaped
            node.unescaped.scrub.scan(/#{Literal::WORD}[?!=]?/o).each { named << _1 if _1.is_a?(String) }
          when Prism::CallNode
            arguments = node.arguments&.arguments || []
            called, given = sent(node)
            first = given.first
            # A send by a name that its callers write is a call of each, but
            # one that takes the name of what it runs next is read as open.
            known = handed[first] unless first.nil?
            known = nil if known&.any? { |name| GivenNames::BY_NAME.any? { _1.name == name } || DEFINES.any? { _1.name == name } || %w[inject reduce to_proc alias_method].include?(name) }
            known&.each { named << _1 }
            computed = !(first.nil? || known || first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
            # A method object of a name the text does not give may be
            # called with anything.
            return {} if computed && ClosedWorld::METHOD_OBJECTS.include?(called)
            # An alias of such a name is another way to call it.
            return {} if called == :alias_method && given.size == 2 && Outline.spelled(given.fetch(1)).nil?

            passed << (first.is_a?(Prism::SplatNode) ? nil : sent_counts(given, node.block)) if computed && (ClosedWorld::SENDS + LIBRARY_SENDS).include?(called)
            # [Pic, :x].inject(name) calls the method on Pic with :x.
            passed << (1..1) if Folds::NAMES.include?(called) && Folds.names(given, node.block).any? { Outline.spelled(_1).nil? }
            # A super in a method of such a name comes to the method above.
            passed.concat(supers(node)) if computed && DEFINES.include?(called)
            plain = node.block.nil? && arguments.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) && _1.elements.any? { |each| each.is_a?(Prism::AssocSplatNode) } }
            plain ? (calls[node.name] ||= []) << arguments : open << node.name
          end
        end
      end
      defs.filter_map do |name, count|
        # Ruby calls `Pic[name] ||= 1`, `case name when Pic`, and `for
        # Pic.made in names` with no call in the tree.
        next if RubyCalls.may_call?(name) || name.end_with?("=")
        next unless count == 1 && !named.include?(name.to_s) && !open.include?(name)

        least, most = arities.fetch(name)
        reached = passed.any? { |range| range.nil? || range.any? { _1 >= least && (most.nil? || _1 <= most) } }
        [name, calls[name] || []] unless reached
      end.to_h
    end

    # The trees a string macro makes, one for each literal argument the
    # texts pass, with that argument, or nil where the call is no such
    # macro. A macro is a class_eval statement written right in a def's
    # body, of a string whose interpolations each read one required
    # positional parameter the def never writes, in a def whose every call
    # in the texts passes a literal symbol or string there (macro_calls).
    # @rbs node: Prism::CallNode
    # @rbs text: Prism::Node
    # @rbs definition: Prism::DefNode
    # @rbs macros: Hash[Symbol, Array[Array[Prism::Node]]]
    #: (Prism::CallNode, Prism::Node, Prism::DefNode, Hash[Symbol, Array[Array[Prism::Node]]]) -> Array[[Prism::Node, Prism::SymbolNode | Prism::StringNode]]?
    def self.macro_sources(node, text, definition, macros)
      return unless text.is_a?(Prism::InterpolatedStringNode)
      return unless %i[class_eval module_eval class_exec module_exec].include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

      statements = definition.body
      # The first statement, and no default that runs code (runs_first?
      # below), so none runs before it that may give the parameter another
      # value (`binding.local_variable_set`) or change the string it holds
      # in place. A default that calls a method of self with nothing, as
      # `strict_loading: strict_loading_by_default` does, hands it neither
      # the parameter nor this frame, and no code reads what it gives
      # before the string runs.
      return unless statements.is_a?(Prism::StatementsNode) && statements.body.first.equal?(node)

      requireds = definition.parameters&.requireds || []
      names = requireds.map { _1.is_a?(Prism::RequiredParameterNode) ? _1.name : nil }
      read = nil #: Symbol?
      return unless text.parts.all? do |part|
        next true if part.is_a?(Prism::StringNode)
        next false unless part.is_a?(Prism::EmbeddedStatementsNode)

        inner = part.statements&.body || []
        one = inner.first
        next false unless inner.size == 1 && one.is_a?(Prism::LocalVariableReadNode) && names.include?(one.name) && (read.nil? || read == one.name)

        read = one.name
      end
      return if read.nil? || writes?(definition, read) || runs_first?(definition, apart: true)

      index = names.index(read)
      calls = macros[definition.name]
      return unless index && calls

      made = [] #: Array[[Prism::Node, Prism::SymbolNode | Prism::StringNode]]
      calls.each do |arguments|
        value = arguments[index]
        return unless value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::StringNode)

        source = text.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : value.unescaped }.join
        parsed = Prism.parse(source)
        return unless parsed.success?

        made << [parsed.value, value]
      end
      made
    end

    # The method a call comes to and the arguments it gets there, through
    # each send of a name that the text gives.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> [Symbol, Array[Prism::Node]]
    def self.sent(node)
      name = node.name
      arguments = node.arguments&.arguments || []
      while SENDS.include?(name) || LIBRARY_SENDS.include?(name)
        first = arguments.first
        break unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)

        name = Literal.symbol(first.unescaped)
        arguments = arguments.drop(1)
      end
      [name, arguments]
    end

    # The counts of arguments that a super in the block of a definer
    # passes. One with no parentheses raises there.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Range[Integer]?]
    def self.supers(node)
      found = [] #: Array[Range[Integer]?]
      nodes = [node.block].compact #: Array[Prism::Node]
      nodes.each do |each|
        nodes.concat(each.compact_child_nodes)
        found << counts(each.arguments&.arguments || [], each.block) if each.is_a?(Prism::SuperNode)
      end
      found
    end

    # The calls whose block becomes a method.
    DEFINES = %i[define_method define_singleton_method].freeze #: Array[Symbol]
    # The calls of Active Support that send a name they are given.
    LIBRARY_SENDS = %i[try try!].freeze #: Array[Symbol]

    # Whether a node makes a proc of a name the text does not give, which
    # calls that method on whatever the proc gets (`name.to_proc.call(Box,
    # :x)`, `each(&name)`): a to_proc on anything but a literal symbol, or
    # a block argument that is not a literal symbol, a lambda, or the
    # block parameter of the def it is passed in, which the def never
    # writes (block, its name, read from level blocks inside the def).
    # @rbs node: Prism::Node
    # @rbs block: Symbol?
    # @rbs level: Integer
    # @rbs procs: Set[Symbol]
    #: (Prism::Node, Symbol?, ?Integer, ?Set[Symbol]) -> bool
    def self.computed_proc?(node, block, level = 0, procs = Set.new)
      case node
      when Prism::DefNode
        own = node.parameters&.block
        block = own.is_a?(Prism::BlockParameterNode) ? own.name : nil
        block = nil if block && writes?(node, block)
        level = 0
      when Prism::BlockNode, Prism::LambdaNode
        level += 1
      when Prism::CallNode
        return true if node.name == :to_proc && !node.receiver.is_a?(Prism::SymbolNode)
      when Prism::BlockArgumentNode
        held = node.expression
        # `&block || DEFAULT` takes one of the two.
        parts = held.is_a?(Prism::OrNode) ? [held.left, held.right] : [held]
        shown = parts.all? do |part|
          part.nil? || part.is_a?(Prism::SymbolNode) || part.is_a?(Prism::LambdaNode) || part.is_a?(Prism::ConstantReadNode) && procs.include?(part.name) ||
            part.is_a?(Prism::LocalVariableReadNode) && !block.nil? && part.name == block && part.depth == level
        end
        return true unless shown
      end
      node.compact_child_nodes.any? { computed_proc?(_1, block, level, procs) }
    end

    # The constants that hold a proc of code wherever the trees read them by
    # their bare name: written one time, right in a class or module body, as
    # `proc { ... }` or a lambda, and read only inside that body, where Ruby
    # finds that one first. None where a call sets a constant by a name that
    # the text does not give, or where the trees define proc or lambda.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[Symbol]
    def self.proc_constants(trees)
      found = {} #: Hash[Symbol, Integer]
      writes = Hash.new(0) #: Hash[Symbol, Integer]
      reads = Hash.new(0) #: Hash[Symbol, Integer]
      nodes = trees.dup #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::DefNode, Prism::SymbolNode, Prism::StringNode
          return Set.new if %w[proc lambda].include?(node.is_a?(Prism::DefNode) ? node.name.to_s : node.unescaped)
        when Prism::CallNode
          _, given = sent(node)
          named = sent(node).first
          return Set.new if CONSTANT_SETTERS.include?(named) && !given.first.is_a?(Prism::SymbolNode)

          writes[Literal.symbol((_ = given.first).unescaped)] += 1 if CONSTANT_SETTERS.include?(named)
        when Prism::ConstantReadNode then reads[node.name] += 1
        when Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode then writes[node.name] += 1
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          writes[node.target.name.to_s.to_sym] += 1
        when Prism::ConstantPathTargetNode then writes[node.name.to_s.to_sym] += 1
        when Prism::ConstantWriteNode then writes[node.name] += 1
        when Prism::ClassNode, Prism::ModuleNode
          writes[node.name] += 1
          body = node.body
          next unless body.is_a?(Prism::StatementsNode)

          body.body.each do |step|
            next unless step.is_a?(Prism::ConstantWriteNode) && proc?(step.value)

            inside = [body] #: Array[Prism::Node]
            inside.each { inside.concat(_1.compact_child_nodes) }
            found[step.name] = inside.count { _1.is_a?(Prism::ConstantReadNode) && _1.name == step.name }
          end
        end
      end
      found.select { |name, inside| writes[name] == 1 && reads[name] == inside }.keys.to_set
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.proc?(node)
      node.is_a?(Prism::LambdaNode) ||
        node.is_a?(Prism::CallNode) && node.receiver.nil? && node.arguments.nil? && node.block.is_a?(Prism::BlockNode) && %i[proc lambda].include?(node.name)
    end

    # The fewest and the most positional arguments a def takes, nil for no
    # bound. A keyword parameter takes only a trailing hash, which the
    # counts of a call already allow for (Redefined.counts).
    # @rbs definition: Prism::DefNode
    #: (Prism::DefNode) -> [Integer, Integer?]
    def self.arity(definition)
      parameters = definition.parameters
      return [0, 0] if parameters.nil?

      least = parameters.requireds.size + parameters.posts.size
      [least, parameters.rest ? nil : least + parameters.optionals.size]
    end

    # The counts of positional arguments a call may pass, or nil where a
    # splat, a keyword splat, or a block argument may pass any.
    # @rbs arguments: Array[Prism::Node]
    # @rbs block: Prism::Node?
    #: (Array[Prism::Node], Prism::Node?) -> Range[Integer]?
    def self.counts(arguments, block)
      return nil if arguments.any? { _1.is_a?(Prism::SplatNode) } || block.is_a?(Prism::BlockArgumentNode)

      last = arguments.last
      hash = last.is_a?(Prism::KeywordHashNode)
      return nil if last.is_a?(Prism::KeywordHashNode) && last.elements.any? { _1.is_a?(Prism::AssocSplatNode) }

      size = arguments.size
      hash ? (size - 1)..size : size..size
    end

    # The counts of arguments that a send of a name the text does not give
    # passes to the method. The name may be a send or `method`, which takes its
    # own from the next argument and lets the text say nothing more, unless
    # what the text gives of the name fits none of those (Elsewhere.ends), or
    # the next argument is no name.
    # @rbs given: Array[Prism::Node]
    # @rbs block: Prism::Node?
    #: (Array[Prism::Node], Prism::Node?) -> Range[Integer]?
    def self.sent_counts(given, block)
      name, following = given
      return counts([], block) if name.nil? || following.nil?
      return nil unless nameless?(following) || Elsewhere.ends(name)

      counts(given.drop(1), block)
    end

    # Whether a literal shows that a value is no name and no code.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.nameless?(node)
      [Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::SelfNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode,
       Prism::LambdaNode, Prism::RangeNode, Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode].any? { node.is_a?(_1) }
    end

    # Whether a def or a block writes the local anywhere, the defaults of its
    # parameters included, which run before its first statement.
    # @rbs definition: Prism::DefNode | Prism::BlockNode
    # @rbs name: Symbol
    #: (Prism::DefNode | Prism::BlockNode, Symbol) -> bool
    def self.writes?(definition, name)
      nodes = [definition.parameters, definition.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableTargetNode
          return true if node.name == name
        end
      end
      false
    end

    # Whether a def may run code before its first statement: the default of
    # a parameter that is no literal. Such code can write another parameter
    # (`name, extra = (name = :size)`), set it by its name through a
    # binding, or change the string it holds. With apart, a default that
    # reaches nothing of the def (apart?) does not count: the caller knows
    # that no code reads its value before the parameter is read.
    # @rbs definition: Prism::DefNode
    # @rbs apart: bool
    #: (Prism::DefNode, ?apart: bool) -> bool
    def self.runs_first?(definition, apart: false)
      parameters = definition.parameters or return false
      [*parameters.optionals, *parameters.keywords].any? do |parameter|
        (parameter.is_a?(Prism::OptionalParameterNode) || parameter.is_a?(Prism::OptionalKeywordParameterNode)) && !literal?(parameter.value) && !(apart && apart?(parameter.value))
      end
    end

    # Whether a default is a call on self that passes nothing, or a constant.
    # The method it runs gets no value of the def. One that gives the def's
    # own binding, as another name of `binding` does, writes nothing alone.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def self.apart?(value)
      case value
      when Prism::ConstantReadNode then true
      when Prism::CallNode then value.receiver.nil? && value.arguments.nil? && value.block.nil?
      else false
      end
    end

    # Whether a value runs no code of the app: a literal, or an array or a
    # hash of literals alone.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def self.literal?(value)
      case value
      when Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode, Prism::StringNode then true
      when Prism::ArrayNode, Prism::HashNode, Prism::AssocNode then value.compact_child_nodes.all? { literal?(_1) }
      else false
      end
    end

    # Whether a call on receiver reaches Kernel#load, which is private:
    # with no receiver, on self, or on Kernel itself. Marshal's, YAML's,
    # and JSON's load read data, not code.
    # @rbs receiver: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.kernel?(receiver)
      receiver.nil? || receiver.is_a?(Prism::SelfNode) ||
        (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) && receiver.slice.delete_prefix("::") == "Kernel"
    end

    # The calls a Bundler binstub makes, each of which takes no block and
    # hands no callee the binstub's binding or text to run.
    SCRIPT_CALLS = %i[expand_path __dir__ file? exist? read =~ match? include? start_with? load require abort bin_path].freeze #: Array[Symbol]

    # Whether argument is a local that loads a script beside path, as a
    # Bundler binstub loads `bin/bundle`:
    # `bundle_binstub = File.expand_path("bundle", __dir__)` is the one
    # write of the local in the text, the file it names is one of the
    # texts, read where it is, and nothing in the text may set the local
    # another way. That holds where every call the text makes is one of
    # SCRIPT_CALLS and no alias the walk found makes it a runner, and the
    # text has no block, lambda, def, or other node that runs code but an
    # `ENV[...] ||=` (Walk::RUNNERS); a method object of a runner anywhere
    # (procs) leaves it open, as the caller decides.
    # @rbs argument: Prism::Node?
    # @rbs tree: Prism::Node
    # @rbs path: String
    # @rbs paths: Array[String]
    # @rbs aliases: Hash[Symbol | Regexp, Symbol]
    #: (Prism::Node?, Prism::Node, String, Array[String], Hash[Symbol | Regexp, Symbol]) -> bool
    def self.script_load?(argument, tree, path, paths, aliases)
      return false unless argument.is_a?(Prism::LocalVariableReadNode) && argument.depth.zero?

      writes = [] #: Array[Prism::LocalVariableWriteNode]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode
          return false unless node.block.nil? && SCRIPT_CALLS.include?(node.name) && lookup(aliases, node.name).nil?
        when Prism::IndexOrWriteNode
          receiver = node.receiver
          return false unless receiver.is_a?(Prism::ConstantReadNode) && receiver.name == :ENV
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode, Prism::BlockArgumentNode
          return false
        when Prism::LocalVariableWriteNode
          writes << node if node.name == argument.name
        when Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
          return false if node.name == argument.name
        else
          return false if Walk::RUNNERS.any? { node.is_a?(_1) }
        end
      end
      return false unless writes.one?

      name = beside(writes.first.value) or return false
      paths.include?(File.expand_path(name, File.dirname(File.expand_path(path, "/"))))
    end

    # The name in `File.expand_path("name", __dir__)`, else nil.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.beside(node)
      return unless node.is_a?(Prism::CallNode) && node.name == :expand_path && node.block.nil?

      receiver = node.receiver
      arguments = node.arguments&.arguments || []
      return unless receiver.is_a?(Prism::ConstantReadNode) && receiver.name == :File && arguments.size == 2

      name, dir = arguments
      return unless name.is_a?(Prism::StringNode) && dir.is_a?(Prism::CallNode) && dir.name == :__dir__ && dir.receiver.nil? && dir.arguments.nil?

      name.unescaped
    end

    # Whether a path argument is one the text does not settle.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.computed?(node) = !node.nil? && !node.is_a?(Prism::StringNode)

    # The calls that may give a constant another value by its name.
    CONSTANT_SETTERS = %i[const_set remove_const].freeze #: Array[Symbol]

    # Whether another bin_path may answer `Gem.bin_path`: a definition the
    # walk found that may define bin_path on Gem (any owner or Gem, any
    # name or bin_path), a write of the constant Gem, or a const_set or
    # remove_const whose name is not a literal other than Gem.
    # @rbs found: Array[Definition]
    # @rbs trees: Array[[String, Prism::Node]]
    #: (Array[Definition], Array[[String, Prism::Node]]) -> bool
    def self.gem_bin_reopened?(found, trees)
      return true if found.any? { |each| (each.names.nil? || each.names.include?("bin_path")) && (each.owners.nil? || each.owners.any? { gem_named?(_1) }) }

      trees.any? do |_, tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
            node.name == :Gem
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
            node.target.name == :Gem
          when Prism::ConstantPathTargetNode
            node.name == :Gem
          when Prism::ClassNode, Prism::ModuleNode
            # A class or module named Gem, in any nesting, is what a bare Gem
            # there names, or reopens RubyGems' own, either of which may
            # answer bin_path with another body.
            gem_named?(node.constant_path.slice)
          when Prism::CallNode
            CONSTANT_SETTERS.include?(node.name) && literal_name(node.arguments&.arguments&.first).then { _1.nil? || _1 == :Gem }
          else
            false
          end
        end
      end
    end

    # Whether an owner a definition names is a Gem, at the top or nested.
    # @rbs owner: String
    #: (String) -> bool
    def self.gem_named?(owner) = owner.delete_prefix("::").split("::").last == "Gem"

    # Whether a path argument is `Gem.bin_path` (or `::Gem.bin_path`) of a
    # literal gem name and a literal executable name, with nothing else.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.gem_bin?(node)
      return false unless node.is_a?(Prism::CallNode) && node.name == :bin_path && node.block.nil?

      receiver = node.receiver
      return false unless (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) &&
                          receiver.slice.delete_prefix("::") == "Gem"

      arguments = node.arguments&.arguments || []
      arguments.size == 2 && arguments.all? { _1.is_a?(Prism::StringNode) }
    end

    # The name a literal symbol or string gives, else nil: a send of a
    # computed name is any call already, and bytes that are no valid text
    # name no method this reads.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Symbol?
    def self.literal_name(node)
      return unless node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

      text = node.unescaped
      text.to_sym if text.valid_encoding?
    end

    # The methods that define, run code, or hand on a name to one that
    # does, by name: an alias of one of them is one too.
    RUNNERS = [*NAMED_DEFINERS, *SENDS, *BODIES, *EVALS,
               *PREPENDERS, *METHOD_OBJECTS].uniq.freeze #: Array[Symbol]
    # The aliases' mark for a method that may be any of the runners, or
    # for every name where the alias's own name is not written.
    WILD = :* #: Symbol

    # The names the texts make aliases of a runner, on any class (Ruby
    # alike for `class Module; alias mf module_function; end`), each name,
    # or pattern where an interpolation writes it, with the runner it
    # stands for, or WILD where it may be any runner; WILD as a key makes
    # every call one, where the new name is not settled at all. pairs are
    # the new and old names each alias, alias_method, or define_method
    # passes, as the walk read them (nil for any). An old name of PROC is
    # a proc or a method object the text does not name, which is a runner
    # only where the texts may make a runner's method object (procs).
    # The place of each pair, last, is for a reason.
    # @rbs pairs: Array[[Array[String | Regexp]?, Array[String | Regexp]? | Symbol, String]]
    # @rbs procs: bool
    # @rbs code: Array[Symbol]
    #: (Array[[Array[String | Regexp]?, Array[String | Regexp]? | Symbol, String]], bool, ?Array[Symbol]) -> Hash[Symbol | Regexp, Symbol]
    def self.alias_map(pairs, procs, code = [])
      found = {} #: Hash[Symbol | Regexp, Symbol]
      loop do
        size = found.size
        pairs.each do |new_names, old_names, _|
          runs = stands(old_names, found, procs, code)
          next if runs.empty?

          runner = runs.one? ? runs.first : WILD
          keys = new_names.nil? ? [WILD] : new_names.map { _1.is_a?(Regexp) ? _1 : Literal.symbol(_1.to_s) }
          keys.each { |key| found[key] = found.key?(key) && found[key] != runner ? WILD : runner }
        end
        break if found.size == size
      end
      found
    end

    # The runners the old names of one pair stand for, by the aliases found
    # so far; empty where they stand for none.
    # @rbs old_names: Array[String | Regexp]? | Symbol
    # @rbs found: Hash[Symbol | Regexp, Symbol]
    # @rbs procs: bool
    # @rbs code: Array[Symbol]
    #: (Array[String | Regexp]? | Symbol, Hash[Symbol | Regexp, Symbol], bool, Array[Symbol]) -> Array[Symbol]
    def self.stands(old_names, found, procs, code)
      none = [] #: Array[Symbol]
      return old_names.nil? || procs ? [WILD] : none unless old_names.is_a?(Array)

      runners = (RUNNERS + code).map(&:to_s)
      old_names.flat_map do |old|
        if old.is_a?(Regexp)
          runners.any? { old.match?(_1) } || found.keys.any? { !_1.is_a?(Regexp) && old.match?(_1.to_s) } ? [WILD] : none
        else
          runners.include?(old) ? [Literal.symbol(old)] : [lookup(found, Literal.symbol(old))].compact
        end
      end.uniq
    end

    # Whether a call with the arguments may be one of alias_method, which
    # takes two names and raises for a hash or for a third value.
    # @rbs arguments: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.two_names?(arguments)
      plain = arguments.reject { |each| each.is_a?(Prism::SplatNode) || each.is_a?(Prism::KeywordHashNode) }
      plain.size <= 2 && plain.none?(Prism::HashNode) &&
        arguments.grep(Prism::KeywordHashNode).all? { |options| options.compact_child_nodes.all?(Prism::AssocSplatNode) }
    end

    # Whether the aliases settle the name itself, and not only because any
    # name may be one.
    # @rbs aliases: Hash[Symbol | Regexp, Symbol]
    # @rbs name: Symbol
    #: (Hash[Symbol | Regexp, Symbol], Symbol) -> bool
    def self.aliased?(aliases, name)
      name != WILD && (aliases.key?(name) || aliases.each_key.any? { _1.is_a?(Regexp) && _1.match?(name.to_s) })
    end

    # The label of a call that may be a runner only because any may.
    ANY_CALL = "any call" #: String

    # The label of a load of a path that the text does not give.
    COMPUTED_LOAD = "load of a computed path" #: String

    # The label of an extend of an object that the text does not name.
    EXTENDED = "extend on an object" #: String

    # The definitions of any name that a caller which holds every text of
    # the app reads in another way.
    READ_APART = [COMPUTED_LOAD, EXTENDED].freeze #: Array[String]

    # The files beside the app's own code: its tests, its settings, and what
    # a person or a tool runs.
    BESIDE = %r{\A(?:test|spec|features|db|config|bin|script)/|\.(?:rake|ru)\z|(?:\A|/)Rakefile\z} #: Regexp

    # What a call of name runs, by the aliases: a runner, WILD, or nil.
    # @rbs aliases: Hash[Symbol | Regexp, Symbol]
    # @rbs name: Symbol
    #: (Hash[Symbol | Regexp, Symbol], Symbol) -> Symbol?
    def self.lookup(aliases, name)
      aliases[name] || aliases.find { |key, _| key.is_a?(Regexp) && key.match?(name.to_s) }&.last || aliases[WILD]
    end

    # The mark of an old name that is a proc or a method object.
    PROC = :proc #: Symbol

    # Whether the texts may make a method object or a proc of a runner: a
    # method object, a send, or a to_proc whose name is not a literal
    # other than a runner's.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.runner_objects?(trees)
      literal = ->(node) { node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? Literal.symbol(node.unescaped) : nil } #: ^(Prism::Node?) -> Symbol?
      runs = ->(node) { (held = literal.(node)).nil? || RUNNERS.include?(held) } #: ^(Prism::Node?) -> bool
      nodes = trees.dup
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        next false unless node.is_a?(Prism::CallNode)

        arguments = node.arguments&.arguments || []
        case node.name
        when :method, :public_method, :instance_method, :singleton_method, :public_instance_method then ClosedWorld.method_object?(arguments) && runs.(arguments.first)
        when :to_proc then runs.(node.receiver)
        when :send, :public_send, :__send__
          first = literal.(arguments.first)
          first.nil? ? arguments.drop(1).any? { runs.(_1) } : (first == :to_proc || %i[method public_method instance_method singleton_method public_instance_method].include?(first) && ClosedWorld.method_object?(arguments.drop(1))) && runs.(arguments[1])
        else false
        end
      end
    end

# The constants some text writes with `=`, `||=`, or as a target, by
# their last name.
# @rbs trees: Array[Prism::Node]
#: (Array[Prism::Node]) -> Set[Symbol]
def self.assigned_constants(trees)
  found = Set.new #: Set[Symbol]
  nodes = trees.dup
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    case node
    when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode
      found << node.name
    when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode
      (name = node.target.name) && found << name
    when Prism::ConstantPathTargetNode
      (name = node.name) && found << name
    end
  end
  found
end

    # The constants written once in all the texts, each to a frozen
    # literal array, or to a literal hash whose keys no text may change, by
    # name. A constant written twice, anywhere, settles nothing.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Hash[Symbol, Prism::ArrayNode | Prism::HashNode]
    def self.tables(trees)
      writes = {} #: Hash[Symbol, Array[Prism::Node]]
      kept = Set.new.compare_by_identity #: Set[Prism::Node]
      handed = Set.new #: Set[Symbol]
      stated = Set.new.compare_by_identity #: Set[Prism::Node]
      trees.each do |tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ClassNode, Prism::ModuleNode then stated.merge(node.body.body) if node.body.is_a?(Prism::StatementsNode)
          when Prism::StatementsNode then stated.merge(node.body.reverse.drop(1))
          when Prism::CallNode then kept << node.receiver if node.receiver && (KEEPS.include?(node.name) || (SELVES.include?(node.name) && stated.include?(node)))
          when Prism::ConstantReadNode, Prism::ConstantPathNode
            (name = node.name) && !kept.include?(node) && handed << name
            # `Period::DAYS.keys` reads DAYS alone.
            kept << node.parent if node.is_a?(Prism::ConstantPathNode) && node.parent
          when Prism::SymbolNode, Prism::StringNode then (named = node.unescaped.b[/(?:\A|::)([A-Z]\w*)\z/n, 1]) && handed << named.to_sym
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode
            (writes[node.name] ||= []) << node.value
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode
            name = node.target.name
            (writes[name] ||= []) << node.value if name
          when Prism::ConstantTargetNode
            (writes[node.name] ||= []) << node
          end
        end
      end
      found = {} #: Hash[Symbol, Prism::ArrayNode | Prism::HashNode]
      writes.each do |name, values|
        next unless values.one?

        value = values.first
        found[name] = value if value.is_a?(Prism::HashNode) && !handed.include?(name)
        # Only a frozen list: code anywhere may add a row to another.
        next unless value.is_a?(Prism::CallNode) && value.name == :freeze && !value.arguments && !value.block

        table = value.receiver
        found[name] = table if table.is_a?(Prism::ArrayNode) || table.is_a?(Prism::HashNode)
      end
      found
    end

    ATTRIBUTES = %i[attr_accessor attr_reader attr_writer attr].freeze #: Array[Symbol]
    PLAIN = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode].freeze #: Array[singleton(Prism::Node)]

    # The list behind each splat that Ruby's attribute macros take from a
    # constant of the same body, as in `NAMES = %i[id name]` and
    # `attr_accessor *NAMES`. The list need not be frozen: between the two
    # stand such statements alone, so no code can have changed it.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Hash[Prism::SplatNode, Prism::ArrayNode]
    def self.attribute_lists(tree)
      found = {} #: Hash[Prism::SplatNode, Prism::ArrayNode]
      found.compare_by_identity
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::StatementsNode)

        held = {} #: Hash[Symbol, Prism::ArrayNode]
        node.body.each do |statement|
          case statement
          when Prism::ConstantWriteNode
            value = statement.value
            value = value.receiver if value.is_a?(Prism::CallNode) && value.name == :freeze && value.arguments.nil? && value.block.nil?
            if value.is_a?(Prism::ArrayNode) && value.elements.all? { |each| PLAIN.any? { each.is_a?(_1) } } then held[statement.name] = value
            elsif PLAIN.none? { value.is_a?(_1) } then held.clear
            end
          when Prism::CallNode
            given = statement.arguments&.arguments || []
            next held.clear unless ATTRIBUTES.include?(statement.name) && (statement.receiver.nil? || statement.receiver.is_a?(Prism::SelfNode)) && statement.block.nil?

            given.each do |argument|
              list = argument.expression if argument.is_a?(Prism::SplatNode)
              table = held[list.name] if list.is_a?(Prism::ConstantReadNode)
              found[argument] = table if argument.is_a?(Prism::SplatNode) && table
            end
            held.clear unless given.all? { |each| PLAIN.any? { |kind| each.is_a?(kind) } || (each.is_a?(Prism::SplatNode) && found.key?(each)) }
          else held.clear
          end
        end
      end
      found
    end

    # @rbs mine: Definition
    # @rbs other: Definition
    #: (Definition, Definition) -> bool
    def self.same?(mine, other)
      return false unless other.singleton.nil? || mine.singleton == other.singleton

      names = other.names
      if names
        name = mine.names&.first
        return false unless name.is_a?(String)
        return false unless names.any? { |each| each.is_a?(Regexp) ? each.match?(name) : each == name }
      end
      owners = other.owners or return true
      (mine.owners || []).any? { owners.include?(_1) }
    end

    # An earlier definition in the same file that runs as the file loads
    # is replaced by the def, so the def stays the one Ruby keeps.
    # @rbs other: Definition
    # @rbs mine: Definition
    #: (Definition, Definition) -> bool
    def self.before?(other, mine)
      other.path == mine.path && other.settled && mine.settled && other.offset < mine.offset
    end

    # The namespace around a node: nil for any, where a block runs on
    # whatever class includes a concern, none where self is an object the
    # text does not show to be a class, and each a constant may name.
    # @rbs nesting: Array[String]
    #: (Array[String]) -> Array[String]?
    def self.here(nesting)
      return ["Object"] if nesting.empty?
      last = nesting.fetch(-1)
      return nil if last == ANY

      last == NONE ? [] : last.split("|")
    end

    # The parameters of a method_missing that may pass the missed call on
    # as it came: the name, the rest, and the keyword rest, none of them
    # written again in the body.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> [Symbol, Symbol?, Symbol?]?
    def self.forwarded(node)
      return nil unless node.name == :method_missing

      parameters = node.parameters or return nil
      first = parameters.requireds.first
      return nil unless first.is_a?(Prism::RequiredParameterNode) && parameters.requireds.one? && parameters.optionals.empty? && parameters.posts.empty?

      rest = parameters.rest
      rest_name = rest.is_a?(Prism::RestParameterNode) ? rest.name : nil
      keywords = parameters.keyword_rest
      keywords_name = keywords.is_a?(Prism::KeywordRestParameterNode) ? keywords.name : nil
      held = [first.name, rest_name, keywords_name].compact
      nodes = [node.body].compact #: Array[Prism::Node]
      nodes.each do |each|
        nodes.concat(each.compact_child_nodes)
        case each
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode,
             Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::RequiredParameterNode,
             Prism::OptionalParameterNode, Prism::BlockLocalVariableNode
          return nil if held.include?(each.name)
        end
      end
      [first.name, rest_name, keywords_name]
    end

    # Whether a send passes on the missed call of the method_missing it is
    # in: its name, then its rest and keyword rest, spread.
    # @rbs forwarding: [Symbol, Symbol?, Symbol?]?
    # @rbs arguments: Array[Prism::Node]
    #: ([Symbol, Symbol?, Symbol?]?, Array[Prism::Node]) -> bool
    def self.passed_on?(forwarding, arguments)
      name, rest, keywords = forwarding || (return false)
      first = arguments.first
      return false unless first.is_a?(Prism::LocalVariableReadNode) && first.name == name

      arguments.drop(1).all? do |argument|
        case argument
        when Prism::SplatNode
          expression = argument.expression
          expression.is_a?(Prism::LocalVariableReadNode) && expression.name == rest
        when Prism::KeywordHashNode
          argument.elements.all? do |element|
            value = element.is_a?(Prism::AssocSplatNode) ? element.value : nil
            value.is_a?(Prism::LocalVariableReadNode) && value.name == keywords
          end
        else false
        end
      end
    end

    # The classes the texts define and what each inherits from, so a
    # definer whose self a subclass may be reaches the subclasses, and a
    # class whose instances may be modules is told apart.
    class Hierarchy
      # Calls that mix a module into a class or a module.
      MIXERS = ClosedWorld::MIXERS
      # The mixers that change only singleton classes.
      SINGLETON_MIXERS = %i[extend extend_object].freeze #: Array[Symbol]

      # The calls that put the modules they are given into their receiver.
      MIXES = %i[include prepend].freeze #: Array[Symbol]

      # The classes whose own objects answer ahead of the methods that Class
      # gives every class.
      FACTORY = %w[Class Module Object BasicObject].freeze #: Array[String]

      # The calls that run their block on the class they are called on.
      CLASS_BODIES = %i[class_eval module_eval class_exec module_exec].freeze #: Array[Symbol]

      # @rbs @below: Hash[String, Array[String]]
      # @rbs @modules: Set[String]
      # @rbs @missing: Set[String]
      # @rbs @extended: Hash[String, Array[String]]
      # @rbs @lent: bool
      # @rbs @mixes: Hash[String, Array[String]]
      # @rbs @singleton: Integer
      # @rbs @pending: Array[[Symbol, Array[String], Array[String]]]
      # @rbs @depth: Integer
      # @rbs @tracer: bool
      # @rbs @setter: bool
      # @rbs @defined: Set[String]
      # The same by the last name of each.
      # @rbs @endings: Hash[String, Array[String]]
      # @rbs @mixed_into: Hash[String, Array[Array[String]]]
      # @rbs @unknown_into: Set[String]
      # @rbs @mixing_any: bool
      # @rbs @handed_makers: Set[String]
      # @rbs @on_objects: Array[String]?
      # @rbs @busy: Set[String]
      # @rbs @assigned_any: bool
      # The modules a text mixes into a receiver it does not name.
      # @rbs @strays: Array[Array[String]]
      # @rbs @strays_in: Array[[String, Array[String]]] -- each one that a text names in a class or module, with the nesting
      # @rbs @included: Hash[String, Array[String]]
      # @rbs @open_to: Set[String]
      # The same for a receiver that is a class `Class.new` just made, where
      # that `new` is Ruby's own.
      # @rbs @made: Array[Array[String]?]
      # @rbs @plain_new: bool
      # The modules a text extends an object with that may be Class.
      # @rbs @given: Array[Array[String]]
      # @rbs @handed: Hash[Prism::Node, Array[String]]
      # @rbs @assigned: Set[String]
      # The names of each class_methods block, by the module it stands in.
      # @rbs @class_blocks: Hash[String, Array[Array[String]?]]
      # The body in which each argument is handed to a call on self.
      # @rbs @bodies: Hash[Prism::Node, String]
      # The constants that the receiver of a call in a block holds.
      # @rbs @listed: Hash[Prism::Node, Array[String]]
      # @rbs @grouped: Set[Prism::Node]
      # @rbs @stray_names: Array[String]
      # The classes the texts open, and what each may inherit from.
      # @rbs @classes: Set[String]
      # @rbs @supers: Hash[String, Array[String]]
      # @rbs @held: HeldConstants
      # Whether the read is in a body that may have another name.
      # @rbs @renamed: bool

      # The constants that may stand for a class or module of another name.
      attr_reader :held #: HeldConstants

      # The classes and modules the texts define whose own name is the last
      # one of the path. A path of one name from the top, `::Box`, is found
      # nowhere else.
      # @rbs path: String
      #: (String) -> Array[String]
      def ending(path)
        return [] if path.match?(/\A::\w+\z/)

        (@endings ||= (@defined | @classes).group_by { _1.split("::").last.to_s }).fetch(path.split("::").last.to_s, [])
      end

      # What a method put on a literal or on a new object of one of MADE
      # takes the place of: a method of Ruby's classes that the texts open,
      # or one of any module they define.
      #: () -> Array[String]
      def on_objects = @on_objects ||= [Redefined::OBJECT, *OBJECTS, *LITERAL_CLASSES, *MADE, *@defined].uniq.freeze

      # The classes of the literals that OBJECTS leaves out.
      LITERAL_CLASSES = %w[Symbol Integer Float Rational Complex Regexp NilClass TrueClass FalseClass Proc].freeze #: Array[String]

      # The classes whose new objects are told from every other one.
      MADE = %w[Object OpenStruct].freeze #: Array[String]

      # What a text may do with one of MADE beside a new object: nothing that
      # gives `new` another answer.
      ASKS = %i[new is_a? kind_of? instance_of?].freeze #: Array[Symbol]

      # Whether `name.new` gives a plain new object of the class: no text
      # opens the class, writes a constant of its name, or hands it on.
      # @rbs name: String
      #: (String) -> bool
      def makes_plain?(name)
        MADE.include?(name) && !assigned?(name) && !@handed_makers.include?(name) && !@classes.include?("Class") && ending("::Object::#{name}").empty?
      end

      # Whether a tracer may give a local of any def another value between two
      # statements: a text names a TracePoint, and one sets a local by its name.
      #: () -> bool
      def traces_locals? = @tracer && @setter

      # Whether the texts leave Active Support's class_methods as it is.
      attr_reader :blocks #: bool

      # @rbs trees: Array[Prism::Node]
      # @rbs handed: Hash[Prism::Node, Array[String]]
      # @rbs blocks: bool
      #: (Array[Prism::Node], ?Hash[Prism::Node, Array[String]], ?blocks: bool) -> void
      def initialize(trees, handed = {}, blocks: false)
        @blocks = blocks
        @handed = handed
        @held = HeldConstants.new(trees)
        @renamed = false
        @strays = []
        @strays_in = []
        @made = []
        @plain_new = true
        @given = []
        @below = {}
        @supers = supers = {} #: Hash[String, Array[String]]
        @classes = Set.new
        answering = Set.new #: Set[String]
        mixing = {} #: Hash[String, Array[String]]
        @extended = {}
        @lent = false
        @mixing_any = false
        @mixed_into = {}
        @unknown_into = Set.new
        @tracer = @setter = false
        @depth = 0
        @singleton = 0
        @pending = []
        @busy = Set.new
        @class_blocks = {}
        (@bodies = {}).compare_by_identity
        (@listed = {}).compare_by_identity
        (@grouped = Set.new).compare_by_identity
        @stray_names = []
        defined = Set.new #: Set[String]
        trees.each { read(_1, [], supers, answering, mixing) }
        trees.each { defined_modules(_1, [], defined) }
        @defined = defined
        @assigned = Set.new
        @assigned_any = false
        @handed_makers = Set.new
        asked = Set.new #: Set[Integer]
        nodes = trees.dup
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          node.compact_child_nodes.each do |each|
            next unless (each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode)) && MADE.include?(each.name.to_s)

            kept = node.is_a?(Prism::ConstantPathNode) || (node.is_a?(Prism::ClassNode) && each.equal?(node.superclass)) ||
                   (node.is_a?(Prism::CallNode) && each.equal?(node.receiver) && node.name == :new) ||
                   (node.is_a?(Prism::ArgumentsNode) && asked.include?(node.object_id))
            @handed_makers << each.name.to_s unless kept
          end
          asked << node.arguments.object_id if node.is_a?(Prism::CallNode) && ASKS.drop(1).include?(node.name)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode
            @assigned << node.name.to_s
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode
            (name = node.target.name) && @assigned << name.to_s
          when Prism::ConstantPathTargetNode
            (name = node.name) && @assigned << name.to_s
          when Prism::ConstantReadNode, Prism::ConstantPathNode then @tracer ||= node.name == :TracePoint
          when Prism::CallNode
            @setter ||= node.name == :local_variable_set
            by_call = [node, *(node.arguments&.arguments || [])]
            by_call.shift if Redefined::SENDS.include?(node.name)
            setter, name = by_call.first(2)
            next unless %w[const_set remove_const].include?(setter.is_a?(Prism::CallNode) ? setter.name.to_s : (Redefined.literal_name(setter) if setter).to_s)

            (written = name && Redefined.literal_name(name)) ? @assigned << written.to_s : @assigned_any = true
          end
        end
        @included = mixing
        @open_to = answering
        @pending.each { |name, targets, modules| targets.each { (@mixed_into[_1] ||= []) << modules } unless name == :extend }
        @mixes = {} #: Hash[String, Array[String]]
        @pending.each do |name, targets, modules|
          found = modules.select { defined.include?(_1) }
          # A constant that is no module the texts define may be any.
          @lent = true if found.empty?
          found.each { |each| (name == :extend ? (@extended[each] ||= []) : (@mixes[each] ||= [])).concat(targets) }
        end
        supers.each { |name, above| above.each { (@below[_1] ||= []) << name } }
        @modules = Set["Module", "Class"]
        # A class that inherits from Module or Class, at any depth.
        loop do
          grown = supers.select { |name, above| !@modules.include?(name) && above.any? { @modules.include?(_1) } }.keys
          break if grown.empty?

          @modules.merge(grown)
        end
        # A class that defines method_missing, includes a module that
        # does, or inherits from such a class.
        @missing = Set.new(answering)
        loop do
          grown = mixing.select { |name, mixed| !@missing.include?(name) && mixed.any? { @missing.include?(_1) } }.keys
          break if grown.empty?

          @missing.merge(grown)
        end
        @missing = Set.new(descendants(@missing.to_a))
      end

      # The classes and modules that extend one of the modules, with the
      # extenders of each module that includes it, or nil where an extend
      # the texts do not settle may lend it to any class, or a class whose
      # instances are modules includes it.
      # @rbs modules: Array[String]?
      #: (Array[String]?) -> Array[String]?
      def extenders(modules)
        return nil if @lent || modules.nil? || modules.any? { EVERYWHERE.include?(_1) }

        reached = modules.dup
        found = [] #: Array[String]
        reached.each do |name|
          found |= @extended[name] || []
          (@mixes[name] || []).each do |includer|
            return nil if modules?([includer])

            reached << includer unless reached.include?(includer)
          end
        end
        found
      end

      # The modules among the names that the texts define, with every module
      # the texts mix into one of them, or nil where one may hold methods the
      # texts do not show: a module the texts do not define, or one that a
      # mixin of a module the texts do not name, or on a receiver they do
      # not name, may reach. With static, those mixins are open definitions,
      # which the static hypothesis takes to mix in nothing.
      # @rbs names: Array[String]
      # @rbs static: bool
      #: (Array[String], ?static: bool) -> Array[String]?
      def own_modules(names, static: false)
        return nil if (@mixing_any || (!@plain_new && @made.include?(nil))) && !static

        reached = named(names)
        return nil if reached.empty?

        return nil if !static && !@strays_in.uniq.all? { |written, nesting| settles?(written, nesting) }

        strays = static ? nil : @strays + (@plain_new ? [] : @made.compact)
        reached.each do |name|
          return nil if (@unknown_into.include?(name) || @busy.include?(name) || GivenNames.library?(name)) && !static

          ((@mixed_into[name] || []) + (strays || [])).each do |modules|
            found = named(modules)
            return nil if found.empty?

            found.each { reached << _1 unless reached.include?(_1) }
          end
        end
        reached
      end

      # Whether `Class.new` gives a new class in the texts, which goes into
      # nothing: Class names Ruby's own, and nothing that a class answers
      # holds another `new`.
      # @rbs found: Array[Definition]
      #: (Array[Definition]) -> bool
      def keeps_new?(found)
        return true if @made.empty?
        # A module that the texts do not define may hold one, and extends one
        # of them.
        given = @given + @pending.filter_map { |name, targets, modules| modules if name == :extend && targets.intersect?(FACTORY) }
        return false if assigned?("Class") || given.any? { named(_1).empty? }

        # Class has its own `new`, so only its own methods and the objects
        # that its object derives from are ahead of that one. A module that
        # the texts define may extend them.
        found.none? do |each|
          # A load in a test or a script runs a file of the app, whose text
          # says for itself what it defines.
          next false if GivenNames.whole? && each.label == COMPUTED_LOAD && BESIDE.match?(each.path)

          (each.names.nil? || each.names.any? { _1 === "new" }) && (each.owners.nil? || each.owners.any? do |owner|
            name = owner.delete_prefix("::")
            name == "Class" || (each.singleton != false && FACTORY.include?(name)) || (each.singleton != true && module_named?(name))
          end)
        end
      end

      # Counts what each `Class.new` is given as any module's.
      #: () -> void
      def replaced_new! = @plain_new = false

      # @rbs name: String
      #: (String) -> bool
      def module_named?(name) = @defined.include?(name)

      # The names that the class_methods blocks of some modules define, or
      # nil where a block holds more than plain defs or may stand in any.
      # @rbs modules: Array[String]
      #: (Array[String]) -> Array[String]?
      def class_blocks(modules)
        blocks = [*modules, Redefined::ANY].flat_map { @class_blocks[_1] || [] }
        blocks.include?(nil) ? nil : blocks.compact.flatten.uniq
      end

      # The names a constant may resolve to from where it is written.
      # @rbs written: String
      # @rbs nesting: Array[String]
      #: (String, Array[String]) -> Array[String]
      def candidates(written, nesting)
        return [written.delete_prefix("::")] if written.start_with?("::")

        ([""] + nesting.reject { Redefined::MARKS.include?(_1) }).map { _1.empty? ? written : "#{_1}::#{written}" }
      end

      # Whether the texts say which constant a name gives where it is written.
      # Ruby asks each class and module around it, the inner first, then what
      # the inner one inherits, then Object. A library's may hold a constant
      # that no text shows, and so may a class, whose superclass a library may
      # write.
      # @rbs written: String
      # @rbs nesting: Array[String]
      #: (String, Array[String]) -> bool
      def settles?(written, nesting)
        head = written.split("::").first.to_s
        around = nesting.reject { Redefined::MARKS.include?(_1) }
        return true if head.empty? || around.empty?

        around.reverse_each do |each|
          return true if @defined.include?("#{each}::#{head}") || @classes.include?("#{each}::#{head}")
          return false if GivenNames.library?(each) || !@defined.include?(each) && !@classes.include?(each)
        end
        inherits_none?(around.last.to_s)
      end

      # Whether a name is a module whose own modules the texts all define.
      # @rbs name: String
      # @rbs seen: Array[String]
      #: (String, ?Array[String]) -> bool
      def inherits_none?(name, seen = [])
        return true if seen.include?(name)
        return false if @classes.include?(name) || !@defined.include?(name) || GivenNames.library?(name) || @open_to.include?(name) || @unknown_into.include?(name)

        above = (@included[name] || []).group_by { _1.split("::").last }.values + (@mixed_into[name] || [])
        above.all? { |names| (found = named(names)).any? && found.all? { inherits_none?(_1, seen + [name]) } }
      end

      # The methods of the modules that a text writes in place and mixes into
      # what it does not name, which may be any module.
      attr_reader :stray_names #: Array[String]

      # The modules of the texts that a constant may be, given the names it
      # may have from where it is written. In a class it may be one that a
      # superclass holds, so each module of the last name counts.
      # @rbs names: Array[String]
      #: (Array[String]) -> Array[String]
      def named(names)
        found = names.select { @defined.include?(_1) }
        return found if names.size < 2

        last = names.first.to_s.split("::").last
        found | @defined.select { _1.split("::").last == last }
      end

      # Whether some text writes a constant of the last name with `=`, or
      # sets or removes it by a call, so the name may hold any class or
      # module.
      # @rbs name: String
      #: (String) -> bool
      def assigned?(name) = @assigned_any || @assigned.include?(name)

      # Whether a method of the owner may answer on a module: Ruby's own
      # classes above Module, one below it, or a module mixed in anywhere.
      # @rbs owner: String
      #: (String) -> bool
      def module_like?(owner)
        name = owner.delete_prefix("::")
        name == Redefined::ANY || %w[Object Kernel BasicObject].include?(name) || @modules.include?(name) || @defined.include?(name)
      end

      # Classes of Ruby's own whose objects are no modules.
      OBJECTS = %w[Object BasicObject Array Hash String Struct Data Numeric Range Set Enumerator Thread Delegator SimpleDelegator
                   Exception StandardError RuntimeError ArgumentError TypeError NameError NoMethodError IndexError KeyError RangeError IOError ScriptError NotImplementedError].to_set.freeze #: Set[String]

      # Whether each class above this one is known: Ruby's own, one that the
      # booted app holds, or one of the texts under its own name. A class of a
      # library that no one names may be below Module.
      # @rbs name: String
      # @rbs seen: Set[String]
      #: (String, ?Set[String]) -> bool
      def shown?(name, seen = Set.new)
        return true if OBJECTS.include?(name) || GivenNames.known.plain.include?(name) || !seen.add?(name)
        return false if GivenNames.library?(name) || !@classes.include?(name)

        candidates = @supers.fetch(name, []) #: Array[String]
        there = candidates.select { @classes.include?(_1) || OBJECTS.include?(_1) || GivenNames.known.plain.include?(_1) }
        candidates.empty? || (!candidates.include?("Module") && !there.empty? && there.all? { shown?(_1, seen) })
      end

      # Whether an instance of one of the owners may answer a missing name.
      # @rbs owners: Array[String]?
      #: (Array[String]?) -> bool
      def missing?(owners)
        owners.nil? || owners.any? { @missing.include?(_1) }
      end

      # The class or module whose body hands the argument to a call on
      # itself, or nil where another place does.
      # @rbs argument: Prism::Node
      #: (Prism::Node) -> String?
      def body_of(argument) = @bodies[argument]

      # The owners and every class the texts derive from one of them.
      # @rbs owners: Array[String]
      #: (Array[String]) -> Array[String]
      def descendants(owners)
        found = owners.dup
        found.each { |each| (@below[each] || []).each { found << _1 unless found.include?(_1) } }
        found
      end

      # What asks an expectation of RSpec's.
      EXPECTED = %i[to not_to to_not].freeze #: Array[Symbol]
      MIXES_IN = %i[include extend prepend].freeze #: Array[Symbol]

      # The classes and modules whose instance methods every module answers,
      # as a class is an Object too: a macro written there defines on
      # whatever class or module calls it.
      EVERYWHERE = Set["Object", "Kernel", "BasicObject"].freeze #: Set[String]

      # Whether an instance of one of the owners may be a module.
      # @rbs owners: Array[String]?
      #: (Array[String]?) -> bool
      def modules?(owners)
        owners.nil? || owners.any? { @modules.include?(_1) || EVERYWHERE.include?(_1) }
      end

      private

      # A call that mixes a module into a class or a module. Only the form
      # whose effect the texts prove counts: one written on self in a class
      # or module body, outside any method, block, or singleton class, that
      # names modules the texts define. Any other (a receiver, a send, a
      # method object, an alias of a module) may lend any module to any
      # class.
      # @rbs node: Prism::CallNode
      # @rbs nesting: Array[String]
      #: (Prism::CallNode, Array[String]) -> void
      def mix(node, nesting)
        name = node.name
        arguments = node.arguments&.arguments || []
        if Redefined::SENDS.include?(name) || Redefined::METHOD_OBJECTS.include?(name)
          first = arguments.first
          sent = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? [first.unescaped] : (@handed[first] || Redefined.literal_values(first) if first)
          mixer = Literal.symbol(sent.first.to_s) if sent && sent.uniq.size == 1 && Redefined::SENDS.include?(name)
          if mixer && MIXES_IN.include?(mixer)
            # `Box.send(:include, Lid)` is the call it names.
            return mixes(node, mixer, arguments.drop(1), nesting)
          elsif sent
            literals = sent.map { Literal.symbol(_1) }
            # extend reaches only singleton classes, never the instance
            # methods a prepend puts ahead.
            @lent = true if literals.any? { MIXERS.include?(_1) }
            @mixing_any = true if literals.any? { MIXERS.include?(_1) && !SINGLETON_MIXERS.include?(_1) }
          elsif !arguments.drop(1).all? { |each| Walk::LITERALS.any? { each.is_a?(_1) } }
            # A computed name may be extend, given a module it passes.
            @lent = @mixing_any = true
          end
          return
        end
        mixes(node, name, arguments, nesting) if MIXERS.include?(name)
      end

      # The call of a mixer, by its name or by a send of the name.
      # @rbs node: Prism::CallNode
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      # @rbs nesting: Array[String]
      #: (Prism::CallNode, Symbol, Array[Prism::Node], Array[String]) -> void
      def mixes(node, name, arguments, nesting)
        # A literal is no module (String#prepend takes one).
        return if !arguments.empty? && arguments.all? { |each| Walk::LITERALS.any? { each.is_a?(_1) } }

        receiver = node.receiver
        here = @renamed ? nil : Redefined.here(nesting)
        unless (receiver.nil? || receiver.is_a?(Prism::SelfNode)) && @depth.zero? && @singleton.zero? && here && !arguments.empty?
          @lent = true
          # A mixin on a constant mixes into that one; any other receiver,
          # or self where the text does not settle it, may be any module.
          written = receiver && module_name(receiver)
          # `Box.singleton_class.prepend(M)` mixes into a singleton class,
          # which no module of the texts is.
          singleton_of = receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class && receiver.receiver && Outline.written(receiver.receiver)
          # Inside a class the name may be another class's.
          factory = Outline.written(receiver.receiver) if receiver.is_a?(Prism::CallNode) && receiver.name == :new && receiver.receiver
          made = factory == "::Class" || (factory == "Class" && nesting.empty?)
          rooted = !arguments.empty? && arguments.all? { (each = module_name(_1)) && (nesting.empty? || each.start_with?("::")) }
          known = rooted || (!arguments.empty? && arguments.all? { module_name(_1) })
          # What the call gives a method to on its own side: `M.extend_object(Box)`
          # names it as the argument.
          into, lent = if singleton_of then [[singleton_of.to_s], arguments]
                       elsif name == :extend_object then [arguments.map { module_name(_1) }, [receiver].compact]
                       elsif name == :extend then [[written], arguments]
                       end
          if into && lent
            lent.each { @given << candidates(module_name(_1) || Redefined::NONE, nesting) } if into.any? { _1.nil? || FACTORY.include?(_1.delete_prefix("::")) }
          elsif made && MIXES.include?(name)
            rooted ? arguments.each { @made << candidates(Outline.written(_1).to_s, nesting) } : @made << nil
          elsif !written && MIXES.include?(name) && GivenNames.whole? && known
            gained = arguments.map { candidates(Outline.written(_1).to_s, nesting) }
            listed = @listed.fetch(node, nil)
            if listed
              listed.flat_map { candidates(_1, nesting) }.each { (@mixed_into[_1] ||= []).concat(gained) }
            else
              # The receiver may be any module, but what it gains is named.
              @strays.concat(gained)
              arguments.each { @strays_in << [module_name(_1).to_s, nesting] } unless rooted
            end
          elsif !written && MIXES.include?(name) && !arguments.empty? && (fresh = arguments.map { Redefined.new_module_names(_1) }).all?
            # `box.prepend(Module.new { def url = nil })` gives it those names.
            @stray_names |= fresh.flatten.compact
          elsif !written
            @mixing_any = true
          elsif %i[append_features prepend_features].include?(name)
            # `N.append_features(M)` mixes N into M.
            arguments.each do |argument|
              target = module_name(argument)
              target ? candidates(target, nesting).each { (@mixed_into[_1] ||= []) << candidates(written, nesting) } : @mixing_any = true
            end
          elsif name != :extend
            targets = candidates(written, nesting)
            arguments.each do |argument|
              next if Walk::LITERALS.any? { argument.is_a?(_1) }

              gained = module_name(argument)
              gained ? targets.each { (@mixed_into[_1] ||= []) << candidates(gained, nesting) } : @unknown_into.merge(targets)
            end
          end
          return
        end
        arguments.each do |argument|
          # A literal is no module (String#prepend takes one).
          next if Walk::LITERALS.any? { argument.is_a?(_1) }

          written = module_name(argument)
          unless written
            @lent = true
            @unknown_into.merge(here) unless name == :extend
            return
          end
          if %i[append_features prepend_features].include?(name)
            # `append_features(Box)` in M mixes M into Box.
            candidates(written, nesting).each { (@mixed_into[_1] ||= []) << here }
            next
          end
          @pending << [name, here, candidates(written, nesting)]
        end
      end

      # The constant that a node writes, nil where it is none or may stand
      # for a class or module of another name.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> String?
      def module_name(node)
        written = Outline.written(node) or return
        written unless @held.held?(written) || (@renamed && !written.start_with?("::"))
      end

      # Whether a class or module body may open one of another name.
      # @rbs name: String
      # @rbs nesting: Array[String]
      #: (String, Array[String]) -> bool
      def renamed?(name, nesting) = (@renamed && !name.start_with?("::")) || @held.opened?(name, nesting)

      # The calls of a module's body that give it no method the walk does not
      # read.
      SETTLED = [*NAMED_DEFINERS, *HOOKS, *ClosedWorld::DIRECTIVES.map(&:to_sym), *ClosedWorld::MIXERS, :public, :private_constant, :public_constant, :public_class_method,
                 :autoload, :require, :require_relative, :require_dependency, :freeze, :raise, :lambda, :proc].to_set.freeze #: Set[Symbol]

      # The library's modules whose extend gives the extended module nothing
      # but the calls named above.
      EXTENDERS = %w[ActiveSupport::Concern Forwardable].freeze #: Array[String]

      # Whether the body of a module may give it methods the walk does not
      # read: it calls a macro on itself that is not one of SETTLED, hands
      # itself to a call, or extends itself with a library's module, whose
      # hook runs.
      # @rbs body: Prism::Node?
      #: (Prism::Node?) -> bool
      def self.busy?(body)
        pending = [body].compact #: Array[Prism::Node]
        while (node = pending.pop)
          case node
          when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode then next
          when Prism::CallNode
            arguments = node.arguments&.arguments || []
            return true if arguments.any?(Prism::SelfNode) && !%i[extend extend_object].include?(node.name)

            if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
              return true unless SETTLED.include?(node.name)
              return true if node.name == :extend && !arguments.all? { _1.is_a?(Prism::SelfNode) || EXTENDERS.include?(Outline.written(_1).to_s.delete_prefix("::")) }
              # A hook's block runs on the class that takes the module.
              next if HOOKS.include?(node.name)
            end
          end
          pending.concat(node.compact_child_nodes)
        end
        false
      end

      # The modules the texts define, by full name.
      # @rbs node: Prism::Node
      # @rbs nesting: Array[String]
      # @rbs found: Set[String]
      #: (Prism::Node, Array[String], Set[String]) -> void
      def defined_modules(node, nesting, found)
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          name = Outline.written(node.constant_path) or return
          full = if name.start_with?("::") then name.delete_prefix("::")
                 else nesting.empty? ? name : "#{nesting.last}::#{name}"
                 end
          if node.is_a?(Prism::ModuleNode)
            found << full
            @busy << full if Hierarchy.busy?(node.body)
          end
          before = @renamed
          @renamed = renamed?(name, nesting)
          node.compact_child_nodes.each { defined_modules(_1, nesting + [full], found) }
          @renamed = before
          return
        end
        if node.is_a?(Prism::CallNode) && node.name == :class_methods
          own = !@renamed && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          (@class_blocks[(nesting.last if own) || Redefined::ANY] ||= []) << (Redefined.names_of_block(node.block) if own)
          # Active Support makes the module that holds them, and a text may
          # mix another into it by that name.
          found << "#{nesting.last}::ClassMethods" if own && nesting.last
        end
        node.compact_child_nodes.each { defined_modules(_1, nesting, found) }
      end

      # @rbs node: Prism::Node
      # @rbs nesting: Array[String]
      # @rbs supers: Hash[String, Array[String]]
      # @rbs answering: Set[String]
      # @rbs mixing: Hash[String, Array[String]]
      #: (Prism::Node, Array[String], Hash[String, Array[String]], Set[String], Hash[String, Array[String]]) -> void
      def read(node, nesting, supers, answering, mixing)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          name = Outline.written(node.constant_path) or return
          full = if name.start_with?("::") then name.delete_prefix("::")
                 else nesting.empty? ? name : "#{nesting.last}::#{name}"
                 end
          @classes << full if node.is_a?(Prism::ClassNode)
          supers[full] = (supers[full] || []) | above(node.superclass, nesting) if node.is_a?(Prism::ClassNode) && node.superclass
          statements = node.body
          body = statements.is_a?(Prism::StatementsNode) ? statements.body : [] #: Array[Prism::Node]
          body.each do |statement|
            answering << full if statement.is_a?(Prism::DefNode) && statement.name == :method_missing && !statement.receiver
            next unless statement.is_a?(Prism::CallNode) && statement.name == :include && !statement.receiver

            (statement.arguments&.arguments || []).each do |argument|
              written = module_name(argument)
              # A module the text does not name may answer a missing name.
              if written.nil?
                answering << full
                next
              end

              prefixes = written.start_with?("::") ? [""] : [""] + nesting + [full]
              bare = written.delete_prefix("::")
              (mixing[full] ||= []).concat(prefixes.map { _1.empty? ? bare : "#{_1}::#{bare}" })
            end
          end
          # A class or module body sets self again, even in a block.
          depth, singleton, before = @depth, @singleton, @renamed
          @depth = @singleton = 0
          @renamed = renamed?(name, nesting)
          node.compact_child_nodes.each { read(_1, nesting + [full], supers, answering, mixing) }
          @depth, @singleton, @renamed = depth, singleton, before
          return
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
          # `Kit = Class.new(Module)` gives the class its superclass.
          made = node.value
          if made.is_a?(Prism::CallNode) && made.name == :new && made.receiver&.slice&.delete_prefix("::") == "Class" && (given = made.arguments&.arguments&.first)
            full = [*nesting.last, node.name.to_s].join("::")
            @classes << full
            supers[full] = (supers[full] || []) | above(given, nesting)
          end
        when Prism::SingletonClassNode
          # In `class << self` an include lends its module to the class.
          @singleton += 1
          node.compact_child_nodes.each { read(_1, nesting, supers, answering, mixing) }
          @singleton -= 1
          return
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode
          # Inside a method or a block self is not the namespace around.
          @depth += 1
          node.compact_child_nodes.each { read(_1, nesting, supers, answering, mixing) }
          @depth -= 1
          return
        end
        if node.is_a?(Prism::CallNode)
          own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          (node.arguments&.arguments || []).each { @bodies[_1] = nesting.last.to_s } if own && @depth.zero? && @singleton.zero? && !nesting.empty? && !@renamed
          list(node)
          group(node, nesting)
          mix(node, nesting) unless @grouped.include?(node)
        end
        node.compact_child_nodes.each { read(_1, nesting, supers, answering, mixing) }
      end

      # The classes that a superclass may be. One the text does not name may
      # be any, Module among them.
      # @rbs superclass: Prism::Node
      # @rbs nesting: Array[String]
      #: (Prism::Node, Array[String]) -> Array[String]
      def above(superclass, nesting)
        written = module_name(superclass) or return ["Module"]
        return [written.delete_prefix("::")] if written.start_with?("::")

        ([""] + nesting).map { _1.empty? ? written : "#{_1}::#{written}" }
      end

      # Notes the calls of RSpec's that mix a module into an example group,
      # whose class is no module and none of the app's: `include Priced`
      # right in `describe`, and `config.include Priced` right in
      # `RSpec.configure`. In `expect(kinds).to include(Priced)` the call is a
      # matcher, and mixes nothing in.
      # @rbs node: Prism::CallNode
      # @rbs nesting: Array[String]
      #: (Prism::CallNode, Array[String]) -> void
      def group(node, nesting)
        block = node.block
        if EXPECTED.include?(node.name)
          asked = node.receiver
          @grouped.merge((node.arguments&.arguments || []).select { _1.is_a?(Prism::CallNode) && _1.name == :include && _1.receiver.nil? }) if asked.is_a?(Prism::CallNode) && ClosedWorld::EXPECTING.include?(asked.name) && asked.receiver.nil?
        elsif block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode)
          calls = body.body.filter_map { _1 if _1.is_a?(Prism::CallNode) }
          if Specs.configure?(node)
            parameters = block.parameters
            inner = parameters.parameters if parameters.is_a?(Prism::BlockParametersNode)
            config = inner&.requireds&.first
            return unless config.is_a?(Prism::RequiredParameterNode) && !Redefined.writes?(block, config.name)

            @grouped.merge(calls.select { |each| MIXES_IN.include?(each.name) && (on = each.receiver).is_a?(Prism::LocalVariableReadNode) && on.name == config.name })
          elsif ClosedWorld::SPEC_GROUPS.include?(node.name) && (@grouped.include?(node) || (@depth.zero? && nesting.empty? && (node.receiver.nil? || node.receiver&.slice&.match?(/\A(?:::)?RSpec\z/))))
            @grouped.merge(calls.select { |each| each.receiver.nil? && (MIXES_IN.include?(each.name) || ClosedWorld::SPEC_GROUPS.include?(each.name)) })
          end
        end
      end

      # Notes what the receiver of a call that stands right in a block
      # holds: self in `Box.class_eval do include(Lid) end`, and the
      # parameter of `[Box, Tin].each do |box|` at the `box.include(Lid)`
      # that opens the block. A later statement does not count there: what
      # runs before it may give the parameter another value.
      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> void
      def list(node)
        array, block = node.receiver, node.block
        return unless block.is_a?(Prism::BlockNode)

        if CLASS_BODIES.include?(node.name) && array && (name = module_name(array))
          body = block.body
          statements = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
          statements.each { @listed[_1] = [name] if _1.is_a?(Prism::CallNode) && (_1.receiver.nil? || _1.receiver.is_a?(Prism::SelfNode)) }
        end
        return unless node.name == :each && array.is_a?(Prism::ArrayNode)

        names = array.elements.filter_map { module_name(_1) }
        parameters = block.parameters
        inner = parameters.parameters if parameters.is_a?(Prism::BlockParametersNode)
        only = inner&.requireds&.first
        body = block.body
        first = body.body.first if body.is_a?(Prism::StatementsNode)
        return unless names.size == array.elements.size && only.is_a?(Prism::RequiredParameterNode) && inner&.compact_child_nodes&.one? && first.is_a?(Prism::CallNode)

        receiver = first.receiver
        @listed[first] = names if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == only.name
      end
    end

    # One walk of one text.
    class Walk
      # The calls whose block runs on a class or a module.
      CLASS_BLOCKS = [*HOOKS, *AT_LOAD, :module_eval, :class_exec, :module_exec].freeze #: Array[Symbol]

      # @rbs @path: String
      # @rbs @tables: Hash[Symbol, Prism::ArrayNode | Prism::HashNode]
      # @rbs @found: Array[Definition]
      # @rbs @at: Prism::Node?
      # @rbs @objects: Hash[Symbol, Array[Prism::Location]]
      # @rbs @hierarchy: Hierarchy
      # @rbs @forwarding: [Symbol, Symbol?, Symbol?]?
      # @rbs @guard: Guard
      # @rbs @guards: Hash[Symbol, Guard]
      # @rbs @module_function: bool
      # @rbs @aliases: Hash[Symbol | Regexp, Symbol]
      # @rbs @looked_up: Hash[Symbol, [Symbol?, bool]]
      # @rbs @pairs: Array[[Array[String | Regexp]?, Array[String | Regexp]? | Symbol, String]]
      # @rbs @call: Prism::CallNode?
      # @rbs @prepends: Array[[Definition, Array[String]?]]
      # @rbs @pathed: Integer
      # @rbs @scopes: Integer
      # @rbs @body: bool
      # @rbs @class_blocks: Hash[Prism::Node, bool]
      # @rbs @runs_on_class: bool
      # @rbs @keys: Set[Integer]
      # The method that a call gives each value of its options to.
      # @rbs @options: Hash[Integer, String]
      # The tree of the walk, and the lists its splats hand on (attribute_lists).
      # @rbs @root: Prism::Node?
      # @rbs @lists: Hash[Prism::SplatNode, Prism::ArrayNode]?
      # @rbs @assigned: Set[Symbol]
      # @rbs @new_modules: Hash[Symbol, Array[String]]
      # @rbs @code: Array[Symbol]
      # @rbs @macros: Hash[Symbol, Array[Array[Prism::Node]]]?
      # @rbs @handed: Hash[Prism::Node, Array[String]]
      # @rbs @def: Prism::DefNode?
      # @rbs @concern: String?

      # at is the call whose string this walk reads, where each definition
      # is placed, none of them a def of the file's.
      # @rbs path: String
      # @rbs tables: Hash[Symbol, Prism::ArrayNode | Prism::HashNode]
      # @rbs found: Array[Definition]
      # @rbs hierarchy: Hierarchy
      # @rbs at: Prism::Node?
      # @rbs aliases: Hash[Symbol | Regexp, Symbol]
      # @rbs pairs: Array[[Array[String | Regexp]?, Array[String | Regexp]? | Symbol, String]]
      # @rbs prepends: Array[[Definition, Array[String]?]]
      # @rbs assigned: Set[Symbol]
      # @rbs code: Array[Symbol]
      # @rbs macros: Hash[Symbol, Array[Array[Prism::Node]]]?
      # @rbs handed: Hash[Prism::Node, Array[String]]
      #: (String, Hash[Symbol, Prism::ArrayNode | Prism::HashNode], Array[Definition], Hierarchy, ?Prism::Node?, ?Hash[Symbol | Regexp, Symbol], ?Array[[Array[String | Regexp]?, Array[String | Regexp]? | Symbol, String]], ?Array[[Definition, Array[String]?]], ?Set[Symbol], ?Array[Symbol], ?Hash[Symbol, Array[Array[Prism::Node]]]?, ?Hash[Prism::Node, Array[String]]) -> void
      def initialize(path, tables, found, hierarchy, at = nil, aliases = {}, pairs = [], prepends = [], assigned = Set.new, code = [], macros = nil, handed = {})
        @handed = handed
        @code = code
        @macros = macros
        @def = nil
        @assigned = assigned
        @prepends = prepends
        @pathed = 0
        @scopes = 0
        @concern = nil
        # Whether self is the class or module whose body is innermost, as
        # in a body inside a block, which still opens that class.
        @body = false
        blocks = {} #: Hash[Prism::Node, bool]
        @class_blocks = blocks.compare_by_identity
        @runs_on_class = false
        @keys = Set.new
        @options = {}
        @aliases = aliases
        # What the aliases say of each name the file calls: a name with
        # none is matched against every pattern among them.
        @looked_up = {}
        @pairs = pairs
        @path = path
        @tables = tables
        @found = found
        @root = nil
        @lists = nil
        @hierarchy = hierarchy
        @at = at
        @macros = macros
        @forwarding = nil
        @objects = {}
        @guard = Guard.new(exposures: [], statements: [], loops: false)
        @guards = {}
        @module_function = false
        @call = nil
        @new_modules = {}
      end

      # The bodies that `module_function` with no arguments changes the
      # defs of, from the call to the body's end.
      BODIES_OF_SCOPES = [Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

      # @rbs node: Prism::Node
      # @rbs scope: Scope
      #: (Prism::Node, Scope) -> void
      def visit(node, scope)
        @root ||= node
        return visit_node(node, scope) unless BODIES_OF_SCOPES.any? { node.is_a?(_1) }

        mode = @module_function
        @module_function = false
        begin
          visit_node(node, scope)
        ensure
          @module_function = mode
        end
      end

      # @rbs node: Prism::Node
      # @rbs scope: Scope
      #: (Prism::Node, Scope) -> void
      def visit_node(node, scope)
        # A string a call evaluates may read a local the text writes elsewhere.
        @new_modules = Redefined.new_modules(node) if node.is_a?(Prism::ProgramNode) && @at.nil?
        # The call the walk is at, which a read of a local is checked in.
        @call = node.is_a?(Prism::CallNode) ? node : nil
        # The name of a prepend as a value (a send, an alias, a method
        # object) is no shape the walk lists: it may prepend any module to
        # any class.
        # A hash key, as `prepend: true` of a callback, names an option, and
        # some values run nothing (Redefined.said).
        Redefined.said(node).each { @keys << _1.object_id }
        Redefined.options(node).each { @options[_1.object_id] = node.name.to_s } if node.is_a?(Prism::CallNode)
        if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && !@keys.include?(node.object_id) && Redefined::PREPENDERS.map(&:to_s).include?(node.unescaped)
          to = @options[node.object_id]
          add(node, scope, nil, nil, nil, "#{node.unescaped} named as a value#{" for an option of #{to}" if to}")
        end
        nesting = scope.nesting
        case node
        when Prism::ClassNode, Prism::ModuleNode
          name = Outline.written(node.constant_path)
          # A block changes what a def in it defines on, and leaves the
          # scope of a class statement as it is written.
          nesting = nesting.reject { Redefined::MARKS.include?(_1) || _1.include?("|") }
          inner = if name.nil? then nesting + [Redefined::NONE]
                  elsif name.start_with?("::") then [name.delete_prefix("::")]
                  else nesting + [nesting.empty? ? name : "#{nesting.last}::#{name}"]
                  end
          # What a body under another name defines may be on any class.
          held = !name.nil? && ((scope.held && !name.start_with?("::")) || @hierarchy.held.opened?(name, nesting))
          inner += [Redefined::ANY] if held
          classes = Redefined.here(inner)
          space = if node.is_a?(Prism::ModuleNode) then "extended"
                  elsif @hierarchy.modules?(classes) || @hierarchy.missing?(classes) then "module"
                  else "object"
                  end
          # A header written from the top (`class ::C`) leaves the scopes
          # around it out of the nesting, and one written as a path inside
          # another (`module Outer; class A::B`) names scopes Ruby does not
          # read constants in, so the nesting is not the lexical scope.
          path = node.constant_path
          pathed = path.is_a?(Prism::ConstantPathNode) && (path.parent.nil? || !nesting.empty?)
          @pathed += 1 if pathed
          @scopes += 1
          body, concern = @body, @concern
          @body = true
          @concern = (inner.last if !held && node.is_a?(Prism::ModuleNode) && concern?(node))
          node.compact_child_nodes.each { visit(_1, scope.with(nesting: inner, singleton: false, instance: false, own: nil, space:, held:)) }
          @body, @concern = body, concern
          @pathed -= 1 if pathed
          @scopes -= 1
          return
        when Prism::SingletonClassNode
          body = node.body
          owners = owners_of(node.expression, scope)
          @scopes += 1
          if node.expression.is_a?(Prism::SelfNode)
            # In an instance method self is the object, whose singleton
            # class answers ahead of its class's instance methods.
            visit(body, scope.with(singleton: scope.instance ? nil : true, instance: false)) if body
          elsif body
            # `class << Box` opens Box's singleton class wherever it stands.
            in_body = @body
            @body = false
            visit(body, scope.with(nesting: nesting + [entry(owners)], singleton: Redefined.side(owners, true), settled: false, instance: false, own: nil, space: "module"))
            @body = in_body
          end
          @scopes -= 1
          return
        when Prism::DefNode
          receiver = node.receiver
          # `def Box.x` defines Box.x as `def self.x` in Box does. A def on
          # another object may be one on any class.
          owners = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? Redefined.here(nesting) : owners_of(receiver, scope)
          place = @at || node
          @found << Definition.new(path: @path, offset: place.location.start_offset, line: place.location.start_line,
                                   owners:, singleton: Redefined.side(owners, receiver.nil? ? scope.singleton : !(receiver.is_a?(Prism::SelfNode) && scope.instance) || nil),
                                   names: [node.name.to_s], label: @at ? "a def in a string" : "def", settled: scope.settled, def: @at.nil?)
          # After `module_function` with no arguments a def also copies
          # itself to the module, over a method of the module of its name.
          if @module_function && receiver.nil? && !scope.singleton
            @found << Definition.new(path: @path, offset: place.location.start_offset, line: place.location.start_line,
                                     owners:, singleton: true, names: [node.name.to_s], label: "module_function before a def",
                                     settled: scope.settled, def: @at.nil?)
          end
          body = node.body
          if body
            forwarding, objects, guard, guards, mode = @forwarding, @objects, @guard, @guards, @module_function
            @module_function = false
            @forwarding = forwarded(node)
            @objects = objects(node)
            @guard = guard_of([node.parameters, body].compact, body)
            inner = inside(node, scope, owners)
            outer_def = @def
            @def = node
            # A def's literal local is held to the def's guard.
            @guards = guards.merge(inner.bound.keys.to_h { [_1, @guard] })
            in_body = @body
            @body = false
            visit(body, inner)
            @def = outer_def
            @body = in_body
            @forwarding = forwarding
            @objects = objects
            @guard = guard
            @guards = guards
            @module_function = mode
          end
          return
        when Prism::AliasMethodNode
          @pairs << [names(node.new_name, scope), names(node.old_name, scope), place(node)]
          add(node, scope, Redefined.here(nesting), scope.singleton, names(node.new_name, scope), "alias")
        when Prism::UndefNode
          node.names.each { add(node, scope, Redefined.here(nesting), scope.singleton, names(_1, scope), "undef") }
        when Prism::CallNode
          call(node, scope)
          receiver = node.receiver
          arguments = node.arguments
          block = node.block
          @class_blocks[block] = true if block && (CLASS_BLOCKS.include?(node.name) || (%i[new define].include?(node.name) && %w[Class Module Struct Data].include?(receiver&.slice&.delete_prefix("::"))))
          if Redefined::HOOKS.include?(node.name) && block && !receiver
            # A concern runs the block of class_methods once, in the module
            # that it keeps under this name.
            home = node.name == :class_methods && @concern == nesting.last && @body && @hierarchy.blocks && !@hierarchy.assigned?("ClassMethods")
            visit(block, scope.with(nesting: nesting + [home ? "#{nesting.last}::ClassMethods" : Redefined::ANY], singleton: false, settled: false, instance: false, own: nil, space: "module"))
            return
          end
          # `send(:class_eval, ...)` runs as `class_eval(...)` does.
          called, given = sent(node)
          prepend(node, scope, receiver, given) if called == :prepend
          features(node, scope, receiver, given) if called == :prepend_features
          if Redefined::EVALS.include?(called) && (text = given.first)
            # A literal string is read as Ruby; any other may define any name.
            owners, side = called == :eval ? [Redefined.here(nesting), false] : body_owners(called, receiver, scope)
            # `eval` runs its text where it stands, the others on their receiver.
            inner = called == :eval ? nesting : nesting + [entry(owners)]
            parsed = Prism.parse(text.unescaped) if text.is_a?(Prism::StringNode)
            if parsed&.success?
              evaluated = called == :eval ? scope.with(settled: false) : scope.with(nesting: inner, singleton: side, settled: false, instance: false, own: nil, space: "module")
              place = @at || node
              # A string that loads or runs a template runs code too.
              # A string may read any local of the code around it, so where
              # the texts make a template any receiver in it may hold one.
              none = {} #: Hash[String, Array[Symbol]]
              Redefined.runners([[@path, parsed.value]], @code.include?(:result) ? nil : none).each do |each|
                @found << each.with(offset: place.location.start_offset, line: place.location.start_line)
              end
              Walk.new(@path, @tables, @found, @hierarchy, place, @aliases, @pairs, @prepends, @assigned, @code, @macros).visit(parsed.value, evaluated)
            elsif called != :eval && (expansions = expansions(node, text))
              # A string macro defines what each literal argument makes of
              # its text, read as a literal string would be.
              evaluated = scope.with(nesting: inner, singleton: side, settled: false, instance: false, own: nil, space: "module")
              expansions.each do |expanded, body|
                made = body ? evaluated.with(nesting: nesting + [body], singleton: false) : evaluated
                Walk.new(@path, @tables, @found, @hierarchy, @at || node, @aliases, @pairs, @prepends, @assigned, @code, @macros).visit(expanded, made)
              end
            else
              # Any other string may reopen any class (`class ::Other`) or
              # define on a named one (`def Other.x`), so it counts on every
              # owner, not only where it runs.
              add(node, scope, nil, nil, nil, "#{called} of a string")
            end
          end
          if Redefined::BODIES.include?(called) && block
            visit(receiver, scope) if receiver
            visit(arguments, scope) if arguments
            owners, side = body_owners(called, receiver, scope)
            inner = nesting + [entry(owners)]
            # A block it is passed (`&blk`) is written elsewhere, and its defs
            # define on the receiver any name.
            add(node, scope, owners, nil, nil, "#{called} of #{Redefined::HANDED}") if block.is_a?(Prism::BlockArgumentNode)
            visit(block, scope.with(nesting: inner, singleton: side, settled: false, instance: false, own: nil, space: "module"))
            return
          end
          # A refinement's defs answer for the refined class wherever a
          # `using` reaches, so they count as the class's own body.
          refined = arguments&.arguments || []
          if called == :refine && block.is_a?(Prism::BlockNode) && receiver.nil? && refined.size == 1
            visit(arguments, scope) if arguments
            owners, side = body_owners(:class_eval, refined.first, scope)
            visit(block, scope.with(nesting: nesting + [entry(owners)], singleton: side, settled: false, instance: false, own: nil, space: "module"))
            return
          end
          # `Class.new(Box, &body)` gives a class below Box any method.
          if block.is_a?(Prism::BlockArgumentNode) && node.name == :new && (made = made_from(node, scope)) && made != Redefined::MADE
            add(node, scope, made == Redefined::ANY ? nil : made.split("|"), false, nil, "a class made with #{Redefined::HANDED}")
          end
          # The block of `Class.new(Box)` runs on a class below Box, and one
          # that makes a class from nothing on no class that a text names.
          if block.is_a?(Prism::BlockNode) && (made = made_from(node, scope))
            visit(arguments, scope) if arguments
            visit(block, scope.with(nesting: nesting + [made], singleton: false, settled: false, instance: false, own: nil, space: "module"))
            return
          end
          table = rows_of(receiver, node.name)
          if table && block.is_a?(Prism::BlockNode)
            visit(receiver, scope) if receiver
            visit(arguments, scope) if arguments
            bound = bind(block, table, with_index: node.name == :each_with_index)
            # A block parameter is the block's own local: only code the
            # block runs before the read may set it.
            guards = @guards
            inner = guard_of([block.parameters, block.body].compact, block.body)
            @guards = guards.merge(bound.keys.to_h { [_1, inner] })
            visit(block, scope.with(settled: false, bound: scope.bound.merge(bound)))
            @guards = guards
            return
          end
          # Any other method may run its block on a class it is given or
          # makes, as `builder(Box) { def total = 0 }` may.
          if block.is_a?(Prism::BlockNode) && !Redefined.keeps_self?(node)
            node.compact_child_nodes.each do |child|
              visit(child, child.equal?(block) ? scope.with(nesting: nesting + [Redefined::ANY], singleton: false, settled: false, instance: false, own: nil, space: "module") : scope)
            end
            return
          end
        when Prism::BlockNode, Prism::LambdaNode
          body, runs_on_class = @body, @runs_on_class
          @body = false
          @runs_on_class = @class_blocks.key?(node)
          node.compact_child_nodes.each { visit(_1, scope.with(settled: false)) }
          @body, @runs_on_class = body, runs_on_class
          return
        end
        node.compact_child_nodes.each { visit(_1, scope) }
      end

      private

      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      #: (Prism::CallNode, Scope) -> void
      def call(node, scope)
        # A send of a name the text gives is read as the call it makes, so
        # every reader below sees one form.
        name, arguments = sent(node)
        reach(node, scope, name, arguments)
      end

      # What the call does by one of the names it may take. A send that chooses
      # among names the text writes, as `x.send(first? ? :sub : :gsub, y)`, is
      # read as a call by each of them, so each does what it does alone. One
      # that may run a string or a body on another self is left whole, since
      # the walk reads the body of such a call by the name that stands there.
      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::CallNode, Scope, Symbol, Array[Prism::Node]) -> void
      def reach(node, scope, name, arguments)
        if sends?(name, arguments) && (first = arguments.first) && (chosen = Outline.choices(first)) && chosen.none? { (Redefined::BODIES + Redefined::EVALS).include?(Literal.symbol(_1)) }
          chosen.each { reach(node, scope, Literal.symbol(_1), arguments.drop(1)) }
          return
        end
        # A single expansion can carry both an eval selector and source
        # reopening any owner, even through instance_eval on an object.
        first_argument = arguments.first
        if sends?(name, arguments) && (first_argument.is_a?(Prism::SplatNode) || first_argument.is_a?(Prism::ForwardingArgumentsNode))
          add(node, scope, nil, nil, nil, "#{name} with a packed selector")
          return
        end
        receiver = node.receiver
        side = scope.singleton #: bool?
        on_self = receiver.nil? || receiver.is_a?(Prism::SelfNode)
        # In an instance method self is the object, and a definer it calls
        # is the object's own method, not Module's. The object's own
        # definers still put a method ahead of its class's: a singleton
        # method, a module it extends, or a string it runs.
        name = Redefined::SAME_AS.fetch(name, name)
        # A block in a class body may run on an object of the class, as a
        # callback's does, and the text does not say which blocks do, but for
        # those that Rails and Ruby run on a class.
        around = scope.nesting.reverse.find { _1 != Redefined::ANY } if on_self && !scope.instance && !scope.settled && !@body && @def.nil? && !@runs_on_class
        if on_self && (scope.instance || around) && OBJECT_DEFINERS.include?(name)
          first = %i[define_singleton_method].include?(name) ? names(arguments.first, scope) : nil
          home = around ? [around] : scope.nesting
          add(node, scope, Redefined.here(home)&.then { @hierarchy.descendants(_1) }, false, first, "#{name} on the object")
        end
        return if on_self && scope.instance

        # A call of an alias of a runner runs that runner; one of an alias
        # the texts do not settle may run any of them.
        original, aliased = @looked_up[name] ||= [Redefined.lookup(@aliases, name), Redefined.aliased?(@aliases, name)]
        if original
          # An alias of a method-object maker is read as the maker, which
          # hands out a callable of Module's that may be bound to any module.
          if original == Redefined::WILD || !(Redefined::NAMED_DEFINERS + Redefined::SENDS + Redefined::METHOD_OBJECTS).include?(original)
            # An alias of an eval runs a string, which may reopen any class.
            # An alias of one that runs a file or a template may define on any owner.
            owners = (original == Redefined::WILD || Redefined::EVALS.include?(original)) && Redefined.code?(arguments) || @code.include?(original) ? nil : (on_self ? Redefined.here(scope.nesting) : owners_of(receiver, scope))
            add(node, scope, owners, nil, nil, aliased ? "#{name}, an alias of a definer" : Redefined::ANY_CALL)
            return
          end
          name = Redefined::SAME_AS.fetch(original, original)
        end
        if sends?(name, arguments)
          # method_missing passing the missed call on as it came: the
          # call is in the texts, where it counts on any owner.
          return if passed_on?(arguments)

          sent = names(arguments.first, scope)
          # A send of an eval, of another send, or of a method object runs
          # code or a name this call does not hold, so it may define any
          # name on the owners. A literal eval name is read where the walk
          # visits the call.
          # The method family returns a callable of the name it is passed.
          runners = (Redefined::BODIES + Redefined::EVALS + Redefined::SENDS + Redefined::METHOD_OBJECTS).map(&:to_s)
          literal = arguments.first.is_a?(Prism::SymbolNode) || arguments.first.is_a?(Prism::StringNode)
          if sent && !(literal && sent.all? { (Redefined::BODIES + Redefined::EVALS).map(&:to_s).include?(_1) }) &&
             sent.any? { |each| each.is_a?(Regexp) ? runners.any? { each.match?(_1) } : runners.include?(each) }
            # The name may be an eval of a string the text does not show,
            # which may reopen any class.
            # An unbound method of Module may be bound to any module.
            unbound = sent.any? { |each| %w[instance_method public_instance_method].any? { each.is_a?(Regexp) ? each.match?(_1) : each == _1 } }
            owners = Redefined.code?(arguments.drop(1)) || unbound ? nil : owners_of(receiver, scope)
            add(node, scope, owners, nil, nil, "#{name} of an eval or a send")
            return
          end
          # A name that a table, a list, or a choice gives may mix any module
          # in, and the readers of a mixin look for the call by its own name.
          mixers = (ClosedWorld::MIXERS + Redefined::PREPENDERS).map(&:to_s)
          if sent && !literal && !arguments.drop(1).all? { |each| LITERALS.any? { each.is_a?(_1) } } && sent.any? { |each| each.is_a?(Regexp) ? mixers.any? { each.match?(_1) } : mixers.include?(each) }
            add(node, scope, nil, nil, nil, "#{name} of a name that may mix a module in")
            return
          end
          definers = Redefined::NAMED_DEFINERS.map(&:to_s)
          return if sent && sent.none? { |each| each.is_a?(Regexp) ? definers.any? { each.match?(_1) } : definers.include?(each) }

          method = sent&.one? ? sent.first : nil
          unless method.is_a?(String)
            # A name the text does not settle may call any of the definers,
            # which define only the names the call passes them.
            defined = node.block ? nil : passed_names(arguments.drop(1), scope)
            # The name may be `method` or `send`, which hand a definer they are
            # passed the names of a later call.
            defined = nil if defined&.any? { Redefined.runs?(_1) }
            if defined&.empty?
              # With no argument and no block the name may still be
              # `module_function`, which turns each later def into a method
              # of the module too.
              @module_function = true if arguments.one? && !node.block
              return
            end

            # The name may be an eval, which runs a string on any class.
            owners = defined.nil? && Redefined.code?(arguments.drop(1)) ? nil : owners_of(receiver, scope)
            # The name may be alias_method, which may make a runner of another.
            @pairs << [names(arguments[1], scope), names(arguments[2], scope), place(node)] if arguments.size > 2 && Redefined.two_names?(arguments.drop(1))
            add(node, scope, owners, nil, defined, "#{name} of a computed name")
            return
          end
          name = Literal.symbol(method)
          name = Redefined::SAME_AS.fetch(name, name)
          arguments = arguments.drop(1)
        end
        if Redefined::METHOD_OBJECTS.include?(name)
          return unless ClosedWorld.method_object?(arguments)

          # A method object of a definer may be called anywhere, with any
          # name: `m = Box.method(:define_method); m.call(:x) { }`. One of
          # Module's instance methods may be bound to any module.
          held = names(arguments.first, scope)
          code = held&.any? { |each| each.is_a?(String) && @code.include?(each.to_sym) }
          if held.nil? || code || held.any? { Redefined.runs?(_1) }
            # A method object of alias_method may make a runner of any name.
            @pairs << [nil, nil, place(node)] if held.nil? || held.include?("alias_method")
            # Any owner: a Method of a definer unbinds to one of Module's
            # instance methods, which binds to any module (`bind_call`).
            add(node, scope, nil, nil, nil, "#{name} of a definer")
          end
          return
        end
        if name == :module_function
          # Without arguments it turns each later def of the body into a
          # method of the module too; with them, it copies each named one.
          if arguments.empty?
            @module_function = true
          else
            named = arguments.map { names(_1, scope) }
            owners = on_self ? Redefined.here(scope.nesting) : owners_of(receiver, scope)
            add(node, scope, owners, true, named.all? ? named.flatten.compact : nil, "module_function")
          end
          return
        end
        return forwarder(node, scope, name, arguments) if Redefined::FORWARDERS.key?(name) || (name == :delegate && arguments.one? && [Prism::KeywordHashNode, Prism::HashNode].include?(arguments.first.class))
        return macro(node, scope, name, arguments) if Redefined::MACROS.key?(name) || name == :delegate || name == :alias_attribute
        # A module extended onto an object the texts do not name answers
        # ahead of the instance methods of the object's class, any name.

        if name == :extend && !on_self && ((extended = owners_of(receiver, scope)).nil? || extended.include?(Redefined::OBJECT))
          add(node, scope, extended, false, nil, Redefined::EXTENDED)
          return
        end
        if name == :define_singleton_method
          side = true
        elsif !Redefined::DEFINERS.include?(name)
          return
        end
        if receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class && !receiver.arguments
          owners = owners_of(receiver.receiver, scope)
          # An object's singleton class answers ahead of its class's
          # instance methods.
          side = (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode)) && scope.instance ? nil : true
        else
          owners = owners_of(receiver, scope)
        end
        # An alias, or a method made from a method object, may make a name
        # that runs a runner.
        @pairs << [names(arguments[0], scope), names(arguments[1], scope), place(node)] if name == :alias_method
        if %i[define_method define_singleton_method].include?(name)
          made = arguments[1] || (node.block.is_a?(Prism::BlockArgumentNode) ? node.block.expression : nil)
          # A method object names the method it holds; anything else may
          # hold any.
          if made
            held = case made
                   when Prism::CallNode then Redefined::METHOD_OBJECTS.include?(made.name) ? names(made.arguments&.arguments&.first, scope) : Redefined::PROC
                   when Prism::SymbolNode then [made.unescaped]
                   else Redefined::PROC
                   end
            @pairs << [names(arguments[0], scope), held, place(node)]
          end
        end
        given = %i[alias_method define_method define_singleton_method].include?(name) ? arguments.first(1) : arguments
        given.each do |argument|
          written = argument.is_a?(Prism::SplatNode) ? listed(argument, scope) : names(argument, scope)
          if written && name == :attr_accessor
            written = written.flat_map { |each| each.is_a?(String) ? [each, "#{each}="] : [each, /#{each.source}=/] }
          elsif written && name == :attr_writer
            written = written.map { |each| each.is_a?(String) ? "#{each}=" : /#{each.source}=/ }
          end
          add(node, scope, owners, side, written, name.to_s)
        end
      end

      # Whether a call sends a name it is given. `try` with no argument
      # runs its block.
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      #: (Symbol, Array[Prism::Node]) -> bool
      def sends?(name, arguments) = Redefined::SENDS.include?(name) || (Redefined::LIBRARY_SENDS.include?(name) && !arguments.empty?)

      # A call of Forwardable. The same names define on a class's instances
      # after `extend Forwardable` and on the object itself after `extend
      # SingleForwardable`, so the definition is on either side.
      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::CallNode, Scope, Symbol, Array[Prism::Node]) -> void
      def forwarder(node, scope, name, arguments)
        owners = owners_of(node.receiver, scope)
        given = case Redefined::FORWARDERS[name]
                when :rest then arguments.drop(1)
                when :last then arguments.last(1)
                else
                  pairs = arguments.flat_map { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) ? _1.elements : [_1] }
                  pairs.map { _1.is_a?(Prism::AssocNode) ? _1.key : _1 }.flat_map { _1.is_a?(Prism::ArrayNode) ? _1.elements : [_1] }
                end
        # A splat may hold the accessor and the names.
        given = arguments if arguments.first.is_a?(Prism::SplatNode)
        given.each { add(node, scope, owners, nil, names(_1, scope), name.to_s) }
      end

      # A macro of Active Support or Active Model, on the owner the call's
      # receiver names, with the names its arguments give.
      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      # @rbs name: Symbol
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::CallNode, Scope, Symbol, Array[Prism::Node]) -> void
      def macro(node, scope, name, arguments)
        owners = owners_of(node.receiver, scope)
        given = arguments.reject { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) }
        last = arguments.last
        # Keywords come last.
        options = last.is_a?(Prism::KeywordHashNode) ? last : nil
        option = ->(key) do
          pair = options&.elements&.find { |each| each.is_a?(Prism::AssocNode) && each.key.is_a?(Prism::SymbolNode) && each.key.unescaped == key }
          pair.is_a?(Prism::AssocNode) ? pair.value : nil
        end #: ^(String) -> Prism::Node?
        case name
        when :delegate
          prefix = option.("prefix")
          to = option.("to")
          lead = case prefix
                 when nil, Prism::FalseNode then ""
                 when Prism::TrueNode then (each = names(to, scope)&.first).is_a?(String) ? "#{each.delete_prefix("@")}_" : nil
                 else (each = names(prefix, scope)&.first).is_a?(String) ? "#{each}_" : nil
                 end
          given.each do |argument|
            written = names(argument, scope)
            # A prefix the text does not spell can be any name before `_`.
            written = written&.map do |each|
              if lead.nil? then /\A.*_#{inner(each)}\z/
              elsif each.is_a?(String) then "#{lead}#{each}"
              else /\A#{Literal.pattern(lead)}#{inner(each)}\z/
              end
            end
            add(node, scope, owners, scope.singleton, written, "delegate")
          end
        when :alias_attribute
          written = names(given.first, scope)
          # The attribute's reader, writer, query, and the methods of its
          # changes all start with the new name.
          written = written&.map { |each| /\A#{inner(each)}/ }
          add(node, scope, owners, false, written, "alias_attribute")
        else
          forms = Redefined::MACROS.fetch(name)
          side = Redefined::BOTH_SIDES.include?(name) ? nil : scope.singleton
          (name == :delegate_missing_to ? [nil] : given).each do |argument|
            written = argument ? names(argument, scope) : [""]
            # The second argument is the attribute's type, as in
            # `attribute :code, UpcaseString.new`.
            next if name == :attribute && written.nil? && !argument.equal?(given.first)
            written = written&.flat_map do |each|
              forms.map do |form|
                pieces = form.split("%s", -1)
                each.is_a?(String) ? pieces.join(each) : /\A#{pieces.map { Literal.pattern(_1) }.join(inner(each))}\z/
              end
            end
            add(node, scope, owners, side, written, name.to_s)
          end
        end
      end

      # A name as a pattern to put inside another, with no anchors.
      # @rbs each: String | Regexp
      #: (String | Regexp) -> String
      def inner(each)
        each.is_a?(String) ? Literal.pattern(each) : each.source.delete_prefix("\\A").delete_suffix("\\z")
      end

      # The names a node can give as a method name: the strings of a
      # literal, of a table's column bound to a block parameter, or a
      # pattern of an interpolation's literal parts; nil for any.
      # @rbs node: Prism::Node?
      # @rbs scope: Scope
      #: (Prism::Node?, Scope) -> Array[String | Regexp]?
      def names(node, scope)
        case node
        when Prism::SymbolNode, Prism::StringNode then [node.unescaped]
        when Prism::LocalVariableReadNode
          return @handed[node] if @handed.key?(node)

          held = scope.bound[node.name]
          guard = @guards[node.name]
          held && guard && unexposed?(node, guard) ? held : nil
        when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
          pieces = node.parts.map do |part|
            case part
            when Prism::StringNode then Literal.pattern(part.unescaped)
            when Prism::EmbeddedStatementsNode
              inner = part.statements&.body || []
              strings = inner.one? ? names(inner.first, scope) : nil
              strings&.all?(String) ? "(?:#{strings.map { Literal.pattern(_1.to_s) }.join("|")})" : ".*"
            else ".*"
            end
          end
          # Anchored at both ends, unlike the =~ of a bare pattern.
          [Regexp.new("\\A#{pieces.join}\\z")]
        end
      end

      # The names that a splat hands on, nil for any: those of a literal
      # list, or of a constant that holds one.
      # @rbs node: Prism::SplatNode
      # @rbs scope: Scope
      #: (Prism::SplatNode, Scope) -> Array[String | Regexp]?
      def listed(node, scope)
        root = @root or return
        table = (@lists ||= Redefined.attribute_lists(root))[node]
        # `*DAYS` of a hash gives its pairs.
        table ||= table_of(node.expression).then { |held| held if held.is_a?(Prism::ArrayNode) }
        return if table.nil?

        found = table.elements.map { names(_1, scope) }
        found.flatten.compact if found.all?
      end

      # A prepend puts the module's methods ahead of every def of the
      # class, wherever the call stands, so it is a definition that is never
      # before a def (settled false). Its names wait for every text
      # (Redefined.places): here they are the modules it may name.
      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      # @rbs receiver: Prism::Node?
      # @rbs given: Array[Prism::Node]
      #: (Prism::CallNode, Scope, Prism::Node?, Array[Prism::Node]) -> void
      def prepend(node, scope, receiver, given)
        nesting = scope.nesting
        of = receiver.receiver if receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class
        singleton_class = receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class
        owners = if receiver.nil? || receiver.is_a?(Prism::SelfNode) then Redefined.here(nesting)
                 elsif singleton_class then of ? owners_of(of, scope) : Redefined.here(nesting)
                 else owners_of(receiver, scope)
                 end
        place = @at || node
        # Only two shapes name what they prepend to: a prepend on self in a
        # class or module body as the text loads, and one on a constant.
        # Any other may reach any class, and its module any name.
        on_self = (receiver.nil? || receiver.is_a?(Prism::SelfNode)) && (scope.settled || @body)
        constant = ->(each) { each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode) } #: ^(Prism::Node?) -> bool
        on_constant = constant.(receiver)
        # `Box.singleton_class.prepend(M)` names both, as `class << Box` does.
        on_singleton = singleton_class && (of.nil? || of.is_a?(Prism::SelfNode) ? scope.settled || @body : constant.(of))
        # A constant some text assigns may hold another class or module, a
        # path through Object names the constant under another name, and a
        # header written as a path hides the lexical scopes.
        hidden = ->(each) { each.match?(/\A(::)?Object::/) || @hierarchy.assigned?(each.split("::").last.to_s) || @hierarchy.held.held?(each) }
        named = [receiver && Outline.written(receiver), of && Outline.written(of), *given.map { Outline.written(_1) }, *nesting].compact
        if scope.held || named.any?(&hidden)
          on_self = on_constant = on_singleton = false
        end
        # Under a header written as a path, self is still the class the
        # header opens, as for its defs, but a constant is not looked up
        # through the scopes the path names.
        on_constant = on_singleton = false if @pathed.positive?
        owners = nil unless on_self || on_constant || singleton_class
        # A receiver the text does not settle may be a singleton class, so
        # the prepend may reach either side.
        singleton = if singleton_class then true
                    elsif on_self then scope.singleton
                    elsif on_constant then false
                    end
        # A literal is no module, and String#prepend takes one: Module#prepend
        # refuses it.
        passed = !given.empty?
        given = given.reject { |argument| LITERALS.any? { argument.is_a?(_1) } }
        return if passed && given.empty?
        given.each do |argument|
          # A module made in this text from plain defs puts only their names
          # ahead, whatever it is prepended to.
          made = argument.is_a?(Prism::LocalVariableReadNode) ? @new_modules[argument.name] : Redefined.new_module_names(argument)
          if made
            @found << Definition.new(path: @path, offset: place.location.start_offset, line: place.location.start_line, owners:,
                                     singleton:, names: made, label: "prepend of a new module", settled: false, def: false)
            next
          end
          written = Outline.written(argument)
          open = false
          modules = if written.nil? || (singleton_class && !on_singleton) then nil
                    elsif on_self || on_constant || on_singleton
                      written.start_with?("::") ? [written.delete_prefix("::")] : ([""] + nesting.reject { Redefined::MARKS.include?(_1) || _1.include?("|") }).map { _1.empty? ? written : "#{_1}::#{written}" }
                    elsif GivenNames.whole? && !hidden.(written) && ((@scopes.zero? && @at.nil?) || written.start_with?("::"))
                      # Outside every class and module, a constant is
                      # Object's own, so the text names the module whatever
                      # the receiver is.
                      open = true
                      [written.delete_prefix("::")]
                    elsif GivenNames.whole? && !hidden.(written) && @at.nil? && @pathed.zero? && nesting.none? { _1.include?("|") } && @hierarchy.settles?(written, nesting)
                      # `included { prepend Priced }` in a concern: any class
                      # may run the block, which still reads the constant
                      # where it is written.
                      open = true
                      @hierarchy.candidates(written, nesting)
                    end
          definition = Definition.new(path: @path, offset: place.location.start_offset, line: place.location.start_line, owners:,
                                      singleton:, names: nil, label: "prepend of #{written || "a module"}#{TO_ANY if open}", settled: false, def: false)
          @found << definition
          @prepends << [definition, modules]
        end
        @found << Definition.new(path: @path, offset: place.location.start_offset, line: place.location.start_line, owners:,
                                 singleton:, names: nil, label: "prepend", settled: false, def: false) if given.empty? || given.any? { _1.is_a?(Prism::SplatNode) }
      end

      # `M.prepend_features(Box)` prepends the receiver to the argument, as
      # `Box.prepend(M)` does.
      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      # @rbs receiver: Prism::Node?
      # @rbs given: Array[Prism::Node]
      #: (Prism::CallNode, Scope, Prism::Node?, Array[Prism::Node]) -> void
      def features(node, scope, receiver, given)
        # With no argument, the call raises and prepends nothing that counts.
        owners = given.empty? ? nil : owners_of(given.fetch(0), scope)
        nesting = scope.nesting
        written = receiver.nil? || receiver.is_a?(Prism::SelfNode) ? Redefined.here(nesting)&.first : Outline.written(receiver)
        written = nil if written && (scope.held || @hierarchy.held.held?(written))
        modules = written && (written.start_with?("::") ? [written.delete_prefix("::")] : ([""] + nesting.reject { Redefined::MARKS.include?(_1) || _1.include?("|") }).map { _1.empty? ? written : "#{_1}::#{written}" })
        place = @at || node
        definition = Definition.new(path: @path, offset: place.location.start_offset, line: place.location.start_line, owners:,
                                    singleton: nil, names: nil, label: "prepend_features of #{written || "a module"}", settled: false, def: false)
        @found << definition
        @prepends << [definition, modules]
      end

      # The trees a string macro makes (Redefined.macro_sources), each with
      # the class or module whose body calls the macro on itself, where one
      # does: there the string runs on that one alone.
      # @rbs node: Prism::CallNode
      # @rbs text: Prism::Node
      #: (Prism::CallNode, Prism::Node) -> Array[[Prism::Node, String?]]?
      def expansions(node, text)
        macros = @macros
        definition = @def
        return unless macros && definition && @at.nil?

        Redefined.macro_sources(node, text, definition, macros)&.map { |tree, value| [tree, @hierarchy.body_of(value)] }
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> [Symbol, Array[Prism::Node]]
      def sent(node) = Redefined.sent(node)

      # The names a definer may define from the arguments a call passes it:
      # every argument that may be a name, as `attr_accessor` and
      # `undef_method` take each, with the writer `attr_writer` makes of it.
      # A value that is no name (a number, nil, a literal array or hash)
      # defines none, and nil means any name: a splat, forwarded
      # arguments, a value the text does not settle, a string, which
      # `class_eval` and its kin run as code, or a block, which they run.
      # @rbs arguments: Array[Prism::Node]
      # @rbs scope: Scope
      #: (Array[Prism::Node], Scope) -> Array[String | Regexp]?
      def passed_names(arguments, scope)
        found = [] #: Array[String | Regexp]
        arguments.each do |argument|
          case argument
          when Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode,
               Prism::HashNode, Prism::KeywordHashNode, Prism::LambdaNode, Prism::RegularExpressionNode
            next
          when Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::BlockArgumentNode
            return nil
          end
          written = names(argument, scope) or return nil
          found.concat(written.flat_map { |each| each.is_a?(String) ? [each, "#{each}="] : [each, Regexp.new("#{each.source.delete_suffix("\\z")}=\\z")] })
        end
        found
      end

      # The locals of a def that only ever hold literal names: each write of
      # the local in the def, its blocks included, is a symbol (a string may
      # be code that `class_eval` runs),
      # or a condition whose arms are. A local any other node writes (a
      # parameter, a multiple or operator write, a rescue, a match) binds
      # nothing, and a read counts only where no code may set it before.
      # @rbs node: Prism::DefNode
      #: (Prism::DefNode) -> Hash[Symbol, Array[String]]
      def literal_locals(node)
        bound = {} #: Hash[Symbol, Array[String]]
        unsettled = Set.new #: Set[Symbol]
        nodes = [node.parameters, node.body].compact #: Array[Prism::Node]
        nodes.each do |each|
          case each
          when Prism::DefNode then next
          when Prism::LocalVariableWriteNode
            values = Redefined.literal_values(each.value)
            values ? (bound[each.name] = (bound[each.name] || []) | values) : unsettled << each.name
          when Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
               Prism::LocalVariableAndWriteNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode,
               Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
            unsettled << each.name
          when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
            name = each.name
            unsettled << name if name
          end
          nodes.concat(each.compact_child_nodes)
        end
        bound.reject { unsettled.include?(_1) }
      end

      # The scope of a def's body. A class method's self is the class or a
      # subclass that calls it, and `def Box.x` is Box's. An instance
      # method's self is an object in a class whose instances are no
      # modules, and any module where `extend` or a subclass of Module may
      # make it one.
      # @rbs node: Prism::DefNode
      # @rbs scope: Scope
      # @rbs owners: Array[String]?
      #: (Prism::DefNode, Scope, Array[String]?) -> Scope
      def inside(node, scope, owners)
        body = scope.with(singleton: false, settled: false, bound: literal_locals(node))
        if node.receiver || scope.singleton
          classes = owners && @hierarchy.descendants(owners)
          body.with(instance: false, own: classes || [Redefined::ANY])
        elsif scope.space == "object"
          body.with(instance: true, own: nil)
        elsif scope.space == "extended"
          # A module's instance method runs with self a class that extends
          # the module, where the texts say which.
          extenders = @hierarchy.extenders(Redefined.here(scope.nesting))
          body.with(instance: false, own: extenders ? @hierarchy.descendants(extenders) : [Redefined::ANY])
        else
          body.with(instance: false, own: [Redefined::ANY])
        end
      end

      # Through Redefined.forwarded, which PlainShadows reads too.
      # @rbs node: Prism::DefNode
      #: (Prism::DefNode) -> [Symbol, Symbol?, Symbol?]?
      def forwarded(node) = Redefined.forwarded(node)
      
      # @rbs arguments: Array[Prism::Node]
      #: (Array[Prism::Node]) -> bool
      def passed_on?(arguments) = Redefined.passed_on?(@forwarding, arguments)
      
      # The literals that are never a module: a definer called on one is
      # the object's own method, which it does not have.
      LITERALS = [
        Prism::ArrayNode, Prism::HashNode, Prism::StringNode, Prism::InterpolatedStringNode,
        Prism::SymbolNode, Prism::InterpolatedSymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode,
        Prism::ImaginaryNode, Prism::RangeNode, Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode,
        Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::LambdaNode
      ].freeze #: Array[singleton(Prism::Node)]

      # The locals of a def that only ever hold a literal: each write of the
      # local in the def, its blocks included, is one. A local any other node
      # writes (a parameter, a multiple or operator write, a rescue, a
      # match), or a def that may write locals by name (binding, eval),
      # holds none.
      # @rbs node: Prism::DefNode
      #: (Prism::DefNode) -> Hash[Symbol, Array[Prism::Location]]
      def objects(node)
        held = {} #: Hash[Symbol, Array[Prism::Location]]
        other = Set.new #: Set[Symbol]
        nodes = [node.parameters, node.body].compact #: Array[Prism::Node]
        nodes.each do |each|
          case each
          when Prism::DefNode then next
          when Prism::LocalVariableWriteNode
            value = each.value
            LITERALS.any? { value.is_a?(_1) } || made?(value) ? (held[each.name] ||= []) << value.location : other << each.name
          when Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
               Prism::LocalVariableAndWriteNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode,
               Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
            other << each.name
          when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
            name = each.name
            other << name if name
          end
          nodes.concat(each.compact_child_nodes)
        end
        held.except(*other.to_a)
      end

      # Whether the value is a plain new object of a class of Ruby's.
      # @rbs value: Prism::Node
      #: (Prism::Node) -> bool
      def made?(value)
        return false unless value.is_a?(Prism::CallNode) && value.name == :new && value.block.nil?

        name = Outline.written(value.receiver)&.delete_prefix("::") if value.receiver
        !name.nil? && @hierarchy.makes_plain?(name)
      end

      # The nodes that run code: a call, explicit or implicit (an operator
      # write, a `when` or a pattern's `===`, a rescue's match, a range's
      # `<=>`, a hash key's `eql?`, a command string), a super, a yield, a
      # block or a lambda (whose binding a callee can keep), and a
      # `defined?`. Any of them may reach an evaluator or a binding with the
      # locals of the def it runs in: a method object, a method that a
      # define_method or an alias made from one anywhere in the program, a
      # binding kept from an earlier call. Only literals and reads run none.
      RUNNERS = [
        Prism::CallNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode, Prism::BlockNode, Prism::LambdaNode,
        Prism::CaseNode, Prism::CaseMatchNode, Prism::MatchPredicateNode, Prism::MatchRequiredNode, Prism::RescueNode,
        Prism::RescueModifierNode, Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::DefinedNode,
        Prism::PreExecutionNode, Prism::PostExecutionNode, Prism::FlipFlopNode, Prism::GlobalVariableWriteNode,
        Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode
      ].freeze #: Array[singleton(Prism::Node)]
      # The nodes that run code again: a later statement of the loop's may
      # run before a read on the next turn.
      LOOPS = [Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::RetryNode, Prism::RedoNode].freeze #: Array[singleton(Prism::Node)]
      # The values a range's ends or a hash's keys can be without a call.
      PLAIN = [Prism::IntegerNode, Prism::NilNode, Prism::SymbolNode, Prism::StringNode].freeze #: Array[singleton(Prism::Node)]

      # The arguments that hand a callee no text and no object: an evaluator
      # refuses them, and a binding they return is dropped where nothing
      # reads the statement's value.
      QUIET = [Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode].freeze #: Array[singleton(Prism::Node)]

      # What may set a local of the code under roots before a read of it.
      # body's statements order the reads.
      # @rbs roots: Array[Prism::Node]
      # @rbs body: Prism::Node?
      #: (Array[Prism::Node], Prism::Node?) -> Guard
      def guard_of(roots, body)
        top = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
        found = [] #: Array[Prism::Node]
        quiet = Set.new #: Set[Integer]
        loops = false
        nodes = roots.dup
        nodes.each do |each|
          next if each.is_a?(Prism::DefNode)

          if each.is_a?(Prism::StatementsNode)
            # A statement whose value nothing reads, called with symbols and
            # numbers alone, gets no string to evaluate and keeps no binding.
            each.body[0...-1]&.each { |statement| quiet << statement.object_id if quiet?(statement) }
          end
          loops = true if LOOPS.any? { each.is_a?(_1) }
          found << each if runs?(each) && !quiet.include?(each.object_id)
          nodes.concat(each.compact_child_nodes)
        end
        Guard.new(exposures: found, statements: top.map { [_1.location.start_offset, _1.location.end_offset] }, loops:)
      end

      # Whether a node is a call with no block whose arguments are all
      # symbols, numbers, nil, true, or false.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def quiet?(node)
        return false unless node.is_a?(Prism::CallNode) && node.block.nil?

        (node.arguments&.arguments || []).all? { |argument| QUIET.any? { argument.is_a?(_1) } }
      end

      # Whether a node runs code.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def runs?(node)
        case node
        when Prism::RangeNode then ![node.left, node.right].compact.all? { |end_| PLAIN.any? { end_.is_a?(_1) } }
        when Prism::HashNode, Prism::KeywordHashNode
          node.elements.any? { |element| !element.is_a?(Prism::AssocNode) || PLAIN.none? { element.key.is_a?(_1) } }
        else
          RUNNERS.any? { node.is_a?(_1) } || node.class.name.to_s.end_with?("OperatorWriteNode")
        end
      end

      # Whether a read of a local comes before every node that may set it:
      # none is outside the call the walk is at, or before the read in it,
      # and no loop may run one again.
      # @rbs read: Prism::Node
      # @rbs guard: Guard
      #: (Prism::Node, Guard) -> bool
      def unexposed?(read, guard)
        return false if guard.loops || @hierarchy.traces_locals?

        call = @call
        statements = guard.statements
        line = statement(read, statements)
        # What runs inside the value of the local's one write ends before
        # the local holds the value.
        made = read.is_a?(Prism::LocalVariableReadNode) ? @objects[read.name] : nil
        made = made&.one? ? made.first : nil
        guard.exposures.all? do |each|
          next true if made && each.location.start_offset >= made.start_offset && each.location.end_offset <= made.end_offset && read.location.start_offset > made.end_offset
          # The receiver and the arguments are read before the call runs.
          next true if call && each.equal?(call)
          # A statement of the body runs after the ones before it.
          next true if line && (later = statement(each, statements)) && later > line
          next false unless call

          inside = each.location.start_offset >= call.location.start_offset && each.location.end_offset <= call.location.end_offset
          inside && each.location.start_offset >= read.location.end_offset
        end
      end

      # Which statement of a body a node is in, by its place.
      # @rbs node: Prism::Node
      # @rbs statements: Array[[Integer, Integer]]
      #: (Prism::Node, Array[[Integer, Integer]]) -> Integer?
      def statement(node, statements)
        offset = node.location.start_offset
        statements.index { |first, last| offset >= first && offset < last }
      end

      # What a call yields to its block, element by element, where its
      # receiver is a literal table: a node, or the nodes of a row. Nil for
      # any other call.
      # @rbs receiver: Prism::Node?
      # @rbs name: Symbol
      #: (Prism::Node?, Symbol) -> Array[Prism::Node | Array[Prism::Node]]?
      def rows_of(receiver, name)
        # `DAYS.keys.each` gives what `DAYS.each_key` does.
        if receiver.is_a?(Prism::CallNode) && receiver.name == :keys && receiver.arguments.nil? && receiver.block.nil?
          keys = table_of(receiver.receiver) if Redefined::EACH.include?(name)
          return keys.is_a?(Prism::HashNode) ? keyed(keys)&.map(&:first) : nil
        end

        table = table_of(receiver)
        case table
        when Prism::ArrayNode then table.elements.map { |each| each.is_a?(Prism::ArrayNode) ? each.elements : each } if Redefined::EACH.include?(name)
        when Prism::HashNode
          rows = keyed(table)
          Redefined::KEYS.include?(name) ? rows&.map(&:first) : (rows if Redefined::PAIRS.include?(name))
        end
      end

      # The keys and values that a literal hash writes, nil where it takes
      # some from another.
      # @rbs table: Prism::HashNode
      #: (Prism::HashNode) -> Array[[Prism::Node, Prism::Node]]?
      def keyed(table)
        pairs = table.elements.map { |each| [each.key, each.value] if each.is_a?(Prism::AssocNode) } #: Array[[Prism::Node, Prism::Node]?]
        pairs.compact if pairs.all?
      end

      # The literal table a receiver holds: a literal array or hash, or a
      # constant written once to one.
      # @rbs receiver: Prism::Node?
      #: (Prism::Node?) -> (Prism::ArrayNode | Prism::HashNode)?
      def table_of(receiver)
        case receiver
        when Prism::ArrayNode, Prism::HashNode then receiver
        when Prism::ConstantReadNode then @tables[receiver.name]
        when Prism::CallNode
          receiver.name == :freeze && !receiver.arguments ? table_of(receiver.receiver) : nil
        end
      end

      # What the block's parameters can hold, for each element of the
      # table that is a literal or an array of literals. A parameter whose
      # column holds anything else holds any name.
      # @rbs block: Prism::BlockNode
      # @rbs rows: Array[Prism::Node | Array[Prism::Node]]
      # @rbs with_index: bool -- whether a number comes behind each row
      #: (Prism::BlockNode, Array[Prism::Node | Array[Prism::Node]], ?with_index: bool) -> Hash[Symbol, Array[String]]
      def bind(block, rows, with_index: false)
        params = block.parameters
        params = params.parameters if params.is_a?(Prism::BlockParametersNode)
        return {} unless params.is_a?(Prism::ParametersNode) && params.optionals.empty? && !params.rest && params.posts.empty?

        first = params.requireds.first
        literal = ->(node) { node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil } #: ^(Prism::Node?) -> String?
        bound = {} #: Hash[Symbol, Array[String]]
        targets = [] #: Array[Prism::Node]
        case first
        when Prism::RequiredParameterNode
          # Several parameters take a row apart, as `|key, value|` does.
          targets = params.requireds if params.requireds.size > 1 && !with_index
          strings = rows.map { |row| row.is_a?(Array) ? nil : literal.(row) }
          bound[first.name] = strings.compact if strings.all?
        when Prism::MultiTargetNode
          return bound unless first.rest.nil? && first.rights.empty?

          targets = first.lefts
        end
        if !targets.empty? && rows.all?(Array)
          targets.each_with_index do |target, index|
            next unless target.is_a?(Prism::RequiredParameterNode)

            cells = rows.map { |row| row.is_a?(Array) ? row[index] : nil } #: Array[Prism::Node?]
            # A short row gives nil, which names no method.
            written = cells.compact.map { literal.(_1) }
            bound[target.name] = written.compact if written.all?
          end
        end
        # A parameter the block writes again holds whatever it is given.
        nodes = [block] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode,
               Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
            bound.delete(node.name)
          end
        end
        bound
      end

      # The nesting entry of the class that a call makes with a block, or nil
      # where it makes none.
      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      #: (Prism::CallNode, Scope) -> String?
      def made_from(node, scope)
        called = "#{node.receiver&.slice&.delete_prefix("::")}.#{node.name}"
        return mixed_entry(node, scope) if %w[Struct.new Data.define].include?(called)
        return unless called == "Class.new"

        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        given.empty? ? mixed_entry(node, scope) : entry(owners_of(given.first, scope))
      end

      # The nesting entry of a class that a call makes from nothing. No
      # constant names it, but the methods of a module that its block mixes
      # in run on its objects, where its defs answer first. So the defs count
      # as the module's own where each mixer of the block is a statement of
      # it that includes constants, and as any class's otherwise.
      # @rbs node: Prism::CallNode
      # @rbs scope: Scope
      #: (Prism::CallNode, Scope) -> String
      def mixed_entry(node, scope)
        block = node.block
        body = block.body if block.is_a?(Prism::BlockNode)
        nodes = [body].compact #: Array[Prism::Node]
        mixers = [] #: Array[Prism::CallNode]
        nodes.each do |each|
          mixers << each if each.is_a?(Prism::CallNode) && Outline::MIXERS.include?(each.name)
          nodes.concat(each.compact_child_nodes)
        end
        return Redefined::MADE if mixers.empty?

        statements = body.is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
        owners = mixers.flat_map do |mixer|
          given = mixer.arguments&.arguments || [] #: Array[Prism::Node]
          named = mixer.name == :include && mixer.receiver.nil? && statements.include?(mixer)
          given.map { |each| owners_of(each, scope) if named && (each.is_a?(Prism::ConstantReadNode) || each.is_a?(Prism::ConstantPathNode)) }
        end
        owners.empty? || owners.any?(&:nil?) ? Redefined::ANY : entry(owners.compact.flatten.uniq)
      end

      # @rbs receiver: Prism::Node?
      # @rbs scope: Scope
      #: (Prism::Node?, Scope) -> Array[String]?
      def owners_of(receiver, scope)
        nesting = scope.nesting
        if receiver.nil? || receiver.is_a?(Prism::SelfNode)
          own = scope.own or return Redefined.here(nesting)
          return own == [Redefined::ANY] ? nil : own
        end
        # `self.class` in an instance method of a class is the class or a
        # subclass; anywhere else it is the class of what self may be.
        if receiver.is_a?(Prism::CallNode) && receiver.name == :class && !receiver.arguments && (receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode))
          classes = Redefined.here(nesting)
          return scope.instance && classes ? @hierarchy.descendants(classes) : nil
        end

        # A local that only ever holds a literal, or a new object of a plain
        # class of Ruby's, holds no module, and no object of the app's own
        # classes.
        return @hierarchy.on_objects if receiver.is_a?(Prism::LocalVariableReadNode) && @objects.key?(receiver.name) && unexposed?(receiver, @guard)

        # A receiver the text does not name may hold any class: a hook's
        # argument, a local, a parameter, or what a call returns.
        name = Outline.written(receiver) or return nil
        # A constant some text writes with `=` may hold any class, as
        # `Target = flag ? Box : Crate` does.
        return nil if @assigned.include?(name.split("::").last.to_s.to_sym) || @hierarchy.held.held?(name)
        # Ruby finds a constant through what the class around it inherits and
        # mixes in too, and one of the top through Object: after
        # `class Sub < Base`, `Sub::Inner` names Base::Inner.
        others = @hierarchy.ending(name)
        return [name.delete_prefix("::"), *others] if name.start_with?("::")
        # The scopes around it may have other names than the text gives.
        return nil if scope.held

        ([""] + nesting.reject { Redefined::MARKS.include?(_1) || _1.include?("|") }).map { _1.empty? ? name : "#{_1}::#{name}" } | others
      end

      # The owners and the side a body or a string runs on. instance_eval
      # and instance_exec run on the receiver's singleton class for a def,
      # and on the receiver itself for a call of define_method, so either
      # side. A body on `X.singleton_class` runs on X's singleton class.
      # @rbs called: Symbol
      # @rbs receiver: Prism::Node?
      # @rbs scope: Scope
      #: (Symbol, Prism::Node?, Scope) -> [Array[String]?, bool?]
      def body_owners(called, receiver, scope)
        if receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class && !receiver.arguments && receiver.receiver
          owners = owners_of(receiver.receiver, scope)
          return [owners, Redefined.side(owners, true)]
        end
        [owners_of(receiver, scope), %i[instance_eval instance_exec].include?(called) ? nil : false]
      end

      # Whether a statement of the module's body makes it a concern.
      # @rbs node: Prism::ModuleNode
      #: (Prism::ModuleNode) -> bool
      def concern?(node)
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.any? do |each|
          each.is_a?(Prism::CallNode) && each.name == :extend && each.receiver.nil? &&
            (each.arguments&.arguments || []).map { Outline.written(_1)&.delete_prefix("::") } == ["ActiveSupport::Concern"]
        end
      end

      # The nesting entry for a block that runs on the owners: any, none,
      # or each that a constant may name.
      # @rbs owners: Array[String]?
      #: (Array[String]?) -> String
      def entry(owners)
        return Redefined::ANY if owners.nil?

        owners.empty? ? Redefined::NONE : owners.join("|")
      end

      # @rbs node: Prism::Node
      # @rbs scope: Scope
      # @rbs owners: Array[String]?
      # @rbs singleton: bool?
      # @rbs names: Array[String | Regexp]?
      # @rbs label: String
      #: (Prism::Node, Scope, Array[String]?, bool?, Array[String | Regexp]?, String) -> void
      def add(node, scope, owners, singleton, names, label)
        return if owners&.empty?

        place = @at || node
        @found << Definition.new(path: @path, offset: place.location.start_offset, line: place.location.start_line, owners:, singleton: Redefined.side(owners, singleton),
                                 names:, label:, settled: scope.settled, def: false)
      end

      # Where a reason says the node is: the string's own call for a node
      # of a string the texts run.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> String
      def place(node) = "#{@path}:#{(@at || node).location.start_line}"
    end
  end
end

# Both read this file's module, so they come after it.
require_relative "names/computed_names"
require_relative "names/elsewhere"
# PlainShadows reads DEFINERS at load, so it comes after it, whichever of
# these files is asked for first.
require_relative "names/given_names"
require_relative "names/own_loads"
require_relative "plain_shadows"
require_relative "specs"
