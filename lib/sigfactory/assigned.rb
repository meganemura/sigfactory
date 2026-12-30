# frozen_string_literal: true
# rbs_inline: enabled

require_relative "literal"
require "prism"
require "set"
require_relative "facts"
require_relative "receivers"
require_relative "names/ruby_calls"
require_relative "closed_world"
require_relative "names/computed_names"
require_relative "names/folds"
require_relative "names/given_names"
require_relative "loaders"
require_relative "outline"
require_relative "trees"

module Sigfactory
  # Decides, for each instance variable that a class of the app writes in
  # its methods, whether every read of it in the app's code is reached
  # only after a write. Such a variable needs no nil in its type; any
  # other keeps nil, since a read can find it unset.
  #
  # A read is settled when one of these holds for the def that holds it:
  # a write comes before it on every path of the def; the def is an
  # dispatched action with no Ruby caller and each host has a filter that
  # writes the variable on every path that goes on to the action; the def
  # is private or protected and the class calls it only where the
  # variable is written; or initialize writes the variable. A callback
  # that renders, redirects, or raises stops the chain, so its path does
  # not reach the action. Rails resolves only: and except: to action
  # names, so the facts give each callback's actions, in the order the
  # chain runs them.
  #
  # Anything the text does not settle counts as a read before a write:
  # a read in a module, in the class body, in a public method that is no
  # action, in a method that a symbol names (a callback, helper_method,
  # send), or in a callback that is a block or has another condition.
  #
  # It is pure: the app's Ruby texts and the facts' controllers in, a
  # verdict for each variable out. It knows Prism and the facts, and
  # nothing of Steep or files.
  module Assigned
    # A variable that a class writes, and when its reads are not all
    # settled, the first one that is not and why.
    Variable = Data.define(
      :owner, #: String
      :name, #: String
      :path, #: String?
      :line, #: Integer?
      :reason #: String?
    )

    class Variable
      #: () -> bool
      def settled? = reason.nil?
    end

    # The calls that end a path of the def they are in.
    ENDS = %i[raise fail].to_set.freeze #: Set[Symbol]

    # The calls that end a before_action's path to the action: the chain
    # stops once the controller has performed or raised.
    HALTS = (ENDS | %i[render redirect_to redirect_back redirect_back_or_to head]).freeze #: Set[Symbol]

    # What the booted app says of the libraries that run its code: the class
    # each load hook ran its blocks on, whether its Psych loads YAML with no
    # class but its own plain ones, whether code outside the texts may call
    # them, as it may a plain project's, the source of each template that
    # sigfactory reads no Ruby of, the app's files with code that the texts
    # leave out, by path, whose calls are callers like the texts' own, and
    # what the calls of its libraries pass to the methods that GivenNames
    # asks about.
    Library = Data.define(
      :hooks, #: Hash[String, String]
      :safe_yaml, #: bool
      :plain, #: bool
      :unread, #: Array[String]
      :others, #: Hash[String, String]
      :callers #: Hash[String, Array[Array[String?]?]]
    )

    UNREAD = Library.new(hooks: {}, safe_yaml: false, plain: true, unread: Array.new.freeze, others: Hash.new.freeze, callers: Hash.new.freeze) #: Library

    # @rbs facts: Facts
    # @rbs lock: String?
    # @rbs unread: Array[String]
    # @rbs others: Hash[String, String]
    #: (Facts, String?, Array[String], ?Hash[String, String]) -> Library
    def self.library(facts, lock, unread, others = {})
      Library.new(hooks: facts.load_hooks.filter_map { |hook| (base = hook.base) && [hook.name, base] }.to_h, safe_yaml: safe_yaml?(facts.ruby, lock), plain: facts.read_from == "text", unread:, others:, callers: facts.library_calls)
    end

    # The texts of the files the check leaves out that can run in the app, or
    # in a task or a script that loads it. A test runs in neither, and a
    # template with no Ruby read of it is no Ruby text.
    # @rbs others: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def self.run(others)
      others.reject { |path, _| path.start_with?("test/", "spec/") || path.end_with?(".erb", ".haml", ".slim") }
    end

    # Whether YAML.load is a safe load in the app: Psych 4 made it one. Ruby
    # 3.1 and later come with it, and the lock can name an older one. With
    # no lock, nothing says which Psych the app loads.
    #: (String?, String?) -> bool
    def self.safe_yaml?(ruby, lock)
      return false unless ruby && lock && (ruby.split(".").first(2).map(&:to_i) <=> [3, 1]) != -1

      lock.scan(/^    psych \((\d+)/).flatten.all? { _1.to_i >= 4 }
    end

    # @rbs files: Hash[String, String]
    # @rbs controllers: Array[Facts::Controller]
    # @rbs plain: bool
    # @rbs models: Array[String]
    # @rbs templates: Array[Facts::Template]
    # @rbs library: Library
    # @rbs sends: Hash[String, Hash[Integer, Array[String]]]
    #: (Hash[String, String], Array[Facts::Controller], ?plain: bool, ?models: Array[String], ?templates: Array[Facts::Template], ?library: Library, ?sends: Hash[String, Hash[Integer, Array[String]]], ?openings: Hash[String, String]?) -> Array[Variable]
    def self.variables(files, controllers, plain: false, models: [], templates: [], library: UNREAD, sends: {}, openings: nil)
      code = Code.new(files, templates, library:, sends:)
      openings&.merge!(code.openings)
      code.classes.keys.sort.flat_map do |owner|
        code.written(owner).sort.map { |name| Verdict.new(code, controllers, owner, name).variable(plain, models.to_set) }
      end
    end

    # The variables that initialize writes before any read, for every object
    # that `new` makes, by owner and name, each with the places that write
    # one of its name in the class, its subclasses, or a module: whether one
    # of them writes a nil is the caller's to say. An object that a loader
    # or `allocate` makes is left out of the question here, and settled?
    # never leaves it out: a type has to hold for that object too, but a
    # finding that speaks of it alone tells a person nothing. A class that
    # the texts allocate by name is not here, nor a variable whose name a
    # call may write or remove. writers holds the variables that a writer
    # such as `attr_writer` makes sets, by owner and name.
    # @rbs files: Hash[String, String]
    # @rbs writers: Array[[String, String]]
    # @rbs models: Array[String]
    # @rbs templates: Array[Facts::Template]
    # @rbs library: Library
    #: (Hash[String, String], ?writers: Array[[String, String]], ?models: Array[String], ?templates: Array[Facts::Template], ?library: Library) -> Hash[[String, String], Array[[String, Integer]]]
    def self.built(files, writers: [], models: [], templates: [], library: UNREAD)
      texts = files.values + run(library.others).values
      return {} if texts.any? { _1.include?("remove_instance_variable") }

      code = Code.new(files, templates, library:)
      records = models.to_set
      loose = Hash.new { |hash, name| hash[name] = [] } #: Hash[Symbol, Array[[String, Integer]]]
      files.each { |path, text| outside_classes(Trees.of(text).value) { |name, line| loose[name] << [path, line] } }
      found = {} #: Hash[[String, String], Array[[String, Integer]]]
      code.classes.each_key do |owner|
        code.written(owner).each do |name|
          next unless Verdict.new(code, [], owner, name, in_sight: true).built?(records)

          by_name = /instance_variable_set\b[^\n]*#{name}\b/
          next if texts.any? { by_name.match?(_1) } || run(library.others).each_value.any? { _1.match?(/#{name}\s*(?:[-+*\/|&]*=(?![=~])|,)/) }

          near = code.family(owner) + code.chain(owner)
          next if writers.any? { |host, set| set == name.to_s && (near.include?(host) || !code.classes.key?(host)) }

          own = code.family(owner).flat_map do |klass|
            code.classes.fetch(klass).defs.each_value.flat_map { |definition| Code.write_nodes(definition.node).select { Code.written_names([_1]) == [name] }.map { [definition.path, _1.location.start_line] } } #: Array[[String, Integer]]
          end
          found[[owner, name.to_s]] = (own + loose.fetch(name, [])).uniq
        end
      end
      found
    end

    # Each write of an instance variable that stands in no class, such as one
    # in a def of a module, which any class may mix in.
    # @rbs node: Prism::Node
    # @rbs in_class: bool
    # @rbs &block: (Symbol, Integer) -> void
    #: (Prism::Node, ?bool) { (Symbol, Integer) -> void } -> void
    def self.outside_classes(node, in_class = false, &block)
      in_class = node.is_a?(Prism::ClassNode) || (in_class && !node.is_a?(Prism::ModuleNode))
      Code.written_names([node]).each { block.call(_1, node.location.start_line) } unless in_class
      node.compact_child_nodes.each { outside_classes(_1, in_class, &block) }
    end

    # A module alone has no one receiver. The booted controller gives
    # both the effective callback chain and the def reached by a symbol.
    # Keep the source of the write so a missing checker answer cannot
    # silently turn another writer into the callback's answer.
    Concern = Data.define(
      :owner, #: String
      :name, #: String
      :source, #: String
      :method_name, #: String
      :path, #: String
      :line, #: Integer
      :reason #: String?
    )

    class Concern
      # Whether a write that the checker typed is the callback's own. The one
      # that comes first has a line of its own; where none does, any write of
      # the method may be the one that ran.
      # @rbs write: Results::Assignment
      #: (Results::Assignment) -> bool
      def wrote?(write)
        write.owner == source && write.path == path && write.within == method_name && (!reason.nil? || write.line == line)
      end
    end

    # @rbs code: Code
    # @rbs controllers: Array[Facts::Controller]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Code, Array[Facts::Controller], Receivers::Hierarchy) -> Array[Concern]
    def self.concerns(code, controllers, hierarchy)
      methods = {} #: Hash[[String, Facts::Place], [String, Def]]
      code.modules.each do |source, body|
        body.defs.each do |name, found|
          place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
          methods[[name.to_s, place]] = [source, found]
        end
      end
      rows = [] #: Array[Concern]
      controllers.each do |controller|
        next if controller.actions.empty?

        owner = controller.name
        family = Receivers.descendants(hierarchy, owner.delete_prefix("::")).map { "::#{_1}" }
        running = controllers.select { _1.name == owner || family.include?(_1.name) }
        controller.callbacks.each do |callback|
          method = callback.method or next
          place = controller.defined[method] or next
          pair = methods[[method, place]] or next
          source, found = pair
          Code.writes(found.node).uniq.each do |name|
            # A direct first write cannot be passed over by an early return.
            body = found.node.body
            first = body.is_a?(Prism::StatementsNode) ? body.body.first : nil
            direct = first.is_a?(Prism::InstanceVariableWriteNode) && first.name == name
            reached = running.all? do |host|
              host.defined[method] == place && first && code.clear_expression?(first, host, name, Set.new) &&
                host.actions.all? { |action| code.before_read?(host, action, method, name) }
            end
            reason = unless direct && reached
                       "a read of #{name} can come before #{source}##{method} writes it, so sigfactory leaves it untyped"
                     end
            rows << Concern.new(owner:, name: name.to_s, source:, method_name: method, path: found.path,
              line: first ? first.location.start_line : place.line, reason:)
          end
        end
      end
      rows.uniq
    end

    # A def of a class body: its node, file, and visibility.
    Def = Data.define(
      :node, #: Prism::DefNode
      :path, #: String
      :visibility #: Symbol
    )

    # What a class body says, merged over the bodies that reopen it.
    class Body
      attr_reader :defs #: Hash[Symbol, Def]
      attr_reader :named #: Set[Symbol]
      attr_reader :run #: Set[Symbol]
      attr_reader :asked #: Set[Symbol]
      attr_reader :loose #: Array[[String, Prism::InstanceVariableReadNode]]
      attr_accessor :superclass #: String?

      #: () -> void
      def initialize
        @defs = {}
        @named = Set.new
        @run = Set.new
        @asked = Set.new
        @loose = []
        @superclass = nil
      end
    end

    # The classes the texts define, by absolute name, and the variables
    # that modules read.
    class Code
      # The calls in a class body that name what runs before an action, and
      # the ones that name what runs after the callbacks or what no longer runs.
      BEFORE = %i[before_action append_before_action prepend_before_action].to_set.freeze #: Set[Symbol]
      AFTERWARDS = %i[after_action append_after_action prepend_after_action skip_before_action skip_after_action skip_around_action
                      helper_method].to_set.freeze #: Set[Symbol]

      # Calls through an unknown name can reach allocate. Keep their
      # locations for a caller asking why a constructor was insufficient.
      attr_reader :openings #: Hash[String, String]

      attr_reader :classes #: Hash[String, Body]
      attr_reader :modules #: Hash[String, Body]
      attr_reader :module_reads #: Set[Symbol]

      # @rbs @written: Hash[String, Set[Symbol]]
      # @rbs @defined: Set[Symbol]
      # @rbs @allocations: Set[String?]
      # @rbs @readers: Hash[String?, Set[Symbol]]
      # @rbs @fetched: Set[Symbol]
      # @rbs @fetches_any: bool
      # @rbs @files: Hash[String, String]
      # @rbs @definitions: Array[Redefined::Definition]?
      # @rbs @definitions_apart: Array[Redefined::Definition]?
      # @rbs @apart: Hash[String, String]
      # @rbs @action_calls: Set[Symbol]
      # @rbs @any_action: bool
      # @rbs @loud: bool
      # @rbs @loaders: Loaders
      # @rbs @asked: Set[Prism::Node]
      # @rbs @opened: Set[String]
      # @rbs @hooked: Set[String]
      # @rbs @library: Library
      # @rbs @given: GivenNames
      # @rbs @at: String
      # @rbs @sends: Hash[String, Hash[Integer, Array[String]]]
      # @rbs @timed: Hash[Prism::Node, Symbol]
      # @rbs @runs_hooks: bool
      # @rbs @changes_array: bool
      # @rbs @reopened: Set[String]
      # @rbs @followed: Set[String]
      # @rbs @values: Hash[String?, Array[Prism::Node?]]
      # @rbs @receives: bool
      # @rbs @foreign: Set[Symbol]
      # @rbs @replaced: Set[Symbol]?
      # @rbs @mixes: Hash[String, Array[Prism::Node]]
      # @rbs @kernel_covered: bool
      # @rbs @objects_listed: bool
      # @rbs @published: ^(String) -> bool

      # @rbs files: Hash[String, String]
      # @rbs templates: Array[Facts::Template]
      # @rbs library: Library
      # @rbs replaced: Set[Symbol]?
      # @rbs sends: Hash[String, Hash[Integer, Array[String]]]
      #: (Hash[String, String], ?Array[Facts::Template], ?library: Library, ?replaced: Set[Symbol]?, ?sends: Hash[String, Hash[Integer, Array[String]]]) -> void
      def initialize(files, templates = [], library: UNREAD, replaced: nil, sends: {})
        @library = library
        @sends = sends
        @at = ""
        @replaced = replaced
        @classes = {}
        @modules = {}
        @module_reads = Set.new
        @allocations = Set.new
        @readers = {}
        @fetched = Set.new
        @fetches_any = false
        @action_calls = Set.new
        @any_action = false
        @openings = {}
        @loud = false
        asked = Set.new #: Set[Prism::Node]
        @asked = asked.compare_by_identity
        templates.each do |template|
          next unless (source = template.code)

          parsed = Trees.parse(source)
          @any_action ||= !parsed.success?
          action_calls(parsed.value)
        end
        @opened = Set.new
        @hooked = Set.new
        @runs_hooks = @changes_array = false
        @reopened = Set.new
        @followed = Set.new
        @values = {}
        timed = {} #: Hash[Prism::Node, Symbol]
        @timed = timed.compare_by_identity
        @mixes = {}
        @published = published(files, Assigned.run(library.others))
        trees = [] #: Array[[String, Prism::Node]]
        files.sort.each do |path, text|
          result = Trees.of(text)
          tree = result.value
          trees << [path, tree]
          @loud = true unless result.success?
          visit(tree, [], path, nil)
          action_calls(tree)
          fetches(tree)
          allocations(tree, nil)
        end
        @written = {} #: Hash[String, Set[Symbol]]
        @defined = files.values.flat_map { Code.defined_names(Trees.of(_1).value) }.to_set
        @files = files
        # The modules whose own body defines a hook that runs when they are
        # mixed in, read before any mixin of them is judged.
        trees.each { |_, tree| modules_of(tree, nil) }
        trees.each { |_, tree| surveyed(tree) }
        views = templates.filter_map { |template| (source = template.code) && [template.path, Trees.parse(source).value] } #: Array[[String, Prism::Node]]
        rendered = views.map(&:last)
        others = @library.others.transform_values { Trees.of(_1) }.partition { |path, result| result.success? && !path.end_with?(".erb", ".haml", ".slim") }.map(&:to_h)
        read = others.fetch(0).values.map(&:value) #: Array[Prism::Node]
        unread = @library.unread + others.fetch(1).keys.map { @library.others.fetch(_1) }
        @loud = true if unread.any? { _1.match?(UNREAD_BUILDS) } || Assigned.run(@library.others).any? { |path, text| path.end_with?(".yml", ".yaml") && text.match?(Loaders::TAG) }
        own, beside = trees.partition { |path, _| GivenNames.own?(path) }
        @given = GivenNames.new(own.map(&:last) + rendered, unread, read + beside.map(&:last), @library.callers)
        @receives = (trees.map(&:last) + rendered + read).any? { Code.receives?(_1) }
        @foreign = read.flat_map { Code.defined_names(_1) }.to_set
        # A file the check leaves out, or a template, can change a class or
        # build an object of it as directly as a checked one. A test runs in no
        # app.
        apart = Assigned.run(@library.others).keys.filter_map { |path| (result = others.fetch(0)[path]) && [path, result.value] } + views #: Array[[String, Prism::Node]]
        @apart = apart.first(apart.size - views.size).to_h { |path, _| [path, @library.others.fetch(path)] } #: Hash[String, String]
        apart.each do |_, tree|
          surveyed(tree)
          allocations(tree, nil)
        end
        @loaders = Loaders.new((trees + apart).map { |_, tree| Loaders.owned(tree) }.reduce(Set.new, :|))
        named = @defined + @foreign
        computed = ComputedNames.new(ComputedNames.callables(@values, named), named)
        (trees + apart).each do |path, tree|
          @at = path
          computed.places(tree).each { @loud = true }
          opens(tree, TOP)
        end
        all = (trees + apart).map(&:last)
        @kernel_covered = all.any? { covers_kernel?(_1, nil) }
        @objects_listed = [*files.values, *Assigned.run(@library.others).values].any? { LISTS_OBJECTS.match?(_1) }
      end

      # Ruby's ways to find an object that nothing names.
      LISTS_OBJECTS = /\b(?:each_object|_id2ref|reachable_objects\w*)\b/ #: Regexp

      # Whether a text asks Ruby for the objects of a class. Code far from
      # the constructor then finds one that it has not filled yet.
      #: () -> bool
      def objects_listed? = @objects_listed

      # The classes and modules that every object of the texts has above it.
      ROOTS = %w[Object Kernel BasicObject].freeze #: Array[String]

      # Ruby's modules with none of Kernel's methods.
      APART_FROM_KERNEL = %w[Comparable Enumerable FileUtils Math].freeze #: Array[String]

      # Whether a call on self with no receiver may run something else than
      # Kernel's method, though no text defines the name: in a class below
      # BasicObject, where Ruby hands it to method_missing, and where a text
      # mixes a module of a library into Object, which stands ahead of Kernel
      # there, as `include Random::Formatter` at the top of a text does with
      # its `rand`.
      #: (String) -> bool
      def kernel_covered?(owner)
        return true if @kernel_covered

        top = chain(owner).last.to_s
        top.delete_prefix("::") == "BasicObject" || !@values.fetch(top.split("::").last.to_s, []).empty?
      end

      # around is the constant of the class or module whose body holds the
      # node, "" for another body with a self of its own, nil at the top.
      #: (Prism::Node, String?) -> bool
      def covers_kernel?(node, around)
        inside = around
        case node
        when Prism::ClassNode, Prism::ModuleNode then inside = node.constant_path.slice.delete_prefix("::")
        when Prism::SingletonClassNode then inside = ""
        when Prism::CallNode
          return true if into_roots?(node, around)

          block = node.block
          if block.is_a?(Prism::BlockNode) && (receiver = node.receiver) && (BODIES_OF_SELF.include?(node.name) || node.name == :on_load)
            return covers_kernel?(receiver, around) || (node.arguments&.arguments || []).any? { covers_kernel?(_1, around) } || block.compact_child_nodes.any? { covers_kernel?(_1, receiver.slice.delete_prefix("::")) }
          end
        end
        node.compact_child_nodes.any? { covers_kernel?(_1, inside) }
      end

      BODIES_OF_SELF = ClosedWorld::BODIES #: Array[Symbol]

      # Whether the call mixes a module that no text gives into one of ROOTS,
      # or into what the text does not name.
      #: (Prism::CallNode, String?) -> bool
      def into_roots?(node, around)
        given = node.arguments&.arguments || []
        name = node.name
        if ComputedNames::BY_NAME.include?(name)
          first, *given = given
          return false unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          # Bytes that are no text name no mixin.
          return false unless first.unescaped.valid_encoding?

          name = first.unescaped.to_sym
        end
        receiver = node.receiver
        # `Helper.append_features(Object)` changes its argument.
        return given.any? { ROOTS.include?(_1.slice.delete_prefix("::")) } if ClosedWorld::MIXES_INTO.include?(name)
        return false unless %i[include prepend].include?(name) && !given.empty? && !given.all? { apart_from_kernel?(_1) }

        case receiver
        when nil, Prism::SelfNode then around.nil? || ROOTS.include?(around)
        else ROOTS.include?(receiver.slice.delete_prefix("::"))
        end
      end

      # Whether a module holds no method of Kernel's name but those that the
      # texts define: one of the texts, whose own mixins are such, or one of
      # APART_FROM_KERNEL.
      #: (Prism::Node, ?Set[String]) -> bool
      def apart_from_kernel?(node, seen = Set.new)
        return false unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

        written = node.slice.delete_prefix("::")
        return true if APART_FROM_KERNEL.include?(written)

        short = written.split("::").last.to_s
        return true if seen.include?(short)

        seen << short
        mixes = @mixes[short]
        !mixes.nil? && mixes.all? { apart_from_kernel?(_1, seen) }
      end

      # Whether a call of the name with no receiver ends the path. raise and
      # fail end it, and render and the redirects end a before_action's,
      # only as the library defines them: a definition of the name anywhere in
      # the app's texts, by any way ClosedWorld reads, may be the one the
      # call reaches, and it may return. A caller that read the files the
      # check leaves out too says which of the names one may replace
      # (Workspace#replaced_halts).
      #: (Symbol, bool) -> bool
      def ends?(name, halts)
        return false unless (halts ? HALTS : ENDS).include?(name)

        replaced = @replaced
        replaced ? !replaced.include?(name) : !may_define?(name)
      end

      # Whether a text of the app defines a method of the name anywhere, or
      # defines one under a name the text does not spell.
      #: (Symbol) -> bool
      def defines?(name) = @defined.include?(name) || @defined.include?(UNKNOWN) || @replaced&.include?(name) == true

      # Whether any definition of the texts, on any owner, by any way
      # ClosedWorld reads (a def, an alias, a definer, a send of one, a
      # string of code), may give a method the name. With in_sight, one whose
      # name the text does not say counts for none, such as the code of a
      # template that ERB runs.
      #: (Symbol, ?in_sight: bool) -> bool
      def may_define?(name, in_sight: false)
        return true if in_sight ? @defined.include?(name) : defines?(name)

        definitions = (@definitions ||= Redefined.definitions(@files))
        in_sight ? definitions.any? { ClosedWorld.gives?(_1, name.to_s) } : ClosedWorld.may_define?(@files, name.to_s, definitions:)
      end

      # Whether nothing but the defs written in the bodies of the class, of the
      # classes above it, and of the ones below it gives an object of these a
      # method of the name: no alias, macro, or `define_method` does, and no
      # module that the texts write has one, since any of these classes may
      # mix it in or have it prepended. A def that a second one replaces
      # counts as one that is not read. A definition on another class is no
      # doubt. A file that the check leaves out, as one under lib/ or an
      # initializer, is asked the same, and no def of it is read. A name that
      # Enumerable or Comparable gives may run `each` or `<=>` in a class
      # below, which reads the object.
      #: (String, Symbol) -> bool
      def defs_alone?(owner, name)
        return false if [Enumerable, Comparable].any? { _1.method_defined?(name) }

        related = family(owner).flat_map { chain(_1) }.to_set
        apart = (@definitions_apart ||= Redefined.definitions(@apart))
        given = ((@definitions ||= Redefined.definitions(@files)) + apart).select { !_1.singleton && ClosedWorld.gives?(_1, name.to_s) }
        near = given.reject do |one|
          one.owners&.all? { |each| @classes.key?("::#{each.delete_prefix("::")}") && !related.include?("::#{each.delete_prefix("::")}") }
        end
        (near & apart).empty? && near.all?(&:def) && near.size == related.count { @classes[_1]&.defs&.key?(name) }
      end

      # What defined_names gives for a method defined under a name the text
      # does not spell, which may be any name.
      UNKNOWN = :"(a name the text does not spell)" #: Symbol

      # The calls that define a method under the name of their first
      # argument, and the attribute macros, each of whose arguments names
      # a reader, or a writer (`name=`).
      DEFINERS = %i[define_method define_singleton_method alias_method].freeze #: Array[Symbol]
      READERS = %i[attr attr_reader attr_accessor].freeze #: Array[Symbol]
      WRITERS = %i[attr_writer attr_accessor].freeze #: Array[Symbol]

      # The names a text defines a method under: a def, wherever it is
      # written, an alias, define_method or alias_method with a symbol or a
      # string, and the readers and writers attr and its kin make. A name
      # any of them takes that is not a literal gives UNKNOWN.
      #: (Prism::Node) -> Array[Symbol]
      def self.defined_names(node)
        found = [] #: Array[Symbol]
        pending = [node] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          case child
          when Prism::DefNode then found << child.name
          when Prism::AliasMethodNode then found << (literal_name(child.new_name) || UNKNOWN)
          when Prism::CallNode
            arguments = child.arguments&.arguments || []
            found << (literal_name(arguments.first) || UNKNOWN) if DEFINERS.include?(child.name) && arguments.any?
            if READERS.include?(child.name) || WRITERS.include?(child.name)
              arguments.each do |argument|
                name = literal_name(argument)
                next found << UNKNOWN unless name

                found << name if READERS.include?(child.name)
                found << :"#{name}=" if WRITERS.include?(child.name)
              end
            end
          end
          pending.concat(child.compact_child_nodes)
        end
        found
      end

      # The name a symbol or a string spells, nil for any other node.
      #: (Prism::Node?) -> Symbol?
      def self.literal_name(node)
        Literal.symbol(node.unescaped) if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
      end

      # Whether some text can fetch the variable's value without a read
      # that the flow sees: `instance_variable_get` with its name, with a
      # name that is not a literal, or an eval of a string. Such a fetch
      # can hand on the nil of an unset variable, which `@x ||= v` never
      # does.
      #: (Symbol) -> bool
      def fetches?(name) = @fetches_any || @fetched.include?(name)

      # Dispatch runs callbacks. A Ruby send of the same name does not,
      # even through a local, an alias, or a method object. There is no
      # receiver type at this stage, so an ambiguous receiver counts too.
      #: (String) -> bool
      def bypasses_callbacks?(action)
        @loud || @any_action || @action_calls.include?(action.to_sym)
      end

      # Rails exposes the Ruby send primitive as send_action.
      ACTION_SENDS = (ClosedWorld::SENDS + ClosedWorld::TRIES + [:send_action]).freeze #: Array[Symbol]

      # A send of another dispatcher can reach a name in a later
      # argument. A computed name may reach any action.
      #: (Prism::Node?) -> void
      def indirect_action(node)
        name = Code.literal_name(node)
        if !name || BY_NAME.include?(name) || ClosedWorld::STRING_EVALS.include?(name) || %i[send_action alias_method to_proc].include?(name)
          @any_action = true
        else
          @action_calls << name
        end
      end

      #: (Prism::Node) -> void
      def action_calls(tree)
        return if @any_action

        pending = [tree] #: Array[Prism::Node]
        while (node = pending.pop)
          pending.concat(node.compact_child_nodes)
          case node
          when Prism::AliasMethodNode then indirect_action(node.old_name)
          when Prism::BlockArgumentNode then indirect_action(node.expression)
          when Prism::CallNode
            @action_calls << node.name
            args = node.arguments&.arguments || []
            if (ACTION_SENDS.include?(node.name) && !args.empty?) || (ClosedWorld::METHOD_OBJECTS.include?(node.name) && ClosedWorld.method_object?(args))
              indirect_action(args.first)
            elsif node.name == :alias_method
              indirect_action(args[1])
            elsif node.name == :to_proc
              indirect_action(node.receiver)
            elsif ClosedWorld::STRING_EVALS.include?(node.name) && !args.empty?
              @any_action = true
            end
          end
        end
      end

      # The facts already omit skipped callbacks. A conditional earlier
      # callback may still read the variable, even if it need not run.
      #: (Facts::Controller, String, String, Symbol) -> bool
      def before_read?(host, action, method, name)
        return false if bypasses_callbacks?(action)

        host.callbacks.each do |callback|
          next if (only = callback.only) && !only.include?(action)
          next if callback.except.include?(action)

          called = callback.method or return false
          return !callback.conditional if called == method

          return false if callback.conditional || !clear_before?(host, called, name, Set.new)
        end
        false
      end

      # A helper reached by a callback runs before the action too.
      # Follow the controller's actual method lookup, including overrides.
      #: (Facts::Controller, String, Symbol, Set[String]) -> bool
      def clear_before?(host, called, name, seen)
        return true unless seen.add?(called)

        place = host.defined[called] or return false
        found = (@classes.values + @modules.values).filter_map { _1.defs[called.to_sym] }.find do |entry|
          entry.path == place.path && entry.node.location.start_line == place.line
        end
        found or return false
        clear_expression?(found.node, host, name, seen)
      end

      #: (Prism::Node, Facts::Controller, Symbol, Set[String]) -> bool
      def clear_expression?(node, host, name, seen)
        case node
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableAndWriteNode
          return false if node.name == name
        when Prism::CallNode
          if !node.receiver || node.receiver.is_a?(Prism::SelfNode)
            return false if %i[send __send__ public_send instance_variable_get].include?(node.name)
            if host.defined.key?(node.name.to_s)
              return false unless clear_before?(host, node.name.to_s, name, seen)
            end
          end
        when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode
          return false
        end
        node.compact_child_nodes.all? { clear_expression?(_1, host, name, seen) }
      end

      # The variables the class writes in its instance methods.
      #: (String) -> Set[Symbol]
      def written(owner)
        found = @written[owner]
        return found if found

        names = Set.new #: Set[Symbol]
        @classes.fetch(owner).defs.each_value { |written| Code.writes(written.node).each { names << _1 } }
        @written[owner] = names
      end

      # Whether initialize can be the one way an instance of the class
      # comes to be, so a write in it holds for every reader. That is shown
      # only where the texts name none of the ways Ruby builds or fills an
      # object behind initialize, listed here, and every other program
      # settles nothing through initialize. Some ways reach any class: a
      # loader that allocates (Psych, YAML, Marshal, Oj, Ox, and the hooks
      # they call), a string eval, and a call by a name the text does not
      # spell. Others reach the classes they are on: a mixin of a module the
      # texts do not give whole, a prepend, a block eval or a definition by
      # call, and a loader hook the class defines. Blocking the bad ways one
      # at a time did not converge, so this lists the quiet shapes. Callers
      # outside the texts are taken to build the classes with new: the same
      # closed world the other verdicts take.
      #: (String) -> bool
      def built_by_new?(owner)
        return false if @loud

        chain(owner).none? { @opened.include?(_1) } && family(owner).none? { @opened.include?(_1) }
      end

      # The names that mark a program loud wherever the text spells them,
      # as a call, a symbol, or a string.
      LOUD = %i[remove_instance_variable eval binding bind bind_call].to_set.freeze #: Set[Symbol]

      # The calls that reach a method by a name given as an argument.
      BY_NAME = ComputedNames::BY_NAME #: Set[Symbol]

      # The calls that run a block or a string with a class as self, or
      # define, remove, or rename a method of it.
      REOPENS = %i[
        instance_eval instance_exec class_eval class_exec module_eval module_exec
        define_method define_singleton_method remove_method undef_method alias_method
      ].to_set.freeze #: Set[Symbol]

      # Every call that can change how a class builds its objects.
      CHANGES = (REOPENS + ClosedWorld::MIXERS).freeze #: Set[Symbol]

      # The same calls in a template that no one parsed, where a word may be
      # text: a call on a receiver, and of a call by a name, one whose name is
      # no literal.
      UNREAD_BUILDS = /[.:]allocate\b|\b(?:#{Regexp.union([*Loaders::REVIVERS, *Loaders::YAMLS].sort)})\.\w|\.(?:#{Regexp.union([*LOUD, *Loaders::WORDS, *CHANGES].map(&:to_s).sort)})(?![\w?!])|\.(?:#{Regexp.union([*ComputedNames::BY_NAME, *ComputedNames::ENUMERATORS].map(&:to_s).sort)})(?:\(\s*|[ \t]+)(?:[\w@*&]|:?"[^"]*#\{)/ #: Regexp

      # Modules of Ruby's own that define no initialize and no hook.
      PLAIN_MIXINS = %w[Comparable Enumerable].to_set.freeze #: Set[String]

      # The classes outside the texts whose objects only `new` builds, or a
      # copy of one that `new` built, which keeps its variables. Ruby's other
      # classes have calls of their own that build an object of the class
      # they are called on and never run initialize, such as Time.at, Hash[],
      # and Date.today, and a library's class may have such a call too. Of
      # Rails, these are the classes an app inherits from, as read in 8.1: no
      # line of its gems but one of Action Cable's test case allocates one.
      PLAIN_BASES = %w[
        Object BasicObject Struct SimpleDelegator
        Exception ArgumentError EOFError EncodingError FiberError FloatDomainError FrozenError IOError IndexError Interrupt KeyError LoadError LocalJumpError
        NameError NoMatchingPatternError NoMatchingPatternKeyError NoMemoryError NoMethodError NotImplementedError RangeError RegexpError RuntimeError ScriptError
        SecurityError SignalException StandardError StopIteration SyntaxError SystemExit SystemStackError ThreadError TypeError UncaughtThrowError ZeroDivisionError
        ActionCable::Channel::Base ActionCable::Connection::Base ActionController::API ActionController::Base ActionController::Metal ActionMailbox::Base ActionMailer::Base
        ActiveJob::Base ActiveModel::EachValidator ActiveModel::Type::Value ActiveModel::Validator ActiveStorage::Analyzer ActiveStorage::Previewer
        ActiveSupport::CurrentAttributes ActiveSupport::LogSubscriber ActiveSupport::Subscriber
      ].to_set.freeze #: Set[String]

      # What self and the locals are where a node stands. A class body gives
      # its class as host; a module body gives the module's last name as mod,
      # since its own mixins and definitions by call decide whether it is
      # plain; anything else, a def, a block, or the top of a text, gives
      # neither, and a reopening there may be on any class.
      # meta says that self is the singleton class of a class or a module of
      # the texts, and inst that it is an instance of a class of the texts,
      # as in the body of its instance method, where a send by a name the
      # text does not spell reaches no class method such as allocate.
      # top says that the node stands at the top of a text, in no body.
      # method is the def around, with the last name of the class whose body
      # holds it. locals has the block parameters whose value a library
      # decides: a class by its name, or nil for an object that is no class.
      Around = Data.define(
        :host, #: String?
        :mod, #: String?
        :meta, #: bool
        :inst, #: bool
        :top, #: bool
        :method, #: [Prism::DefNode, String]?
        :locals #: Hash[Symbol, String?]
      )

      NO_LOCALS = Hash.new.freeze #: Hash[Symbol, String?]
      NOWHERE = Around.new(host: nil, mod: nil, meta: false, inst: false, top: false, method: nil, locals: NO_LOCALS) #: Around
      TOP = NOWHERE.with(top: true) #: Around

      #: (Prism::Node, Around) -> void
      def opens(node, at)
        @loud = true if @loaders.builds?(node)
        case node
        when Prism::ClassNode
          at = NOWHERE.with(host: absolute(node.constant_path.slice, (host = at.host) ? [host] : []))
        when Prism::ModuleNode
          at = NOWHERE.with(mod: node.constant_path.slice.split("::").last)
        when Prism::SingletonClassNode
          at = NOWHERE.with(meta: node.expression.is_a?(Prism::SelfNode) && !(at.host || at.mod).nil?)
        when Prism::BlockNode, Prism::LambdaNode
          at = at.with(host: nil, mod: nil, meta: false, inst: false, top: false, locals: at.locals.reject { |name, _| GivenNames.bindings(node, name).positive? || name == :it })
        when Prism::DefNode
          host = at.host
          @opened << host if host && Loaders::HOOKS.include?(node.name)
          at = NOWHERE.with(inst: !host.nil? && node.receiver.nil? && !of_classes?(host), method: (host ? [node, host.split("::").last.to_s] : nil))
        when Prism::AliasMethodNode
          names = [node.new_name, node.old_name]
          touch(nil, at) unless names.all? { _1.is_a?(Prism::SymbolNode) && !BUILDERS.include?(_1.unescaped) }
        when Prism::SymbolNode, Prism::StringNode
          @loud = true if LOUD.include?(Literal.symbol(node.unescaped))
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          @loud = true if node.name == :Class && names_class?(node) && !@asked.include?(node)
        when Prism::WhenNode then node.conditions.each { asked(_1) }
        when Prism::InNode then asked(node.pattern)
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
          assigned(node.name.to_s, node.value)
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          assigned(node.target.name.to_s, node.value)
        when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          assigned(node.name.to_s, nil)
        when Prism::BlockArgumentNode
          name = Code.literal_name(node.expression)
          @loud = true if name && CHANGES.include?(name)
        when Prism::CallNode
          called(node, at)
          return [node.receiver, node.arguments].compact.each { opens(_1, at) } if ran(node, at)
        end
        node.compact_child_nodes.each { opens(_1, at) }
      end

      # The calls that ask which class a value is of, and hand no class on.
      ASKS = %i[is_a? kind_of? instance_of? === == != equal?].to_set.freeze #: Set[Symbol]

      # Whether self in an instance method of the class may be a class: every
      # class is an Object too, and one derived from Module is a module.
      #: (String) -> bool
      def of_classes?(host)
        above = @classes[host]&.superclass
        %w[Object BasicObject Module Class].include?(host.split("::").last) || (!above.nil? && %w[Module Class].include?(above.split("::").last))
      end

      # Class is read here only to be asked about, or to build a class where
      # subclass reads it. Anywhere else, as in `Maker = Class` or
      # `Class.send(:new, Box)`, it may derive a class the text does not show.
      #: (Prism::Node?) -> void
      def asked(node)
        @asked << node if node && names_class?(node)
      end

      # Whether an expression may name Ruby's own Class.
      #: (Prism::Node?) -> bool
      def names_class?(node)
        case node
        when Prism::ConstantReadNode then node.name == :Class
        when Prism::ConstantPathNode then node.name == :Class && (node.parent.nil? || node.parent&.slice&.delete_prefix("::") == "Object")
        else false
        end
      end

      # The ways a call can build an object behind initialize, or change how
      # a class builds one.
      #: (Prism::CallNode, Around) -> void
      def called(node, at)
        args = node.arguments&.arguments || []
        [node.receiver, *args].each { asked(_1) } if ASKS.include?(node.name)
        asked(node.receiver) if node.name == :new
        if Loaders.load?(node)
          @loud = true unless @library.safe_yaml
        elsif LOUD.include?(node.name) && !binds_text?(node, args)
          @loud = true
        end
        if BY_NAME.include?(node.name) then sent(node, node.name, args, at)
        elsif CHANGES.include?(node.name) then changed(node, node.name, args, at)
        elsif node.name == :new && (block = node.block) && (block.is_a?(Prism::BlockArgumentNode) || Code.shapes?(block)) then derived(node, block)
        elsif node.name == :const_set then assigned(Code.literal_name(args.first)&.to_s, args[1])
        elsif node.name == :to_proc || Folds::NAMES.include?(node.name)
          given = node.name == :to_proc ? [node.receiver] : Folds.names(args, node.block)
          name = given.filter_map { Code.literal_name(_1) }.find { CHANGES.include?(_1) }
          @loud = true if name
        end
      end

      # Whether a bind takes a string, as the address in Puma's
      # `bind "tcp://0.0.0.0:3000"`. A method bound to a string runs on that
      # string, and builds nothing.
      #: (Prism::CallNode, Array[Prism::Node]) -> bool
      def binds_text?(node, args)
        node.name == :bind && node.block.nil? && args.size == 1 && (args.first.is_a?(Prism::StringNode) || args.first.is_a?(Prism::InterpolatedStringNode))
      end

      # A call by a name given as an argument. A name the text spells is the
      # call it makes; so is each name a parameter can hold, where every
      # caller spells one. Any other name may be allocate, or a change of a
      # class, unless the receiver is an object that is no class. With no
      # argument there is no name: `try { }` runs its block, `request.method`
      # is another method, and Ruby raises on the rest.
      #: (Prism::CallNode, Symbol, Array[Prism::Node], Around) -> void
      def sent(node, through, args, at)
        return if args.empty?

        first, *rest = args
        names = (name = Code.literal_name(first)) ? [name] : given(first, at)
        if names
          names.each do |each|
            if ClosedWorld::METHOD_OBJECTS.include?(through)
              # The arguments come later, where the method object is called.
              # One of them is the class that these change.
              if ClosedWorld::MIXES_INTO.include?(each) then @loud = true
              elsif CHANGES.include?(each) then touch(node.receiver, at)
              end
            elsif BY_NAME.include?(each) then sent(node, each, rest, at)
            elsif CHANGES.include?(each) then changed(node, each, rest, at)
            end
          end
        elsif !(object?(node.receiver, at) && (bare?(node, through, args) || Code.affixed?(first))) && !Code.affixed?(first, REACHES) && !(bare?(node, through, args) && duration?(node))
          @openings["#{@at}:#{node.location.start_line}"] = "a call by a computed name may reach allocate and skip initialize"
          @loud = true
        end
      end

      # The names a parameter of the def around can hold, nil where the
      # texts do not show each caller. SettledSends has them for the methods
      # of an object, by the place of the read, and GivenNames for a class's. Code outside a plain project calls
      # its methods too.
      #: (Prism::Node?, Around) -> Array[Symbol]?
      def given(node, at)
        return nil if !node.is_a?(Prism::LocalVariableReadNode) || @library.plain

        settled = @sends.dig(@at, node.location.start_offset)
        return settled.map(&:to_sym) if settled
        return nil unless (method = at.method)

        written, owner = method
        @given.of(written, owner, node.name)
      end

      # Whether a receiver is an object that is no class.
      #: (Prism::Node?, Around) -> bool
      def object?(receiver, at)
        case receiver
        when nil, Prism::SelfNode then at.inst
        when Prism::LocalVariableReadNode then at.locals.key?(receiver.name) && at.locals[receiver.name].nil?
        else false
        end
      end

      # Whether a call by a name passes nothing on: no method of an object
      # that is no class empties it with no argument.
      #: (Prism::CallNode, Symbol, Array[Prism::Node]) -> bool
      def bare?(node, through, args)
        args.size == 1 && !args.first.is_a?(Prism::SplatNode) && node.block.nil? && !ClosedWorld::METHOD_OBJECTS.include?(through)
      end

      # The methods of any object that, given an argument, can empty it, run
      # code on it, or make a call by another name.
      FILLS = (%i[remove_instance_variable instance_variable_set instance_eval instance_exec define_singleton_method extend singleton_method send_action] + BY_NAME.to_a).map(&:to_s).freeze #: Array[String]

      # Those, and the methods of a class that build an object or change how
      # one is built: every name a call by a computed name is held back for.
      REACHES = (FILLS + (LOUD + CHANGES + GivenNames::LOOKUPS + %i[allocate new const_set]).map(&:to_s)).uniq.freeze #: Array[String]

      # Whether a computed name keeps a text around it that none of the names
      # has, as in `send("#{key}=", value)`.
      #: (Prism::Node?, ?Array[String]) -> bool
      def self.affixed?(node, names = FILLS)
        return false unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

        head, tail = [node.parts.first, node.parts.last].map { _1.is_a?(Prism::StringNode) ? _1.unescaped : "" }
        names.none? { _1.start_with?(head.to_s) && _1.end_with?(tail.to_s) }
      end

      # Whether what a send with no argument gives can only be a number or a
      # duration: `length.public_send(unit).ago`. allocate would give an
      # object with no `ago`, and Ruby would raise before anything reads it.
      # Active Support defines the four names on nothing else, and no text
      # may define one, or answer it through method_missing. The error holds
      # the object, so no text may ask an error, or anything, for a receiver.
      #: (Prism::CallNode) -> bool
      def duration?(node)
        name = @timed[node] or return false
        return false if @receives || @library.unread.any? { _1.match?(/\breceiver\b/) }

        [name, :method_missing].none? { may_define?(_1) || @foreign.include?(_1) }
      end

      # Whether a text calls or names `receiver`, or walks every object: the
      # two ways to reach an object that only an error holds.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def self.receives?(node)
        name = case node
               when Prism::CallNode then node.name.to_s
               when Prism::SymbolNode, Prism::StringNode then node.unescaped
               end
        %w[receiver each_object].include?(name) || node.compact_child_nodes.any? { receives?(_1) }
      end

      # A call that runs a block or a string with a class as self, defines,
      # removes, or renames a method of it, or mixes a module into it.
      #: (Prism::CallNode, Symbol, Array[Prism::Node], Around) -> void
      def changed(node, name, args, at)
        return mixed(node, name, args, at) if ClosedWorld::MIXERS.include?(name)

        # A literal string is read as the code it is, run where the text
        # gives no host; any other string is code the text does not give.
        # A block is given, but the defs in it are not the ones the verdict
        # reads, so the receiver is opened, except for an object that
        # instance_eval or instance_exec runs on, which is built already.
        args.each do |arg|
          if arg.is_a?(Prism::StringNode)
            code = Trees.parse(arg.unescaped)
            code.success? && !Code.allocates?(code.value) ? opens(code.value, NOWHERE) : @loud = true
          elsif %i[instance_eval class_eval module_eval].include?(name) && arg.equal?(args.first)
            @openings["#{@at}:#{node.location.start_line}"] = "the code that `#{name}` runs can change how an object is built"
            @loud = true
          end
        end
        @loud = true if node.block.nil? && args.empty? && %i[instance_eval class_eval module_eval].include?(name)
        return if %i[instance_eval instance_exec].include?(name) || builds_nothing?(name, args) || answers?(node, name, args)

        if node.receiver.nil? && !at.host && !at.mod
          @openings["#{@at}:#{node.location.start_line}"] ||= "`#{name}` may change a class whose name is unknown"
        end
        touch(node.receiver, at)
      end

      # A module mixed into a class. A module's own mixins are read when the
      # module is mixed in, and extend changes no instance, as a mixin of a
      # singleton class changes none. `Skip.prepend_features(Box)` changes
      # its argument.
      #: (Prism::CallNode, Symbol, Array[Prism::Node], Around) -> void
      def mixed(node, name, args, at)
        if ClosedWorld::MIXES_INTO.include?(name)
          @loud = true if args.empty?
          return args.each { touch(_1, at) }
        end
        return if string_prepend?(node, args) || fresh?(node.receiver)

        on_self = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        # At the top of a text self is Ruby's main, whose include puts the
        # module above every class, behind the initialize of each.
        return if on_self && (at.mod || at.meta || (at.top && name != :prepend))
        return if name == :extend ? on_self && at.host : name == :include && args.all? { plain_mixin?(_1) }

        touch(node.receiver, at)
      end

      # Whether an expression is a class or a module made there with nothing
      # above it, as in `Class.new.include(Helper)`: nothing else holds it.
      #: (Prism::Node?) -> bool
      def fresh?(node)
        node.is_a?(Prism::CallNode) && node.name == :new && node.arguments.nil? && node.block.nil? && ruby_class?(node.receiver)
      end

      # Whether an expression names Ruby's own Class or Module.
      #: (Prism::Node?) -> bool
      def ruby_class?(node)
        return false unless node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && node.parent.nil?)

        %i[Class Module].include?(node.name) && (@classes.keys + @modules.keys).none? { _1.end_with?("::#{node.name}") }
      end

      # A class made by `Class.new(Box)` whose block, or whose name, gives it
      # an initialize of its own runs that in place of Box's.
      #: (Prism::Node) -> void
      def subclass(value)
        return unless value.is_a?(Prism::CallNode) && value.name == :new && (ruby_class?(value.receiver) || names_class?(value.receiver)) && (above = value.arguments&.arguments&.first)

        touch(above, NOWHERE)
      end

      # A new with a block that may give a class an initialize. Class is also
      # what `Box.class` gives, and a value the text does not name may be it.
      #: (Prism::CallNode, Prism::Node) -> void
      def derived(node, block)
        receiver = node.receiver
        subclass(node)
        return if receiver.nil? || receiver.is_a?(Prism::SelfNode) || receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
        return unless block.is_a?(Prism::BlockNode) || (receiver.is_a?(Prism::CallNode) && receiver.name == :class && !receiver.receiver.is_a?(Prism::SelfNode))

        @loud = true
      end

      # A constant the texts give a class by hand, and then open with
      # `class Kid`, holds that class: its initialize may be another class's.
      # Name is nil where the text does not spell it, and value where it does
      # not say which value the constant takes.
      #: (String?, Prism::Node?) -> void
      def assigned(name, value)
        return if name ? !@reopened.include?(name) : @reopened.empty?

        held(value)
      end

      # Opens the class that a value a constant takes may be.
      #: (Prism::Node?) -> void
      def held(value)
        case value
        when Prism::ConstantReadNode, Prism::ConstantPathNode then touch(value, NOWHERE)
        when Prism::CallNode
          return subclass(value) if value.name == :new && ruby_class?(value.receiver)
          return if %w[Struct.new Data.define].include?([value.receiver&.slice&.delete_prefix("::"), value.name].join("."))

          @loud = true
        when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::ArrayNode, Prism::HashNode then return
        else @loud = true
        end
      end

      # Whether a block of a new class may change how its objects are built.
      #: (Prism::Node) -> bool
      def self.shapes?(node)
        case node
        when Prism::DefNode then return true if Loaders::HOOKS.include?(node.name) || node.name == :initialize
        when Prism::CallNode then return true if CHANGES.include?(node.name) || BY_NAME.include?(node.name)
        when Prism::AliasMethodNode then return true
        end
        node.compact_child_nodes.any? { shapes?(_1) }
      end

      # Reads the block of a call that a library, or Ruby, runs in a known
      # way: what self is in it, and what it passes. Gives whether it did.
      # Any other block may run anywhere.
      #: (Prism::CallNode, Around) -> bool
      def ran(node, at)
        block = node.block
        return false unless block.is_a?(Prism::BlockNode)

        inside = made(node) || hooked(node, at) || autoloaded(node, block, at) || iterated(node, at) || recorded(node, block, at) or return false
        block.compact_child_nodes.each { opens(_1, inside) }
        true
      end

      # `Module.new { ... }` runs its block with the module as self, which no
      # class holds yet. A mixin of it is judged where it is mixed in, as one
      # the texts do not give whole.
      #: (Prism::CallNode) -> Around?
      def made(node)
        return nil unless node.name == :new && node.arguments.nil? && ruby_class?(node.receiver) && node.receiver&.slice&.end_with?("Module")

        NOWHERE.with(mod: "(a module with no name)")
      end

      # `ActiveSupport.on_load(:active_record) { ... }` runs its block on the
      # one class the booted app ran that name's blocks on. A text that runs
      # load hooks itself may add another. A class of the texts stays
      # unread, since the verdict reads no def of such a block.
      #: (Prism::CallNode, Around) -> Around?
      def hooked(node, at)
        args = node.arguments&.arguments || []
        return nil unless node.name == :on_load && args.size == 1 && (name = Code.literal_name(args.first))
        return nil unless node.receiver.is_a?(Prism::ConstantReadNode) && node.receiver.slice == "ActiveSupport" && !@runs_hooks

        base = @library.hooks[name.to_s] or return nil
        NOWHERE.with(host: "::#{base}") unless @classes.key?("::#{base}")
      end

      # Zeitwerk's `Rails.autoloaders.main.on_load("Name") { |name| ... }`
      # passes the class it loaded under that name.
      #: (Prism::CallNode, Prism::BlockNode, Around) -> Around?
      def autoloaded(node, block, at)
        args = node.arguments&.arguments || []
        return nil unless node.name == :on_load && args.size == 1 && (named = args.first).is_a?(Prism::StringNode)
        return nil unless %w[Rails.autoloaders.main Rails.autoloaders.once].include?(node.receiver&.slice)

        passed = Code.passed(block) or return nil
        at.with(host: nil, mod: nil, meta: false, inst: false, top: false, locals: { passed => named.unescaped })
      end

      ITERATORS = %i[each map each_with_index flat_map filter_map select reject to_h any? all? none? each_with_object sum].to_set.freeze #: Set[Symbol]

      # An array the def writes out runs the block of its each with self as
      # it is, so a block in an instance method keeps its object.
      #: (Prism::CallNode, Around) -> Around?
      def iterated(node, at)
        return nil unless at.inst && ITERATORS.include?(node.name) && !@changes_array

        case (receiver = node.receiver)
        when Prism::ArrayNode then at
        when Prism::LocalVariableReadNode
          at if (method = at.method) && Code.arrays_only?(method.first, receiver.name)
        end
      end

      # The callbacks Active Record and Active Model run with the record.
      CALLBACKS = %w[before after around].product(%w[validation save create update destroy]).map { _1.join("_").to_sym }
                                          .push(:after_commit, :after_rollback, :after_initialize, :after_find, :after_touch,
                                                :after_create_commit, :after_update_commit, :after_destroy_commit, :after_save_commit).to_set.freeze #: Set[Symbol]

      # `after_create { |record| ... }` passes the record, which is an object
      # of a model and no class.
      #: (Prism::CallNode, Prism::BlockNode, Around) -> Around?
      def recorded(node, block, at)
        return nil unless node.receiver.nil? && CALLBACKS.include?(node.name) && !may_define?(node.name)

        passed = Code.passed(block) or return nil
        at.with(host: nil, mod: nil, meta: false, inst: false, top: false, locals: { passed => nil })
      end

      # The name of the one parameter a block takes, `it` where it takes it
      # by that word, nil where the block writes it again or takes another.
      #: (Prism::BlockNode) -> Symbol?
      def self.passed(block)
        case (parameters = block.parameters)
        when Prism::ItParametersNode then :it
        when Prism::BlockParametersNode
          list = parameters.parameters
          first = list&.requireds&.first
          return nil unless first.is_a?(Prism::RequiredParameterNode) && list&.compact_child_nodes&.size == 1

          first.name if GivenNames.bindings(block, first.name) == 1
        end
      end

      # Whether every binding of a local in a tree writes an array out.
      #: (Prism::Node, Symbol) -> bool
      def self.arrays_only?(tree, name)
        written = written_arrays(tree, name)
        written.positive? && written == GivenNames.bindings(tree, name)
      end

      #: (Prism::Node, Symbol) -> Integer
      def self.written_arrays(node, name)
        own = node.is_a?(Prism::LocalVariableWriteNode) && node.name == name && node.value.is_a?(Prism::ArrayNode) ? 1 : 0
        node.compact_child_nodes.sum(own) { written_arrays(_1, name) }
      end

      # What the whole program says that a block or a send is judged by: a
      # load hook it runs, a change of Array or of one array, the time names
      # called on what a send gives, and the classes it opens with no
      # superclass written, which a constant may have held before.
      #: (Prism::Node) -> void
      def surveyed(node)
        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
          (@values[node.name.to_s] ||= []) << node.value
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          (@values[node.target.name.to_s] ||= []) << node.value
        when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          (@values[node.name.to_s] ||= []) << nil
        when Prism::DefNode, Prism::SingletonClassNode
          # `def list.each` gives one array an each of its own.
          on = node.is_a?(Prism::DefNode) ? node.receiver : node.expression
          @changes_array = true unless on.nil? || (node.is_a?(Prism::DefNode) ? !ITERATORS.include?(node.name) : Code.leaves_iterators?(node.body)) || on.is_a?(Prism::SelfNode) || on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)
        when Prism::ClassNode, Prism::ModuleNode
          @reopened << node.constant_path.slice.split("::").last.to_s if node.is_a?(Prism::ClassNode) && node.superclass.nil?
          @changes_array = true if %w[Array Enumerable].include?(node.constant_path.slice.split("::").last)
        when Prism::CallNode
          receiver = node.receiver
          @runs_hooks = true if node.name == :run_load_hooks
          (@values[Code.literal_name(node.arguments&.arguments&.first)&.to_s] ||= []) << node.arguments&.arguments&.[](1) if node.name == :const_set
          @timed[receiver] = node.name if receiver.is_a?(Prism::CallNode) && %i[ago from_now since until].include?(node.name)
          changing = CHANGES.include?(node.name) || BY_NAME.include?(node.name)
          @changes_array = true if (changing && Code.array?(receiver)) || (node.name == :refine && Code.array?(node.arguments&.arguments&.first))
        when Prism::SymbolNode, Prism::StringNode
          @runs_hooks = true if node.unescaped == "run_load_hooks"
        end
        node.compact_child_nodes.each { surveyed(_1) }
      end

      # Whether the body of `class << list` only defines methods, none of them
      # one that runs a block for each element.
      #: (Prism::Node?) -> bool
      def self.leaves_iterators?(body)
        body.nil? || (body.is_a?(Prism::StatementsNode) && body.body.all? { _1.is_a?(Prism::DefNode) && !ITERATORS.include?(_1.name) })
      end

      #: (Prism::Node?) -> bool
      def self.array?(node)
        (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && %i[Array Enumerable].include?(node.name)
      end

      # The receiver of a reopening call names the classes it opens: self
      # in a class body is that class, in a module body it makes the
      # module not plain, a constant names the classes of the texts it may
      # be, `X.singleton_class` is X's, and anything else may be any class.
      #: (Prism::Node?, Around) -> void
      def touch(receiver, at)
        receiver = receiver.receiver if receiver.is_a?(Prism::CallNode) && receiver.name == :singleton_class && receiver.receiver
        case receiver
        when nil, Prism::SelfNode
          if (host = at.host) then @opened << host
          elsif (mod = at.mod) then @hooked << mod
          else @loud = true
          end
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          named(receiver.slice)
          name = receiver.name.to_s
          # A name the texts assign, as `Kid = Class.new(Box)`, may be a class
          # of the texts under another name.
          held_by(name).each { held(_1) } if @followed.add?(name)
        when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode
          name = receiver.is_a?(Prism::ItLocalVariableReadNode) ? :it : receiver.name
          (passed = at.locals[name]) ? named(passed) : @loud = true
        else
          @loud = true
        end
      end

      # The values the texts give a constant of the name, and each one they
      # give a constant whose name they do not spell.
      #: (String) -> Array[Prism::Node?]
      def held_by(name) = @values.fetch(name, []) + @values.fetch(nil, [])

      # Opens the classes of the texts that a written name may be.
      #: (String) -> void
      def named(written)
        written = written.delete_prefix("::")
        @classes.each_key { @opened << _1 if _1 == "::#{written}" || _1.end_with?("::#{written}") }
        @hooked << written.split("::").last.to_s
      end

      # Whether a call is String's own prepend, as in
      # `url.prepend("https://")`: Ruby's prepend of a module refuses a
      # string. An app can define a prepend that takes a module's name, on
      # a class or on Module itself, and hand the module on through super.
      # A delegator's method_missing can do the same. So this holds only
      # where no text may define either, and never on self or a constant,
      # which can be a class.
      #: (Prism::CallNode, Array[Prism::Node]) -> bool
      def string_prepend?(node, args)
        return false unless node.name == :prepend && !args.empty?
        return false unless args.all? { _1.is_a?(Prism::StringNode) || _1.is_a?(Prism::InterpolatedStringNode) }

        case node.receiver
        when nil, Prism::SelfNode, Prism::ConstantReadNode, Prism::ConstantPathNode then false
        else !may_define?(:prepend) && !may_define?(:method_missing)
        end
      end

      # The calls that remove or rename a method by literal names. A
      # define_method stays open: the writes in its block are not a def's.
      BY_LITERAL = %i[remove_method undef_method alias_method].to_set.freeze #: Set[Symbol]

      # The names whose def decides how an object is built.
      BUILDERS = %w[initialize new allocate].to_set.freeze #: Set[String]

      # Whether a removal or renaming by call names only methods that do
      # not build: every name is a literal and none is initialize, new, or
      # allocate.
      #: (Symbol, Array[Prism::Node]) -> bool
      def builds_nothing?(name, args)
        return false unless BY_LITERAL.include?(name)

        !args.empty? && args.all? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && !BUILDERS.include?(_1.unescaped) }
      end

      # Whether a call gives one object a method of its own that has nothing to
      # do with how an object is built, as a stub does: the name is a literal,
      # and the block writes no variable. The object is built by then.
      #: (Prism::CallNode, Symbol, Array[Prism::Node]) -> bool
      def answers?(node, name, args)
        return false unless name == :define_singleton_method && args.size == 1 && (block = node.block).is_a?(Prism::BlockNode)

        given = Code.literal_name(args.first) or return false
        !BUILDERS.include?(given.to_s) && !Loaders::HOOKS.include?(given) && !MIX_HOOKS.include?(given) && Outline.ivar_writes(block).empty?
      end

      # Whether a tree names allocate, which the allocations of the texts
      # read only outside strings.
      #: (Prism::Node) -> bool
      def self.allocates?(node)
        case node
        when Prism::CallNode then return true if node.name == :allocate
        when Prism::SymbolNode, Prism::StringNode then return true if node.unescaped == "allocate"
        end
        node.compact_child_nodes.any? { allocates?(_1) }
      end

      # The hooks Ruby runs when a module is mixed in, and Active Support's
      # blocks that run on the class that includes a concern.
      MIX_HOOKS = %i[included extended prepended append_features prepend_features extend_object].to_set.freeze #: Set[Symbol]

      # Reads each module body of the texts: whether it defines initialize
      # or a hook, and the modules its own body mixes in.
      #: (Prism::Node, String?) -> void
      def modules_of(node, mod)
        case node
        when Prism::ModuleNode
          mod = node.constant_path.slice.split("::").last
          @mixes[mod] ||= []
        when Prism::ClassNode
          mod = nil
        when Prism::DefNode
          @hooked << mod if mod && (node.name == :initialize && node.receiver.nil? || MIX_HOOKS.include?(node.name))
          mod = nil unless node.receiver.nil? && MIX_HOOKS.include?(node.name)
        when Prism::BlockNode, Prism::LambdaNode
          mod = nil
        when Prism::CallNode
          if mod
            @hooked << mod if node.receiver.nil? && node.block && MIX_HOOKS.include?(node.name)
            on_self = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            (@mixes[mod] ||= []).concat(node.arguments&.arguments || []) if on_self && %i[include prepend].include?(node.name)
          end
        end
        node.compact_child_nodes.each { modules_of(_1, mod) }
      end

      # A module the texts give whole, with no initialize and no hook that
      # runs when it is mixed in, whose own mixins are plain too, or one of
      # Ruby's own listed above.
      #: (Prism::Node, ?Set[String]) -> bool
      def plain_mixin?(node, seen = Set.new)
        return false unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

        written = node.slice.delete_prefix("::")
        return true if PLAIN_MIXINS.include?(written)

        short = written.split("::").last.to_s
        return true if seen.include?(short)

        seen << short
        mixes = @mixes[short] or return false
        !@hooked.include?(short) && mixes.all? { plain_mixin?(_1, seen) }
      end

      # Whether the class inherits from one that may build its objects behind
      # initialize: a class the texts do not define and PLAIN_BASES does not
      # hold. A class body with no superclass can open one too: a constant
      # that holds such a class, or a class of Ruby's own.
      #: (String) -> bool
      def foreign_base?(owner)
        top = chain(owner).last.to_s
        return !plain_base?(top) unless @classes.key?(top)
        return true unless @values.fetch(top.split("::").last.to_s, []).all? { made_plain?(_1) }

        name = top.delete_prefix("::")
        !plain_base?(top) && name.match?(/\A[A-Z]\w*\z/) && Object.const_defined?(name, false) && Object.const_source_location(name, false) == []
      end

      #: (String) -> bool
      def plain_base?(written)
        name = written.delete_prefix("::")
        PLAIN_BASES.include?(name) || name.match?(/\AStruct\.new\b/)
      end

      # Whether what a constant is set to is a class made here, from a base
      # that builds its objects with `new` alone.
      #: (Prism::Node?) -> bool
      def made_plain?(value)
        return false unless value.is_a?(Prism::CallNode) && value.name == :new && (value.receiver.is_a?(Prism::ConstantReadNode) || value.receiver.is_a?(Prism::ConstantPathNode))

        base = value.arguments&.arguments&.first
        case value.receiver&.slice&.delete_prefix("::")
        when "Struct" then true
        when "Class" then base.nil? || plain_base?(base.slice)
        else false
        end
      end

      # A call to allocate can hand an instance to a reader without ever
      # entering initialize. A factory inherited from a superclass can
      # allocate any of its descendants. An unresolved receiver stays open.
      #: (String) -> bool
      def bypass?(owner)
        @allocations.any? do |host|
          next true unless host && @classes.key?(host)

          @classes.each_key.any? do |candidate|
            candidate.end_with?(host) && (descends?(owner, candidate) || descends?(candidate, owner))
          end
        end
      end

      #: (Prism::Node, String?) -> void
      def allocations(node, host)
        case node
        when Prism::ClassNode
          host = absolute(node.constant_path.slice, host ? [host] : [])
        when Prism::ModuleNode, Prism::BlockNode, Prism::SingletonClassNode
          host = nil
        when Prism::DefNode
          host = nil unless node.receiver.is_a?(Prism::SelfNode)
        when Prism::SymbolNode, Prism::StringNode
          # A method handle can travel to an unknown caller or bind to a
          # different class. The name alone gives no reliable receiver.
          @allocations << nil if node.unescaped == "allocate"
        when Prism::CallNode
          if node.name == :allocate
            receiver = node.receiver
            if receiver.nil? || receiver.is_a?(Prism::SelfNode)
              @allocations << host
            elsif receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
              @allocations << absolute(receiver.slice, [])
            else
              @allocations << nil
            end
          end
        end
        node.compact_child_nodes.each { allocations(_1, host) }
      end

      # A visibility modifier, conditional or a loop can wrap a reader.
      # A block may run with a different self.
      #: (Prism::Node, String?) -> void
      def readers(node, owner)
        case node
        when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::DefNode then return
        when Prism::BlockNode then owner = nil
        when Prism::CallNode then reader(node, owner)
        end
        node.compact_child_nodes.each { readers(_1, owner) }
      end

      # These calls install methods whose bodies have no Prism read node.
      # A module can supply such a method to more than one class.
      #: (Prism::CallNode, String?) -> void
      def reader(node, owner)
        return unless %i[attr attr_reader attr_accessor].include?(node.name)

        host = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? owner : nil
        names = (@readers[host] ||= Set.new)
        node.arguments&.arguments&.each do |arg|
          case arg
          when Prism::SymbolNode, Prism::StringNode then names << :"@#{arg.unescaped}"
          when Prism::TrueNode, Prism::FalseNode then next
          else names << :*
          end
        end
      end

      #: (String, Symbol) -> bool
      def reader?(owner, name)
        return false if @readers.empty?

        @readers.any? do |host, names|
          (names.include?(name) || names.include?(:*)) &&
            (!host || descends?(owner, host) || descends?(host, owner))
        end
      end

      # The class and every class the texts derive from it.
      #: (String) -> Array[String]
      def family(owner) = @classes.keys.select { descends?(_1, owner) }

      #: (String, String) -> bool
      def descends?(name, owner) = chain(name).include?(owner)

      # Whether a record can be made of the class or a subclass: it is a
      # model the facts name, the texts write it under ActiveRecord::Base,
      # or a model descends from it, as one under a gem's abstract class.
      #: (String, Set[String]) -> bool
      def record?(owner, models)
        chain(owner).any? { |name| models.include?(name.delete_prefix("::")) || name == "::ActiveRecord::Base" } ||
          family(owner).any? { models.include?(_1.delete_prefix("::")) }
      end

      # The class and the classes above it that the texts define, nearest
      # first, up to the first that the texts do not define.
      #: (String, ?Array[String]) -> Array[String]
      def chain(name, names = [])
        return names if names.include?(name)

        names << name
        above = @classes[name]&.superclass
        above ? chain(above, names) : names
      end

      # The def a call on self reaches from the class: its own, or the
      # nearest class above it that the texts define.
      #: (String, Symbol) -> [String, Def]?
      def find(owner, name)
        chain(owner).each do |at|
          found = @classes[at]&.defs&.[](name)
          return [at, found] if found
        end
        nil
      end

      #: (Prism::Node) -> Array[Symbol]
      def self.writes(node) = written_names(write_nodes(node))

      # The nodes in the node that write an instance variable.
      #: (Prism::Node) -> Array[Prism::Node]
      def self.write_nodes(node)
        found = [] #: Array[Prism::Node]
        pending = [node] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          found << child unless written_names([child]).empty?
          pending.concat(child.compact_child_nodes)
        end
        found
      end

      # The instance variable that each of the nodes itself writes.
      #: (Array[Prism::Node]) -> Array[Symbol]
      def self.written_names(nodes)
        nodes.filter_map do |node|
          case node
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
               Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode then node.name
          end
        end
      end

      #: (Prism::Node) -> void
      def fetches(node)
        pending = [node] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          pending.concat(child.compact_child_nodes)
          next unless child.is_a?(Prism::CallNode)

          first = child.arguments&.arguments&.first
          case child.name
          when :instance_variable_get
            case first
            when Prism::SymbolNode, Prism::StringNode then @fetched << Literal.symbol(first.unescaped)
            else @fetches_any = true
            end
          when :eval, :instance_eval, :class_eval, :module_eval
            @fetches_any = true if first
          end
        end
      end

      # Whether the node holds `@name ||= v`.
      #: (Prism::Node, Symbol) -> bool
      def self.replaces?(node, name)
        pending = [node] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          return true if child.is_a?(Prism::InstanceVariableOrWriteNode) && child.name == name
          pending.concat(child.compact_child_nodes)
        end
        false
      end

      #: (Prism::Node) -> Array[Prism::InstanceVariableReadNode]
      def self.reads(node)
        found = [] #: Array[Prism::InstanceVariableReadNode]
        pending = [node] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          found << child if child.is_a?(Prism::InstanceVariableReadNode)
          pending.concat(child.compact_child_nodes)
        end
        found
      end

      private

      # `owner` is the absolute name of the class whose body holds the
      # node; nil in a module, where a def's reads count as reads of no
      # settled place; :singleton where a def is the class's own and reads
      # the class's variables, not an instance's.
      #: (Prism::Node, Array[String], String, (String | :singleton)?) -> void
      def visit(node, nesting, path, owner)
        case node
        when Prism::ClassNode
          inner = [*nesting, absolute(node.constant_path.slice, nesting)]
          name = inner.last.to_s
          body = (@classes[name] ||= Body.new)
          written = node.superclass&.slice
          body.superclass ||= resolve(written, nesting, name) if written
          statements(node.body, inner, path, name, body)
        when Prism::ModuleNode
          inner = [*nesting, absolute(node.constant_path.slice, nesting)]
          node.body&.compact_child_nodes&.each { visit(_1, inner, path, nil) }
        when Prism::SingletonClassNode
          node.body&.compact_child_nodes&.each { visit(_1, nesting, path, :singleton) }
        when Prism::DefNode
          if owner.nil? && node.receiver.nil?
            Code.reads(node).each { @module_reads << _1.name }
            if (source = nesting.last)
              concern = (@modules[source] ||= Body.new)
              concern.defs[node.name] = Def.new(node:, path:, visibility: :public)
            end
          end
        when Prism::CallNode
          reader(node, nil) if owner.nil?
          node.compact_child_nodes.each { visit(_1, nesting, path, owner) }
        else node.compact_child_nodes.each { visit(_1, nesting, path, owner) }
        end
      end

      # Whether a def of a file may be public in spite of a `private` above
      # it. A test runs in no app, so one that sends a computed name counts
      # for the classes of the tests alone.
      #: (Hash[String, String], Hash[String, String]) -> ^(String) -> bool
      def published(files, others)
        return ->(_path) { false } if ClosedWorld.directive(files.merge(others)).nil?

        own = Assigned.run(files)
        all = own.size == files.size || !ClosedWorld.directive(own.merge(others)).nil?
        ->(path) { all || !own.key?(path) }
      end

      # The statements of a class body: its defs with their visibility
      # (public where the app may answer the call that says otherwise),
      # the symbols it names, and the reads outside a def, which run with
      # no write before them that the text shows.
      #: (Prism::Node?, Array[String], String, String, Body) -> void
      def statements(node, nesting, path, owner, body)
        visibility = :public
        list = node.is_a?(Prism::StatementsNode) ? node.body : [] #: Array[Prism::Node]
        list.each do |child|
          if child.is_a?(Prism::DefNode) && child.receiver.nil?
            body.defs[child.name] = Def.new(node: child, path:, visibility:)
            next
          end
          readers(child, owner)
          if child.is_a?(Prism::CallNode) && child.receiver.nil? && %i[private protected public].include?(child.name)
            arguments = child.arguments&.arguments || []
            made = @published.call(path) ? :public : child.name #: Symbol
            visibility = made if arguments.empty?
            arguments.each do |argument|
              case argument
              when Prism::DefNode then body.defs[argument.name] = Def.new(node: argument, path:, visibility: made)
              when Prism::SymbolNode
                name = Literal.symbol(argument.unescaped)
                found = body.defs[name]
                body.defs[name] = found.with(visibility: made) if found
              end
            end
            next
          end
          case child
          when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then visit(child, nesting, path, owner)
          else
            symbols(child).each { body.named << _1 }
            runs(child, body)
            Code.reads(child).each { body.loose << [path, _1] }
          end
        end
      end

      # The symbols of a class body's statement that may have Rails run a
      # method of the name: the callbacks that it lists, and every other one,
      # as in `if: :ready` or in a macro that the text does not explain. An
      # action that `only:` names runs nothing here, and a view's helper comes
      # after the callbacks. The method that names a layout does not: an earlier
      # callback may render.
      # @rbs node: Prism::Node
      # @rbs body: Body
      #: (Prism::Node, Body) -> void
      def runs(node, body)
        call = node.is_a?(Prism::CallNode) && node.receiver.nil? ? node : nil
        return if call && AFTERWARDS.include?(call.name)

        listed = call && BEFORE.include?(call.name) ? (call.arguments&.arguments || []).grep(Prism::SymbolNode) : [] #: Array[Prism::SymbolNode]
        listed.each { body.run << Literal.symbol(_1.unescaped) }
        pending = [node] #: Array[Prism::Node]
        pending.each do |child|
          next if child.is_a?(Prism::AssocNode) && (key = child.key).is_a?(Prism::SymbolNode) && %w[only except].include?(key.unescaped)

          body.asked << Literal.symbol(child.unescaped) if child.is_a?(Prism::SymbolNode) && !listed.include?(child)
          pending.concat(child.compact_child_nodes)
        end
      end

      #: (Prism::Node) -> Array[Symbol]
      def symbols(node)
        found = [] #: Array[Symbol]
        pending = [node] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          found << Literal.symbol(child.unescaped) if child.is_a?(Prism::SymbolNode)
          pending.concat(child.compact_child_nodes)
        end
        found
      end

      #: (String, Array[String]) -> String
      def absolute(written, nesting)
        return written if written.start_with?("::")

        "#{nesting.last}::#{written}"
      end

      # A superclass as written, by the nesting Ruby looks it up through,
      # among the classes the texts define, else from the top.
      #: (String, Array[String], String) -> String
      def resolve(written, nesting, defining)
        return written if written.start_with?("::")

        nesting.reverse.map { "#{_1}::#{written}" }.find { _1 != defining && @classes.key?(_1) } || "::#{written}"
      end
    end

    # The reads of one variable of one class and its subclasses, and
    # whether each is settled.
    class Verdict
      CONSTRUCTION = "a loader or reflection in the program can build or fill the object without initialize" #: String

      # @rbs @code: Code
      # @rbs @controllers: Array[Facts::Controller]
      # @rbs @owner: String
      # @rbs @name: Symbol
      # @rbs @memo: Hash[[String, Symbol, bool], bool]
      # @rbs @calls: Hash[[String, Symbol], Array[bool]]
      # @rbs @in_sight: bool

      # With in_sight, only a text that spells the name gives a method of
      # Kernel's another body. The check asks so, since a finding has to be
      # true, while a type may not be wrong.
      #: (Code, Array[Facts::Controller], String, Symbol, ?in_sight: bool) -> void
      def initialize(code, controllers, owner, name, in_sight: false)
        @code = code
        @in_sight = in_sight
        @controllers = controllers
        @owner = owner
        @name = name
        @memo = {}
        @calls = Hash.new { |hash, at| hash[at] = [] }
      end

      # A plain gem can have callers outside the checked files. Only its
      # constructor can establish a value for all those callers.
      # Active Record builds a record it reads from the database with
      # allocate and init_with, so initialize does not run for that record.
      #: (bool, ?Set[String]) -> Variable
      def variable(plain, models = Set.new)
        constructor = @code.find(@owner, :initialize)&.last unless @code.record?(@owner, models)
        if constructor && Code.writes(constructor.node).include?(@name)
          return verdict(nil, nil, "allocate can bypass initialize") if @code.bypass?(@owner)
          return verdict(nil, nil, "a class it inherits from may build the object without initialize") if @code.foreign_base?(@owner)
          return verdict(nil, nil, CONSTRUCTION) unless @code.built_by_new?(@owner)

          return verdict(nil, nil, "a file lists the objects of a class, so it may read one that initialize has not filled") if @code.objects_listed?
          return verdict(nil, nil, "a subclass can skip the write in initialize") unless passed_down?(constructor)
          return verdict(nil, nil, nil) if writes_first?(constructor)
        end
        return verdict(nil, nil, "a generated reader can run before a write") if @code.reader?(@owner, @name)
        return verdict(nil, nil, "initialize does not settle every read") if plain && !only_replaced?

        family = @code.family(@owner)
        family.each do |klass|
          @code.classes.fetch(klass).loose.each do |path, read|
            return verdict(path, read.location.start_line, "the body of #{klass} reads it outside a method") if read.name == @name
          end
        end
        return verdict(nil, nil, "a module reads it") if @code.module_reads.include?(@name)

        defs = family.flat_map { |klass| @code.classes.fetch(klass).defs.map { |name, found| [klass, name, found] } } #: Array[[String, Symbol, Def]]
        entries = settle(defs)
        first = nil #: [String, Integer, String]?
        defs.each do |klass, name, written|
          Flow.new(self, klass, @name, halts: false).tap { _1.run(written.node.body, entries.fetch([klass, name])) }.unsettled.each do |read|
            row = [written.path, read.start_line, why(klass, name, written)] #: [String, Integer, String]
            first = row if first.nil? || (row <=> first).to_i.negative?
          end
        end
        return verdict(nil, nil, nil) unless first

        verdict(first[0], first[1], first[2])
      end

      # Whether an object that `new` made holds the variable before anything
      # reads it.
      #: (Set[String]) -> bool
      def built?(models)
        return false if @code.record?(@owner, models)

        constructor = @code.find(@owner, :initialize)&.last or return false
        Code.writes(constructor.node).include?(@name) && !@code.bypass?(@owner) && passed_down?(constructor, walked: true) && writes_first?(constructor)
      end

      # A descendant whose own initialize runs instead of this one may never
      # write the variable, yet every method of the class reads it on that
      # object, a generated reader or not. Its initialize stands only where
      # it calls this one through super on every path before anything can
      # read the variable. walked asks of what this one runs only what a read
      # finds there, as writes_first? does, and not whether a generated
      # reader might be called.
      #: (Def, ?walked: bool) -> bool
      def passed_down?(constructor, walked: false)
        others = @code.family(@owner).filter_map { @code.find(_1, :initialize) }.uniq { _1.last }
        others.all? { |at, found| found == constructor || through_super?(at, found, constructor, walked:) }
      end

      # Whether initialize writes the variable on every path, ahead of each
      # read that it can reach.
      #: (Def) -> bool
      def writes_first?(constructor)
        flow = Flow.new(self, @owner, @name, halts: false, inline: Set[constructor.node], at: @code.find(@owner, :initialize)&.first)
        flow.run(constructor.node.parameters, false)
        after = flow.run(constructor.node.body, false)
        flow.unsettled.empty? && !flow.early_return && after == true
      end

      # Whether the def that a call on self reaches from the class writes
      # the variable on every path that returns. With halts, a path that
      # renders or redirects ends too, as a before_action's does.
      #: (String, Symbol, bool) -> bool
      def writes?(klass, name, halts)
        key = [klass, name, halts] #: [String, Symbol, bool]
        return @memo.fetch(key) if @memo.key?(key)

        @memo[key] = false
        found = @code.find(klass, name)
        if halts
          controller = @controllers.find { _1.name == klass } or return false
          place = controller.defined[name.to_s] or return false
          return false unless found && place.path == found.last.path && place.line == found.last.node.location.start_line
        end
        return false unless found

        # A return ends this method but its caller can still read the
        # variable. The paths that reach the last statement are not enough.
        flow = Flow.new(self, klass, @name, halts:)
        @memo[key] = flow.run(found.last.node.body, false) != false && !flow.early_return
      end

      #: (Symbol, bool) -> bool
      def ends?(name, halts) = @code.ends?(name, halts)

      # The def a call on self reaches, by where it is written.
      #: (String, Symbol) -> [String, Symbol]?
      def target(klass, name)
        found = @code.find(klass, name) or return nil
        [found.first, name]
      end

      # A call site of a def, with whether the variable is written there.
      #: ([String, Symbol], bool) -> void
      def called(key, written) = @calls[key] << written

      #: () -> bool
      def reader? = @code.reader?(@owner, @name)

      # Whether a subclass's own initialize settles the variable by running
      # the one that writes it: its super must reach that def directly, and
      # the flow, which counts that super as the write, must see no read
      # first and the variable written at every end.
      #: (String, Def, Def, ?walked: bool) -> bool
      def through_super?(at, found, constructor, walked: false)
        return false unless above(at, :initialize)&.last == constructor

        flow = Flow.new(self, @owner, @name, halts: false, inline: Set[found.node], at:, super_writes: constructor.node, walked:)
        flow.run(found.node.parameters, false)
        after = flow.run(found.node.body, false)
        flow.unsettled.empty? && !flow.early_return && after == true
      end

      # Whether a def of the class's family or ancestors, a module, a
      # generated reader, or a fetch by name may read the variable.
      #: () -> bool
      def read_anywhere?
        return true if reader? || fetched? || module_read?

        (@code.family(@owner) + @code.chain(@owner)).uniq.any? do |klass|
          @code.classes[klass]&.defs&.each_value&.any? { |found| Code.reads(found.node).any? { _1.name == @name } }
        end
      end

      #: () -> bool
      def module_read? = @code.module_reads.include?(@name)

      #: (Symbol) -> bool
      def may_define?(name) = @code.may_define?(name, in_sight: @in_sight)

      #: (String) -> bool
      def kernel_covered?(klass) = @code.kernel_covered?(klass)

      # Whether the question is about an object that `new` made in sight, for
      # a finding and for no type.
      #: () -> bool
      def in_sight? = @in_sight

      # Whether an object of the class may answer a name that nothing defines.
      #: (String) -> bool
      def takes_missing?(klass) = @in_sight ? !reached(klass, :method_missing).empty? : may_define?(:method_missing)

      # Each def a call on self of the name may reach from an object of the
      # class or of a class the texts derive from it.
      #: (String, Symbol) -> Array[[String, Def]]
      def reached(klass, name) = @code.family(klass).filter_map { @code.find(_1, name) }.uniq { _1.last.node }

      # Whether the defs that `reached` gives are all that can answer.
      #: (String, Symbol) -> bool
      def read_whole?(klass, name) = reached(klass, name).any? && @code.defs_alone?(klass, name)

      # The def of the name above the class, where super goes.
      #: (String, Symbol) -> [String, Def]?
      def above(klass, name)
        parent = @code.chain(klass)[1] or return nil
        @code.find(parent, name)
      end

      # The name of the def whose body holds the node, read from the
      # family's defs.
      #: (Prism::Node) -> Symbol?
      def enclosing(node)
        offset = node.location.start_offset
        (@code.family(@owner) + @code.chain(@owner)).uniq.each do |klass|
          @code.classes[klass]&.defs&.each do |name, found|
            location = found.node.location
            return name if location.start_offset <= offset && offset < location.end_offset
          end
        end
        nil
      end

      # Whether some text can fetch the value without a read the flow sees.
      #: () -> bool
      def fetched? = @code.fetches?(@name)

      private

      #: (String?, Integer?, String?) -> Variable
      def verdict(path, line, reason) = Variable.new(owner: @owner, name: @name.to_s, path:, line:, reason:)

      # A plain gem's callers can call any method first, so every def
      # starts with the variable unset. It is settled when no def, no body
      # outside a def, and no module reads it, and only `@x ||= v` takes it:
      # the nil it finds goes nowhere.
      #: () -> bool
      def only_replaced?
        return false if fetched? || @code.module_reads.include?(@name)

        classes = @code.family(@owner) | @code.chain(@owner)
        replaced = classes.any? do |klass|
          @code.classes[klass]&.defs&.each_value&.any? { |found| Code.replaces?(found.node, @name) }
        end
        return false unless replaced

        classes.all? do |klass|
          body = @code.classes[klass] or next true
          body.loose.none? { |_, read| read.name == @name } && body.defs.each_value.all? do |found|
            Flow.new(self, klass, @name, halts: false).tap { _1.run(found.node.body, false) }.unsettled.empty?
          end
        end
      end

      # Whether each def starts with the variable written: an action when
      # every controller that runs it writes it first, a private or
      # protected def when every call of it in the class sits after a
      # write. The calls are read again until nothing changes; each round
      # can only add a def, since a written start never makes a call less
      # written. An action that a def also calls before a write is no longer
      # one, and all is read again without it.
      #: (Array[[String, Symbol, Def]]) -> Hash[[String, Symbol], bool]
      def settle(defs)
        open = defs.to_h { |klass, name, found| [[klass, name], found.visibility == :public && !@code.bypasses_callbacks?(name.to_s) && action?(klass, name, found) && called_late?(name, found) && !first?(name, found)] } #: Hash[[String, Symbol], bool]
        entries = open
        late = Set.new #: Set[[String, Symbol]]
        loop do
          @calls = Hash.new { |hash, at| hash[at] = [] } #: Hash[[String, Symbol], Array[bool]]
          defs.each { |klass, name, found| Flow.new(self, klass, @name, halts: false).run(found.node.body, entries.fetch([klass, name])) }
          calls = @calls
          changed = false
          defs.each do |klass, name, found|
            next if found.visibility == :public || named?(name)

            sites = calls.fetch([klass, name], [])
            now = !sites.empty? && sites.all?
            changed ||= now != entries[[klass, name]]
            entries[[klass, name]] = now
          end
          next if changed

          early = defs.filter_map do |klass, name, _|
            [klass, name] if entries.fetch([klass, name]) && !calls.fetch([klass, name], []).all?
          end #: Array[[String, Symbol]]
          return entries if early.empty?

          late.merge(early)
          entries = open.to_h { |at, written| [at, written && !late.include?(at)] }
        end
      end

      # An action that each controller running it reaches through a
      # before_action that writes the variable. A def no controller runs
      # as an action is not settled.
      #: (String, Symbol, Def) -> bool
      def action?(klass, name, found)
        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        running = @controllers.select { _1.actions.include?(name.to_s) && _1.defined[name.to_s] == place }
        !running.empty? && running.all? { |controller| before?(controller, name.to_s) }
      end

      # Whether Rails may run a public def before the variable is written,
      # as a callback that no writing one comes before, as an around_action,
      # whose place among them the facts do not say, or for a name that a
      # class body gives a macro.
      # @rbs name: Symbol
      # @rbs found: Def
      #: (Symbol, Def) -> bool
      def first?(name, found)
        bodies = @code.family(@owner).map { @code.classes.fetch(_1) }
        return true if bodies.any? { _1.asked.include?(name) }

        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        @controllers.any? do |controller|
          next false unless controller.defined[name.to_s] == place
          next true if controller.arounds.any? { _1.method == name.to_s }

          controller.callbacks.each_with_index.any? do |callback, index|
            callback.method == name.to_s && controller.callbacks.take(index).none? { |before| covers?(before, callback) && writes?(controller.name, before.method.to_s.to_sym, true) }
          end
        end
      end

      # Whether a callback has run in each action that a later one runs in.
      #: (Facts::ActionCallback, Facts::ActionCallback) -> bool
      def covers?(before, after)
        return false if before.method.nil? || before.conditional || !(before.except - after.except).empty?

        only = before.only
        only.nil? || (!after.only.nil? && (after.only.to_a - only).empty?)
      end

      #: (Facts::Controller, String, ?Array[Facts::ActionCallback]) -> bool
      def before?(controller, action, callbacks = controller.callbacks)
        callbacks.any? do |callback|
          method = callback.method
          next false unless method && !callback.conditional
          next false if (only = callback.only) && !only.include?(action)
          next false if callback.except.include?(action)

          writes?(controller.name, method.to_sym, true)
        end
      end

      # Whether a public def runs only after the write in its other lives too:
      # as a before_action, each time after an earlier one that writes the
      # variable, and at no time that the facts do not order (`named`), as by
      # after_action, rescue_from, or helper_method.
      #: (Symbol, Def) -> bool
      def called_late?(name, found)
        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        @controllers.select { _1.defined[name.to_s] == place }.all? do |controller|
          !controller.named.include?(name.to_s) && controller.callbacks.each_with_index.all? do |callback, at|
            callback.method != name.to_s || controller.actions.select { callback.runs?(_1) }.all? { before?(controller, _1, controller.callbacks.take(at)) }
          end
        end
      end

      # Whether something may run the method with no call of it in the text:
      # a symbol names it, or Ruby calls a method of that name itself.
      #: (Symbol) -> bool
      def named?(name) = RubyCalls.may_call?(name) || @code.family(@owner).any? { @code.classes.fetch(_1).named.include?(name) }

      #: (String, Symbol, Def) -> String
      def why(klass, name, found)
        if found.visibility == :public
          return "Rails can run #{klass}##{name} as a callback before a write" if first?(name, found)

          return "#{klass}##{name} reads it before a write" unless @controllers.any? { _1.actions.include?(name.to_s) }

          return "#{klass}##{name} can be called without running its callbacks" if @code.bypasses_callbacks?(name.to_s) && action?(klass, name, found)

          return "#{klass}##{name} is an action that a callback or a macro names too, so it can run before a write" if action?(klass, name, found)

          "#{klass}##{name} is an action that no before_action writes it for"
        elsif named?(name)
          return "Ruby itself may call #{klass}##{name}, private or not, before a write" if RubyCalls.may_call?(name)

          "#{klass}##{name} is named by a symbol, so Rails or a send can run it before a write"
        else
          "#{klass}##{name} is called before a write, or nothing in the class calls it"
        end
      end
    end

    # One walk of a def's body in the order Ruby runs it, with whether the
    # variable is written: true, false, or :gone where the path has ended.
    # A write in a block, a loop, or the right side of `and` and `or` may
    # not run, so it does not count after them; a read in one counts as a
    # read at the place the code is.
    class Flow
      # @rbs!
      #   type state = bool | :gone

      # The nodes, beside the ones that step names, whose every part runs
      # once. Any other, as `one ||= value` or a `for`, may leave a part out.
      RUNS = [
        Prism::ArgumentsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::AssocSplatNode, Prism::SplatNode,
        Prism::ImplicitNode, Prism::RangeNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode,
        Prism::EmbeddedStatementsNode, Prism::EmbeddedVariableNode, Prism::BlockArgumentNode, Prism::LocalVariableWriteNode, Prism::GlobalVariableWriteNode,
        Prism::ClassVariableWriteNode, Prism::ConstantWriteNode
      ].freeze #: Array[singleton(Prism::Node)]

      # Where the variable is read while it may be unset.
      attr_reader :early_return #: bool
      attr_reader :unsettled #: Array[Prism::Location]
      # Each return the flow reached, with whether the variable was written
      # there, and the state at each call whose offset the caller probes.
      attr_reader :returns #: Array[[Prism::ReturnNode, bool]]
      attr_reader :probed #: Hash[Integer, state]

      # @rbs @verdict: Verdict
      # @rbs @klass: String
      # @rbs @name: Symbol
      # @rbs @halts: bool
      # @rbs @probes: Set[Integer]
      # @rbs @inline: Set[Prism::DefNode]?
      # @rbs @at: String
      # @rbs @super_writes: Prism::DefNode?
      # @rbs @walked: bool

      # With inline, the flow follows every call on self that runs while the
      # variable is unset into each def it may reach, and counts that def's
      # reads at the state of the call: the constructor settles the variable
      # only when nothing it runs before the write reads it. `at` is the
      # class whose body holds the def the flow reads, where super starts.
      # super_writes is the def that writes the variable on every path; a
      # super that reaches it from the def the flow reads counts as the write.
      # With walked, that super reads nothing first where the flow through that
      # def finds no read.
      #: (Verdict, String, Symbol, halts: bool, ?probes: Set[Integer], ?inline: Set[Prism::DefNode]?, ?at: String?, ?super_writes: Prism::DefNode?, ?walked: bool) -> void
      def initialize(verdict, klass, name, halts:, probes: Set.new, inline: nil, at: nil, super_writes: nil, walked: false)
        @verdict = verdict
        @walked = walked
        @super_writes = super_writes
        @klass = klass
        @inline = inline
        @at = at || klass
        @name = name
        @halts = halts
        @early_return = false
        @unsettled = []
        @returns = []
        @probes = probes
        @probed = {}
      end

      #: (Prism::Node?, bool) -> state
      def run(node, written) = node ? step(node, written) : written

      private

      #: (state, state) -> state
      def meet(left, right)
        return right if left == :gone
        return left if right == :gone

        left && right
      end

      # The state after a part that may not run: a write there says nothing of
      # what comes next, and neither does a return.
      #: (Prism::Node?, state) -> state
      def maybe(node, state)
        step(node, state)
        state
      end

      #: (Prism::Node?, state) -> state
      def step(node, state)
        return state if state == :gone || node.nil?

        case node
        when Prism::InstanceVariableReadNode
          @unsettled << node.location if node.name == @name && !state
          state
        when Prism::InstanceVariableWriteNode
          after = step(node.value, state)
          after == :gone || node.name != @name ? after : true
        when Prism::InstanceVariableOrWriteNode
          # `@x ||= v` reads an unset @x only to write v over it: the nil
          # goes nowhere, so the read needs no write before it, unless
          # some text can fetch the value in another way.
          @unsettled << node.name_loc if node.name == @name && !state && @verdict.fetched?
          return maybe(node.value, state) if node.name != @name

          step(node.value, state) == :gone ? :gone : true
        when Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableAndWriteNode
          @unsettled << node.name_loc if node.name == @name && !state
          return maybe(node.value, state) if node.name != @name && node.is_a?(Prism::InstanceVariableAndWriteNode)

          after = step(node.value, state)
          after == :gone || node.name != @name ? after : true
        when Prism::MultiWriteNode
          targets = [*node.lefts, node.rest, *node.rights].compact
          # `list[at], @x = pair` runs `list` and `at` before the value.
          after = step(node.value, targets.inject(state) { |at, target| maybe(target, at) })
          after != :gone && targets.any? { _1.is_a?(Prism::InstanceVariableTargetNode) && _1.name == @name } ? true : after
        when Prism::StatementsNode
          node.body.inject(state) { |at, child| step(child, at) }
        when Prism::ParenthesesNode then step(node.body, state)
        when Prism::BeginNode
          body = step(node.else_clause, step(node.statements, state))
          rescued = rescues(node.rescue_clause, state)
          ensured = step(node.ensure_clause&.statements, state)
          ensured == :gone ? :gone : meet(body, rescued)
        when Prism::RescueModifierNode then meet(step(node.expression, state), step(node.rescue_expression, state))
        when Prism::IfNode
          at = step(node.predicate, state)
          meet(step(node.statements, at), node.subsequent ? step(node.subsequent, at) : at)
        when Prism::UnlessNode
          at = step(node.predicate, state)
          meet(step(node.statements, at), node.else_clause ? step(node.else_clause, at) : at)
        when Prism::ElseNode then step(node.statements, state)
        when Prism::CaseNode, Prism::CaseMatchNode
          at = step(node.predicate, state)
          branches = node.conditions.map do |branch|
            case branch
            # The first condition runs on the way to the branch, and each
            # other one only where those before it said no.
            when Prism::WhenNode
              first, *rest = branch.conditions
              step(branch.statements, rest.inject(step(first, at)) { |each, condition| maybe(condition, each) })
            else step(branch.statements, step(branch.pattern, at))
            end
          end
          [*branches, node.else_clause ? step(node.else_clause, at) : at].inject { |left, right| meet(left, right) } || at
        when Prism::WhileNode, Prism::UntilNode
          # `begin ... end while` runs its body before the first test.
          first = node.begin_modifier? ? step(node.statements, state) : state
          first = state if first == :gone || (node.begin_modifier? && left?(node.statements))
          at = step(node.predicate, first)
          step(node.statements, at) unless node.begin_modifier?
          # A break in the test leaves the loop past the rest of the test.
          [node.predicate, (node.statements if node.begin_modifier?)].any? { left?(_1) } ? meet(at, state) : at
        when Prism::AndNode, Prism::OrNode
          at = step(node.left, state)
          step(node.right, at)
          at
        when Prism::ReturnNode, Prism::BreakNode, Prism::NextNode
          @early_return = true if node.is_a?(Prism::ReturnNode) && !state
          @returns << [node, state == true] if node.is_a?(Prism::ReturnNode)
          step(node.arguments, state)
          :gone
        when Prism::BlockNode, Prism::LambdaNode
          # The default of a parameter runs ahead of the body.
          maybe(node.parameters, state)
          step(node.body, state)
          state
        when Prism::SuperNode, Prism::ForwardingSuperNode
          @unsettled << node.location if !state && @verdict.reader? && !(@walked && state == false && writes_through?(node))
          after = node.compact_child_nodes.inject(state) { |at, child| step(child, at) }
          inline_super(node, after)
          after == false && writes_through?(node) ? true : after
        when Prism::SelfNode, Prism::YieldNode
          @unsettled << node.location if !state && @verdict.reader?
          # Self handed on before the write lets any def that reads the
          # variable run on it.
          @unsettled << node.location if !state && @inline && node.is_a?(Prism::SelfNode) && @verdict.read_anywhere?
          node.compact_child_nodes.inject(state) { |at, child| step(child, at) }
        when Prism::DefNode then state
        when Prism::CallNode then call(node, state)
        else
          sure = RUNS.any? { _1 === node }
          node.compact_child_nodes.inject(state) { |at, child| sure ? step(child, at) : maybe(child, at) }
        end
      end

      # Whether a break or a next may leave the part of a loop. One of a loop
      # in it counts too, and one of a block or a def does not.
      #: (Prism::Node?) -> bool
      def left?(node)
        return false if node.nil? || node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::DefNode)

        node.is_a?(Prism::BreakNode) || node.is_a?(Prism::NextNode) || node.compact_child_nodes.any? { left?(_1) }
      end

      #: (Prism::RescueNode?, state) -> state
      def rescues(clause, state)
        return :gone unless clause

        # The classes and the target run too, as in `rescue *kinds => list[at]`.
        at = [*clause.exceptions, clause.reference].inject(state) { |each, part| maybe(part, each) }
        meet(step(clause.statements, at), rescues(clause.subsequent, state))
      end

      #: (Prism::CallNode, state) -> state
      def call(node, state)
        # A call on self is the call's own business below, not self handed on.
        at = node.receiver.is_a?(Prism::SelfNode) ? state : step(node.receiver, state)
        # A safe call on nil runs none of what it is given.
        at = node.safe_navigation? ? maybe(node.arguments, at) : step(node.arguments, at)
        block = node.block
        step(block, at) if block
        @probed[node.location.start_offset] = at if @probes.include?(node.location.start_offset)
        return at if at == :gone

        on_self = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        return at unless on_self
        return :gone if node.receiver.nil? && @verdict.ends?(node.name, @halts) && !@verdict.kernel_covered?(@klass)

        # A helper can call the reader before the first write. Where the
        # object is one that `new` made in sight, each def is read below, and
        # a call of the reader in it counts there, as long as no other method
        # can answer in place of one.
        @unsettled << node.location if !at && @verdict.reader? && !still?(node) && !(@inline && @verdict.in_sight? && @verdict.read_whole?(@klass, node.name))
        inline_call(node) if !at && @inline
        key = @verdict.target(@klass, node.name) or return at
        @verdict.called(key, at == true)
        at == true || @verdict.writes?(@klass, node.name, @halts) ? true : at
      end

      # The calls on self that reach a method by a name the text does not
      # give, hand out a callable of one, run a string, or fetch the variable
      # itself. Each is read as reaching every def of the class.
      DYNAMIC = [*ClosedWorld::SENDS, *ClosedWorld::METHOD_OBJECTS, *ClosedWorld::STRING_EVALS,
                 :instance_variable_get, :binding, :method_missing].to_set.freeze #: Set[Symbol]

      # Counts the reads of each def a call on self may reach while the
      # variable is unset, at that state. A block handed over by a variable
      # to a call that runs it with the object as self can be any code.
      #: (Prism::CallNode) -> void
      def inline_call(node)
        inline = @inline or return
        handed = node.block.is_a?(Prism::BlockArgumentNode) && ClosedWorld::BODIES.include?(node.name)
        if DYNAMIC.include?(node.name) || handed
          @unsettled << node.location if @verdict.read_anywhere?
          return
        end

        reached = @verdict.reached(@klass, node.name)
        # A method the texts do not define may yield self or return it, as
        # tap, then, and itself do, and the read comes first through it.
        unresolved = reached.empty? && !still?(node)
        @unsettled << node.location if unresolved && @verdict.read_anywhere?
        @unsettled << node.location if reached.empty? && @verdict.module_read?
        reached.each { |klass, found| inline_def(klass, found.node, inline) }
      end

      # Whether the call runs a method of Kernel known neither to hand self to
      # a block nor to return it, so nothing reads the object through it. No
      # text may give the name a method of its own. One that a library adds
      # to Kernel goes through a method_missing of the class where the library
      # is not there.
      #: (Prism::CallNode) -> bool
      def still?(node)
        return @verdict.reached(@klass, :class).empty? && !@verdict.may_define?(:class) if node.name == :class && @verdict.in_sight?
        return false if @verdict.kernel_covered?(@klass) || !(NEITHER_YIELD_NOR_RETURN_SELF.include?(node.name) || (ADDED_TO_KERNEL.include?(node.name) && !@verdict.takes_missing?(@klass)))

        @verdict.reached(@klass, node.name).empty? && !@verdict.may_define?(node.name) && !node.block.is_a?(Prism::BlockArgumentNode)
      end

      # Kernel's methods that hand self to no block and do not return it.
      # select is not here: a class that includes Enumerable has one that runs
      # its each.
      NEITHER_YIELD_NOR_RETURN_SELF = %i[
        raise fail puts print putc printf p warn format sprintf Integer Float String Array Hash Rational Complex
        require require_relative rand srand sleep lambda proc loop block_given? caller caller_locations abort exit exit! at_exit
        __method__ __dir__ gets readline readlines system spawn trap catch throw global_variables
      ].to_set.freeze #: Set[Symbol]

      # The methods of the kind that Ruby's own libraries add to Kernel.
      ADDED_TO_KERNEL = %i[Pathname URI BigDecimal pp].to_set.freeze #: Set[Symbol]

      # super in the constructor, or in a def the constructor runs, reaches
      # the def of the same name above the class that holds it.
      #: (Prism::Node, state) -> void
      def inline_super(node, state)
        inline = @inline or return
        return unless state == false

        method = @verdict.enclosing(node) or return
        above = @verdict.above(@at, method) or return
        inline_def(above.first, above.last.node, inline)
      end

      # Whether the super reaches the def that writes the variable, and that
      # def runs to its end: a break in the block it is given leaves it before.
      #: (Prism::SuperNode | Prism::ForwardingSuperNode) -> bool
      def writes_through?(node)
        return false unless @super_writes
        return false if node.block.is_a?(Prism::BlockArgumentNode) || left?(node.block&.body)

        method = @verdict.enclosing(node) or return false
        @verdict.above(@at, method)&.last&.node == @super_writes
      end

      #: (String, Prism::DefNode, Set[Prism::DefNode]) -> void
      def inline_def(klass, found, inline)
        return unless inline.add?(found)

        flow = Flow.new(@verdict, @klass, @name, halts: false, inline:, at: klass)
        flow.run(found.parameters, false)
        flow.run(found.body, false)
        @unsettled.concat(flow.unsettled)
      end
    end
  end
end
