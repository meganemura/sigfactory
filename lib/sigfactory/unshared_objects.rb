# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "prism"
require "set"
require_relative "closed_world"
require_relative "names/computed_names"
require_relative "names/elsewhere"
require_relative "names/loaded_files"
require_relative "loaders"

module Sigfactory
  # The classes and modules of the app that stay in the app's own hands: no
  # text gives one of them, or an object of the class, to a method of a
  # library or of Ruby that may call back. A library that calls `write` on
  # what it holds then never calls Import::Writer#write, and a symbol :write
  # that some macro takes names no method of it either.
  #
  # It follows each value from where the texts make it: a constant that names
  # the class, self in its body, a new, and from there each local, instance
  # variable, parameter, block parameter, and result that may hold it. Every
  # place such a value goes has to be on a list: the receiver of a method the
  # class defines, a test, a string, a method of the app that takes it. The
  # first other place gives the class up. A name that is not told apart (an
  # instance variable, a method) counts wherever a text has it, so the answer
  # can only be too careful.
  #
  # A library can still reach a kept object by walking through one that holds
  # it, as Marshal, YAML, to_json, and inspect do. They call the methods of
  # WALKED alone.
  #
  # It is pure: the app's texts and what defines each class in, the answer per
  # class out. It knows Prism and nothing of Steep, files, or Rails' own code.
  class UnsharedObjects
    # A class with every class of the app above and below it, or a module:
    # one of them is as well kept as all of them. objects and classes are the
    # names of the methods the app gives their objects and themselves. alone
    # says that nothing of Ruby's but Object stands above them, and thrown
    # that they are exceptions: whoever rescues an object holds it, so only
    # the classes can be kept, for the methods of their own.
    Family = Data.define(
      :names, #: Array[String]
      :objects, #: Set[String]
      :classes, #: Set[String]
      :module, #: bool
      :alone, #: bool
      :thrown #: bool
    )

    # What the texts do with a kept family: the lines of the calls that may
    # run a method of it, by path, line, and name, the names that a text gives
    # to a call by name on it, the lines of the calls of such a name on a value
    # that no text shows, and the classes and modules whose results have
    # to stay in the app too for the answer to hold. objects says that the
    # methods of the objects are meant, which a module's are only where it
    # extends itself, and an exception's never, since whoever rescues one
    # holds it. thrown says it is such a class.
    Kept = Data.define(
      :calls, #: Set[[String, Integer, String]]
      :named, #: Set[String]
      :maybe, #: Set[[String, Integer, String]]
      :needs, #: Set[[String, String]]
      :objects, #: bool
      :thrown #: bool
    )

    # The methods by which Ruby or a library walks through the objects that
    # another one holds, and the hooks that no call spells.
    WALKED = /\A(?:to_\w+|as_json|encode_json|encode_with|init_with|marshal_dump|marshal_load|_dump|_load|pretty_print\w*|inspect|hash|eql\?|===?|=~|<=>|coerce|method_missing|respond_to\w*|initialize_\w+|\w+_added|\w+_removed|\w+_undefined|inherited|included|extended|prepended|const_missing|deconstruct\w*|exception|instance_variables_to_inspect)\z/ #: Regexp

    # What gives back its receiver.
    SAME = %i[itself freeze dup clone presence].freeze #: Array[Symbol]

    # What any object answers and keeps to itself.
    ASKED = %i[! == != equal? eql? hash inspect to_s nil? is_a? kind_of? instance_of? respond_to? object_id __id__ frozen? blank? present? class
               instance_variable_get instance_variable_set instance_variable_defined?].to_set.freeze #: Set[Symbol]
    # What a class or a module answers beside them.
    CLASS_ASKED = (ASKED | %i[name === < <= > >= method_defined? instance_methods public_instance_methods private_method_defined? public_method_defined?
                              module_parent_name model_name]).freeze #: Set[Symbol]

    # What a text does with the class of an exception, beside making one:
    # each takes the class to raise it or to compare what was raised with it.
    THROWN = %i[raise fail rescue_from retry_on discard_on assert_raises assert_raise assert_nothing_raised raise_error raises].to_set.freeze #: Set[Symbol]

    # The macros of a class body that make a method of the class, or change who
    # may call one, and hold the class no longer.
    MACROS = %i[attr_reader attr_writer attr_accessor attr private public protected module_function private_class_method public_class_method private_constant
                delegate mattr_accessor mattr_reader mattr_writer cattr_accessor cattr_reader cattr_writer class_attribute thread_mattr_accessor
                alias_method undef_method remove_method autoload].to_set.freeze #: Set[Symbol]
    # The modules of Ruby that a class may mix in, which hand self to no one.
    MIXED = %w[Enumerable Comparable].freeze #: Array[String]

    # Ruby's functions, which read no self.
    FUNCTIONS = (Kernel.private_instance_methods(false) - %i[binding eval trace_var set_trace_func initialize_copy initialize_dup initialize_clone]).to_set.freeze #: Set[Symbol]

    # The calls that take a value to compare it, and hand it on to no one.
    COMPARED = %i[== != equal? eql? is_a? kind_of? instance_of? assert_equal refute_equal assert_not_equal assert_same refute_same assert_nil refute_nil assert_not_nil
                  assert_instance_of assert_kind_of assert refute assert_not assert_includes assert_not_includes refute_includes].to_set.freeze #: Set[Symbol]
    # The ones of them that ask no `==`.
    IDENTITY = %i[equal? is_a? kind_of? instance_of? assert_same refute_same assert_nil refute_nil assert_not_nil assert_instance_of assert_kind_of assert refute assert_not].to_set.freeze #: Set[Symbol]
    # The calls of a test that keep a class to show its name, or put another
    # value under a constant of it.
    TOLD = %i[describe context stub_const instance_double class_double instance_spy class_spy].freeze #: Array[Symbol]
    # What puts a stand-in where a method was, for the time of a test.
    STUBS = %i[stub stubs expects unstub].freeze #: Array[Symbol]

    # The iterators that throw away what their block gives.
    DROPPED = %i[each each_with_index each_pair each_key each_value reverse_each each_with_object each_entry times step upto downto loop tap
                 setup teardown before after test it specify scenario example describe context].to_set.freeze #: Set[Symbol]

    # The macros of a test beside DROPPED whose block runs on the test.
    EXAMPLES = %i[test it setup teardown before after around let should assert_difference assert_no_difference assert_changes assert_no_changes assert_raises assert_nothing_raised
                  assert_enqueued_with assert_enqueued_jobs perform_enqueued_jobs travel_to freeze_time expect].to_set.freeze #: Set[Symbol]

    # What makes an enumerator, which gives the value of its block back to a
    # `yield`.
    ENUMERATORS = %i[to_enum enum_for].freeze #: Array[Symbol]

    # What gives the value of its block back.
    THROUGH = %i[synchronize transaction].freeze #: Array[Symbol]

    # A list that the text writes out holds its values as these kinds, and
    # what the methods of a list do with one: give each to the block, give one
    # back, give some back in a list, or look at them alone.
    LISTS = { object: :objects, class: :classes }.freeze #: Hash[Symbol, Symbol]
    EACH = %i[each each_with_index each_with_object each_entry reverse_each map flat_map filter_map select filter reject find detect find_index index any? all? none? one? count].to_set.freeze #: Set[Symbol]
    ONE = %i[find detect first last sample [] fetch].to_set.freeze #: Set[Symbol]
    SOME = %i[each each_with_index each_entry reverse_each select filter reject first last sample [] take drop compact uniq reverse rotate shuffle to_a freeze dup itself + -].to_set.freeze #: Set[Symbol]
    LOOKED = %i[size length empty? any? none? count include? present? blank? nil? ! == !=].to_set.freeze #: Set[Symbol]

    # What hands each value of a list to a block behind what the block gave
    # for the one before.
    FOLDS = %i[reduce inject].to_set.freeze #: Set[Symbol]

    # The methods of a hash that take a key.
    KEYED = %i[[] []= delete fetch key? has_key? dig slice except].to_set.freeze #: Set[Symbol]

    # RSpec's macros that make a method of what their block gives.
    LETS = %i[let let! subject subject!].freeze #: Array[Symbol]

    # What Rails puts behind the name that it makes of a symbol.
    SUFFIXES = /_(?:validator|adapter|store|strategy|type|helper|controller|serializer|generator)\z/ #: Regexp
    # The macros whose symbols name methods and variables alone.
    NAMING = (MACROS | LETS | EXAMPLES | %i[before_action after_action around_action skip_before_action before_save after_save before_create after_create before_validation after_validation
                                            before_destroy after_destroy after_commit helper_method validate]).freeze #: Set[Symbol]

    # The files that hold a page, and no name that anything looks up.
    PAGES = %w[.md .html .txt .svg .csv].freeze #: Array[String]

    # The iterators whose block keeps the self around it.
    ITERATORS = (EACH | %i[to_h index_by group_by sort_by min_by max_by sum each_slice each_cons each_pair each_key each_value transform_values times upto downto loop tap then fetch find_each]).freeze #: Set[Symbol]

    # The calls that find a class by a name that the text may not show.
    LOOKUPS = %i[constantize safe_constantize const_get polymorphic_class_for sti_class_for find_sti_class compute_type].freeze #: Array[Symbol]
    # The ones of them that run on the name itself.
    ON_NAMES = %i[constantize safe_constantize].freeze #: Array[Symbol]

    # What a name starts with that holds no path, as finds_by? is told.
    ONE_WORD = "a word with no path" #: String
    # What Rails gives a word that holds no path where the word held none.
    BENT = %i[singularize pluralize capitalize downcase upcase to_s strip squish presence dup itself].to_set.freeze #: Set[Symbol]

    # What a class made by Struct or Data answers beside every class.
    STRUCTS = %w[members [] keyword_init?].freeze #: Array[String]
    # The calls that hand out constants, objects, or what an object holds, all
    # at once, or the value that a block of anyone was left with.
    ALL_AT_ONCE = %i[constants each_object _id2ref nesting module_parent module_parents attached_object instance_values const_source_location
                     exit_value on_unload].freeze #: Array[Symbol]
    # What gives a class, or what something stands on, to whoever asks. A text
    # that writes the name of one of them, or of the calls above, in another
    # form than a call (`names.map(&:constantize)`) may ask anything for it.
    ASKED_FOR = (LOOKUPS + ALL_AT_ONCE + ClosedWorld::STRING_EVALS + %i[receiver subclasses descendants superclass]).uniq.freeze #: Array[Symbol]
    # What runs the method that its first argument names.
    BY_NAME = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS).uniq.freeze #: Array[Symbol]

    # The macros that give a method of the app another name, another object to
    # run on, or a body that no def shows.
    RENAMES = %i[alias_method delegate def_delegator def_delegators def_instance_delegator def_instance_delegators def_single_delegator def_single_delegators
                 instance_delegate single_delegate define_method define_singleton_method remove_method undef_method].to_set.freeze #: Set[Symbol]

    # What runs a block on another self.
    RUNNERS = %i[instance_exec instance_eval class_exec class_eval module_exec module_eval define_method define_singleton_method].freeze #: Array[Symbol]

    # What makes a class of the block it takes.
    MADE = [["Struct", :new], ["Class", :new], ["Data", :define]].freeze #: Array[[String, Symbol]]
    # The blocks of a concern, whose defs are the ones of what mixes it in.
    CONCERNS = %i[included prepended class_methods].freeze #: Array[Symbol]

    # The macros by which a text gives a class a method with no def.
    DEFINERS = (RENAMES | %i[attr attr_reader attr_writer attr_accessor mattr_reader mattr_writer mattr_accessor cattr_reader cattr_writer cattr_accessor
                             class_attribute thread_mattr_accessor thread_cattr_accessor]).freeze #: Set[Symbol]

    # What a macro is told beside the names, which changes none of them.
    PLACES = %w[to allow_nil private instance_accessor instance_reader instance_writer default instance_predicate].freeze #: Array[String]
    # The names that a module of Ruby's or Rails' brings, of the ones that a
    # script mixes into every object.
    BROUGHT = {
      "FileUtils" => FileUtils.instance_methods.map(&:to_s) + FileUtils.private_instance_methods.map(&:to_s),
      "ActiveSupport::Testing::TimeHelpers" => %w[after_teardown travel travel_to travel_back unfreeze_time freeze_time]
    }.freeze #: Hash[String, Array[String]]

    # The classes whose methods every object of the app has, or every class,
    # list, or block of it, "" for the top of a text.
    EVERYONE = %w[Object Kernel BasicObject Comparable Module Class Array Enumerable NilClass Struct Data Method Proc].push("").to_set.freeze #: Set[String]

    # What may stand behind a method object of a kept object. Any other use of
    # it can give the object back, as receiver does.
    ON_METHODS = %i[call === [] to_proc arity parameters name source_location].freeze #: Array[Symbol]

    # A text with its tree, read once: where each node stands, and the nodes
    # that may hold a value, by their names.
    class Source
      attr_reader :path #: String
      attr_reader :tree #: Prism::Node
      attr_reader :calls #: Hash[Symbol, Array[Prism::Node]]
      attr_reader :reads #: Hash[Symbol, Array[Prism::Node]]
      attr_reader :constants #: Hash[String, Array[Prism::Node]]
      attr_reader :defs #: Hash[Symbol, Array[Prism::DefNode]]
      attr_reader :bodies #: Array[Prism::ClassNode | Prism::ModuleNode]
      attr_reader :words #: Array[String]
      attr_reader :symbols #: Hash[String, Array[Prism::SymbolNode]]
      attr_reader :written #: Hash[String, Array[Prism::Node]] -- the constants that an assignment writes
      attr_reader :operators #: Set[String] -- the operators that write what they give
      attr_reader :renamed #: Set[String] -- the names that an alias, or a macro that makes a method, gives or takes

      # @rbs @parents: Hash[Prism::Node, Prism::Node]
      # @rbs @names: Hash[Prism::Node, String]

      #: (String, Prism::Node) -> void
      def initialize(path, tree)
        @path = path
        @tree = tree
        @parents = Hash.new.compare_by_identity #: Hash[Prism::Node, Prism::Node]
        @names = Hash.new.compare_by_identity #: Hash[Prism::Node, String]
        @calls = {}
        @reads = {}
        @constants = {}
        @defs = {}
        @bodies = []
        @words = []
        @symbols = {}
        @written = {}
        @operators = Set.new
        @renamed = Set.new
        pending = [tree] #: Array[Prism::Node]
        while (node = pending.pop)
          note(node)
          node.compact_child_nodes.each do |child|
            @parents[child] = node
            pending << child
          end
        end
      end

      #: (Prism::Node) -> Prism::Node?
      def parent(node) = @parents[node]

      # The nearest block around a node.
      #: (Prism::Node) -> Prism::BlockNode?
      def block(node)
        up = @parents[node]
        return up if up.nil? || up.is_a?(Prism::BlockNode)

        block(up)
      end

      # The def that a node stands in, nil in the body of a class or a file.
      #: (Prism::Node) -> Prism::DefNode?
      def def_of(node)
        while (node = @parents[node])
          return node if node.is_a?(Prism::DefNode)
          return nil if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
        end
      end

      # The node whose locals a node reads.
      #: (Prism::Node) -> Prism::Node
      def scope_of(node)
        while (up = @parents[node])
          node = up
          return node if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
        end
        node
      end

      # The classes and modules that the text has opened around a node, the
      # innermost first. `class Shop::Cart` opens no Shop.
      #: (Prism::Node) -> Array[String]
      def nesting(node)
        found = [] #: Array[String]
        while (up = @parents[node])
          found << name_of(up) if (up.is_a?(Prism::ClassNode) || up.is_a?(Prism::ModuleNode)) && up.body.equal?(node)
          node = up
        end
        found
      end

      # The class or module whose body a node stands in, by its full name, ""
      # at the top of the text.
      #: (Prism::Node) -> String
      def class_of(node)
        while (up = @parents[node])
          return name_of(up) if (up.is_a?(Prism::ClassNode) || up.is_a?(Prism::ModuleNode)) && !up.constant_path.equal?(node)

          node = up
        end
        ""
      end

      #: (Prism::ClassNode | Prism::ModuleNode) -> String
      def name_of(body)
        @names[body] ||= begin
          around = class_of(body)
          own = body.constant_path.slice
          own.start_with?("::") || around.empty? ? own.delete_prefix("::") : "#{around}::#{own}"
        end
      end

      # Whether self there is a class or a module, and not an object.
      #: (Prism::Node) -> bool
      def on_class?(node)
        method = nil #: Prism::DefNode?
        while (up = @parents[node])
          case up
          when Prism::DefNode then method = up
          when Prism::SingletonClassNode then return true
          when Prism::ClassNode, Prism::ModuleNode then break
          end
          node = up
        end
        method.nil? || !method.receiver.nil?
      end

      private

      #: (Prism::Node) -> void
      def note(node)
        case node
        when Prism::LocalVariableOperatorWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::GlobalVariableOperatorWriteNode,
             Prism::ConstantOperatorWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::CallOperatorWriteNode, Prism::IndexOperatorWriteNode then @operators << node.binary_operator.to_s
        end
        case node
        when Prism::CallNode, Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode
          (@calls[node.is_a?(Prism::CallNode) ? node.name : node.read_name] ||= []) << node
          if node.is_a?(Prism::CallNode) && RENAMES.include?(node.name)
            (node.arguments&.arguments || []).each { @renamed << _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
          end
        when Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode,
             Prism::InstanceVariableOrWriteNode, Prism::ClassVariableOrWriteNode, Prism::GlobalVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::ClassVariableAndWriteNode, Prism::GlobalVariableAndWriteNode
          # `@cart ||= other` gives what the variable held.
          (@reads[node.name] ||= []) << node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode then (@written[node.name.to_s] ||= []) << node
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode then (@written[node.target.name.to_s] ||= []) << node
        when Prism::AliasMethodNode then @renamed.merge([node.new_name, node.old_name].filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) })
        when Prism::ConstantReadNode then (@constants[node.name.to_s] ||= []) << node
        when Prism::ConstantPathNode then (@constants[node.name.to_s] ||= []) << node
        when Prism::DefNode then (@defs[node.name] ||= []) << node
        when Prism::ClassNode, Prism::ModuleNode then @bodies << node
        when Prism::SymbolNode, Prism::StringNode
          @words << node.unescaped
          (@symbols[node.unescaped] ||= []) << node if node.is_a?(Prism::SymbolNode)
        end
      end
    end

    # @rbs @texts: Hash[String, String]
    # @rbs @sources: Hash[String, Array[Source]]
    # @rbs @unparsed: Hash[String, String]
    # @rbs @clean: Hash[String, String]
    # @rbs @commands: Hash[String, String?]
    # @rbs @holding: Hash[String, Array[Source]]
    # @rbs @spelled: Set[String]
    # @rbs @hidden: Set[[String, String]]
    # @rbs @above: Set[String]
    # @rbs @enumerators: Symbol?
    # @rbs @collection_map_safe: Hash[Symbol, bool]
    # @rbs @cached_constants: Hash[String?, Array[Prism::Node?]]?
    # @rbs @array_subclass: Symbol?
    # @rbs @map_owner_reassigned: Symbol?
    # @rbs @module_defs: Hash[String, Array[[String, Prism::Node]]]?
    # @rbs @undef_names: [Set[String], bool]?
    # @rbs @computes: Symbol?
    # @rbs @looked: Array[[Source, Prism::Node, [String?, String?]]]
    # @rbs @answered: Set[String]?
    # @rbs @mixed: Hash[String, Set[String]]
    # @rbs @settled: Hash[[String, Integer], Array[String]]
    # @rbs @brought: Set[String?]?
    # @rbs @makers: Set[String?]?
    # @rbs @sent_modules: Set[String?]?
    # @rbs @spells: Hash[String, Symbol]
    # @rbs @mixed_into_all: Set[String?]?
    # @rbs @bodies: Set[String]?
    # @rbs @renamed: Set[String]?
    # @rbs @in_front: Hash[String, Set[String?]]
    # @rbs @family: Family
    # @rbs @itself: bool
    # @rbs @given: Hash[[Symbol, Symbol], Array[^(Source, Prism::Node) -> void]]
    # @rbs @called: Hash[[Symbol, Symbol], Array[[Source, Prism::Node]]]
    # @rbs @last: Array[String]
    # @rbs @todo: Array[[Source, Prism::Node, Symbol]]
    # @rbs @later: Array[[Source, Prism::Node, Symbol]]
    # @rbs @seen: Hash[Prism::Node, Array[Symbol]]
    # @rbs @names: Set[[Symbol, String, Symbol]]
    # @rbs @found: Kept

    # spelled are the names that some text writes as a value, by which a macro
    # may read a method that gives a kept object. hidden are the private
    # methods of the app, by class and name, which no library calls by itself.
    # above are the classes and modules that others of the app stand below.
    # answered are the names that every class of the app's process answers, or
    # nil where no process said so.
    # mixed are the modules and classes of the app above each other one, by
    # name.
    # @rbs answered: Set[String]?
    # @rbs mixed: Hash[String, Set[String]]
    # @rbs settled: Hash[[String, Integer], Array[String]]
    #: (Hash[String, String], Set[String], Set[[String, String]], Set[String], ?answered: Set[String]?, ?mixed: Hash[String, Set[String]], ?settled: Hash[[String, Integer], Array[String]]) -> void
    def initialize(texts, spelled, hidden, above, answered: nil, mixed: {}, settled: {})
      @mixed = mixed
      @settled = settled
      @answered = answered && (answered | STRUCTS)
      @looked = []
      @collection_map_safe = {}
      @cached_constants = nil
      @array_subclass = nil
      @map_owner_reassigned = nil
      @module_defs = nil
      @undef_names = nil
      @above = above
      @spelled = spelled
      @hidden = hidden
      @sources = {}
      @in_front = {}
      @texts = texts.select { |_, text| text.valid_encoding? }
      @unparsed = texts.select { |path, text| !path.end_with?(*PAGES) && (!text.valid_encoding? || Elsewhere.trees(path, text).empty?) }
      # What each family asks of the same texts. An app holds many times more
      # text that is no Ruby than Ruby, and these took 29 s for its classes.
      (@clean = {}).compare_by_identity
      @commands = {}
      @holding = {}
      @itself = false
      @given = {}
      @called = {}
      @family = Family.new(names: [], objects: Set.new, classes: Set.new, module: false, alone: false, thrown: false)
      @last = []
      @todo = []
      @later = []
      @seen = Hash.new.compare_by_identity #: Hash[Prism::Node, Array[Symbol]]
      @names = Set.new
      @found = Kept.new(calls: Set.new, named: Set.new, maybe: Set.new, needs: Set.new, objects: false, thrown: false)
    end

    # The families that stay in the app's hands, each with what the texts do
    # with it, and the reason for each other one. A result of a public method
    # of another class counts as handed out unless that class is kept too.
    #: (Array[Family]) -> [Hash[Family, Kept], Hash[Family, String]]
    def of(families)
      open = everywhere
      return [{}, families.to_h { [_1, open] }] if open

      @looked = lookups

      lost = {} #: Hash[Family, String]
      kept = {} #: Hash[Family, Kept]
      families.each do |family|
        found = follow(family)
        found.is_a?(Kept) ? kept[family] = found.with(named: found.named | renamed | sent | sent_by_value, maybe: unknown) : lost[family] = found
      end
      loop do
        names = kept.keys.flat_map(&:names).to_set
        fallen = {} #: Hash[Family, String]
        kept.each do |family, found|
          owner, name = found.needs.find { !names.include?(_1[0]) }
          fallen[family] = "#{owner} gives it from #{name}, which other code may call" if owner
        end
        return [kept, lost] if fallen.empty?

        fallen.each do |family, why|
          kept.delete(family)
          lost[family] = why
        end
      end
    end

    private

    # What gives a family up, with the place.
    class Handed < StandardError; end

    #: (Family) -> (Kept | String)
    def follow(family)
      @family = family
      @last = family.names.map { _1.split("::").last.to_s }.uniq
      @todo = []
      @later = []
      @seen = Hash.new.compare_by_identity #: Hash[Prism::Node, Array[Symbol]]
      @names = Set.new
      @found = Kept.new(calls: Set.new, named: Set.new, maybe: Set.new, needs: Set.new, objects: !family.module && !family.thrown, thrown: family.thrown)
      @itself = false
      @given = {}
      @called = {}
      @makers = nil
      @sent_modules = nil
      @spells = {}
      begin
        start
        sure = 0
        loop do
          while (source, node, kind = @todo.pop)
            place(source, node, kind)
          end
          return @found if @later.empty?

          # What answers a call may show only once its receiver has been
          # followed. Where a turn followed nothing new, it never does.
          moved = @seen.size > sure
          sure = @seen.size
          again = @later
          @later = []
          again.each { |source, node, kind| argument(source, node, kind, last: !moved) }
        end
      rescue Handed => e
        e.message
      end
    end

    # The names of the family's methods that a text calls on a value it does
    # not show: by a send that spells the name, by a block made of it, or by an
    # operator that writes (`total += line`), which is no call of the text.
    #: () -> Set[String]
    def sent
      (@family.objects | @family.classes).select do |name|
        next holding("#{name}=").any? { _1.operators.include?(name) } unless name.match?(/\A[A-Za-z_]/)

        holding(name).any? do |source|
          literals(source.tree, name).any? do |word|
            up = source.parent(word)
            next false unless up.is_a?(Prism::ArgumentsNode) || up.is_a?(Prism::BlockArgumentNode)

            call = source.parent(up)
            next false unless call.is_a?(Prism::CallNode)
            next !@seen.key?(call.receiver) if up.is_a?(Prism::BlockArgumentNode) || FOLDS.include?(call.name)

            by_name = ClosedWorld::SENDS.include?(call.name) || ClosedWorld::TRIES.include?(call.name) || ClosedWorld::METHOD_OBJECTS.include?(call.name)
            by_name && up.arguments.first.equal?(word) && !shows?(source, call)
          end
        end
      end.to_set
    end

    # The names of the family's methods that a send may run on a value the text
    # does not show, by a name that it computes: all of them, or the ones that
    # every caller gives the send (SettledSends). It passes no parameter a value
    # where it hands on the name alone. The way to the value need not show: a
    # library may look the class up.
    #: () -> Set[String]
    def sent_by_value
      all = @family.objects | @family.classes
      return all if computes?
      return all if BY_NAME.any? { |name| renamed.include?(name.to_s) || holding(name.to_s).any? { |source| literals(source.tree, name.to_s).any? { runs?(source, _1) } } }

      BY_NAME.flat_map do |name|
        holding(name.to_s).flat_map do |source|
          source.calls.fetch(name, []).flat_map do |call|
            first, *given = arguments(call)
            next all.to_a.take(0) if first.nil? || first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
            next all.to_a.take(0) if given.empty? && !first.is_a?(Prism::SplatNode) && !ClosedWorld::METHOD_OBJECTS.include?(name)
            next all.to_a.take(0) if shows?(source, call)

            all.to_a & @settled.fetch([source.path, call.location.start_line]) { all.to_a }
          end
        end
      end.to_set
    end

    # What makes a text worth a look for a name that it computes.
    COMPUTING = /&|inject|reduce|enum_for|to_enum|to_proc|delegat|\bERB\b/ #: Regexp

    # Whether some text runs a method by a name that it computes, by another
    # way than a send: a fold, an enumerator, a delegator, or a value made a
    # block (ComputedNames). The object may be any that a library gives back.
    #: () -> bool
    def computes?
      return @computes == :yes if @computes

      sources = @texts.keys.flat_map { |path| (text = @texts.fetch(path)).match?(COMPUTING) ? (@sources[path] ||= Elsewhere.trees(path, text).map { Source.new(path, _1) }) : [] }
      defined = @texts.each_value.flat_map { _1.scan(/\bdef\s+(?:\w+\s*\.\s*)?(\w+)/).flatten }.to_set(&:to_sym)
      plain = ComputedNames.new(Set.new, defined)
      left = sources.select { plain.places(_1.tree).any? }
      unless left.empty?
        # A constant that every write gives a proc holds no name.
        named = ComputedNames.new(ComputedNames.callables(constant_values, defined), defined)
        left.select! { named.places(_1.tree).any? }
      end
      @computes = left.any? ? :yes : :no
      @computes == :yes
    end

    # What the texts write under each constant, by its last name; a value that
    # a text does not show is nil, and so is a name.
    #: () -> Hash[String?, Array[Prism::Node?]]
    def constant_values
      found = {} #: Hash[String?, Array[Prism::Node?]]
      nodes = @texts.flat_map { |path, text| Elsewhere.trees(path, text) } #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantWriteNode then (found[node.name.to_s] ||= []) << node.value
        when Prism::ConstantPathWriteNode then (found[node.target.name.to_s] ||= []) << node.value
        when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
          (found[node.name.to_s] ||= []) << nil
        when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then (found[node.target.name.to_s] ||= []) << nil
        when Prism::CallNode then found[nil] = [nil] if node.name == :const_set
        end
      end
      found
    end

    # Whether a call may run what a literal names: a send, a fold, or a block
    # made of the word. The name of a send alone stands in many other places,
    # as in `click_on "send"`.
    #: (Source, Prism::Node) -> bool
    def runs?(source, word)
      up = source.parent(word)
      return true if up.is_a?(Prism::BlockArgumentNode)

      call = source.parent(up) if up.is_a?(Prism::ArgumentsNode)
      call.is_a?(Prism::CallNode) && (BY_NAME.include?(call.name) || FOLDS.include?(call.name) || ENUMERATORS.include?(call.name))
    end

    # Where a text names a method in another form than a call, or gives it
    # another name: as a symbol or a string that is no key of a hash.
    #: (String) -> String?
    def spelled_apart(name)
      return "an alias" if renamed.include?(name)

      holding(name).each do |source|
        literals(source.tree, name).each { |word| return "#{source.path}:#{word.location.start_line}" unless key?(source, word) }
      end
      nil
    end

    # Whether some text runs a block that it was handed on a value that it does
    # not show, which may be of the family: what any block calls on self may then
    # run on that. One that writes the block out runs that block alone
    # (self_apart?).
    #: () -> bool
    def moves?
      RUNNERS.any? { |name| holding(name.to_s).any? { |source| source.calls.fetch(name, []).any? { !given_block?(_1) && !shows?(source, _1) && !self_apart?(source, _1) } || source.symbols.key?(name.to_s) } }
    end

    # The calls of a name of the family on a value that the text does not show.
    # The checker says what most of them reach; where it read no such call, no
    # one does.
    #: () -> Set[[String, Integer, String]]
    def unknown
      moved = moves?
      (@family.objects | @family.classes).flat_map do |name|
        holding(name).flat_map do |source|
          source.calls.fetch(name.to_sym, []).filter_map do |call|
            place = [source.path, call.location.start_line, name] #: [String, Integer, String]
            place unless shows?(source, call) || (!moved && self_apart?(source, call))
          end
        end
      end.to_set
    end

    #: (Prism::Node) -> bool
    def given_block?(call) = call.is_a?(Prism::CallNode) && call.block.is_a?(Prism::BlockNode)

    # Whether a call on self stands outside the family, in a block too, which
    # keeps the self around it or runs on an object of what it is handed to.
    #: (Source, Prism::Node) -> bool
    def self_apart?(source, call)
      on = call.receiver if call.is_a?(Prism::CallNode)
      return false unless on.nil? || on.is_a?(Prism::SelfNode)

      node = call #: Prism::Node
      while (block = source.block(node))
        run = source.parent(block)
        return false if run.is_a?(Prism::CallNode) && RUNNERS.include?(run.name) && run.receiver && !shows?(source, run)

        node = block
      end
      around = source.class_of(call)
      return source.def_of(call).nil? if around.empty?

      !@family.names.include?(around) && !EVERYONE.include?(around) && !mixes?(around)
    end

    # Whether a text shows what a call runs on: a value that was followed, a
    # class outside the family, or self of one.
    #: (Source, Prism::Node) -> bool
    def shows?(source, call)
      on = call.receiver if call.is_a?(Prism::CallNode) || call.is_a?(Prism::CallOperatorWriteNode) || call.is_a?(Prism::CallOrWriteNode) || call.is_a?(Prism::CallAndWriteNode)
      return true if on && @seen.key?(on)

      on_another?(source, call) || self_of_another?(source, call)
    end

    #: (Source, Prism::Node, String) -> bot
    def handed(source, node, how) = raise(Handed, "#{source.path}:#{node.location.start_line} #{how}")

    # The texts that hold the word, read.
    #: (String) -> Array[Source]
    def holding(word)
      @holding[word] ||= @texts.flat_map { |path, text| text.include?(word) ? (@sources[path] ||= Elsewhere.trees(path, text).map { Source.new(path, _1) }) : [] }
    end

    # A text that no one reads, with nothing in it that is no character.
    #: (String) -> String
    def clean(text) = @clean[text] ||= text.scrub

    # The Ruby that a file which is none hands to a program, if it hands any.
    #: (String, String) -> String?
    def commands(path, text) = @commands.fetch(path) { @commands[path] = LoadedFiles.commands(path, text) }

    # Every place that names the family, may find it by a name, or makes one
    # of it.
    #: () -> void
    def start
      classes_of_any if @family.thrown
      @looked.each { |source, call, shown| push(source, call, :class) if finds_by?(shown, call) }
      # Ruby hands the hook of a class above each class that is made below it.
      holding("inherited").each { |source| source.defs.fetch(:inherited, []).each { |hook| parameter(source, hook, 0, nil, :class) } }
      if (path, = @unparsed.find { |file, text| tells?(file, text) })
        raise Handed, "#{path} names it, and no one reads that file"
      end
      @last.each do |last|
        word = last.gsub(/(?<=[a-z\d])(?=[A-Z])/, "_").downcase
        holding(word.sub(SUFFIXES, "")).each { |source| made_of_a_word(source, word) }
        holding(last).each do |source|
          raise Handed, "#{source.path} spells its name in a string" if source.words.any? { @family.names.include?(_1.delete_prefix("::")) } || finds?(source, last)

          # The defs of `Struct.new(:id) do` run on an object that no class
          # body shows.
          source.written.fetch(last, []).each { |write| handed(source, write, "makes it with a block") if write.respond_to?(:value) && (made = write.value).is_a?(Prism::CallNode) && made.block }
          source.constants.fetch(last, []).each { push(source, _1, :class) if named?(source, _1) }
          source.bodies.each { body(source, _1) if @family.names.include?(source.name_of(_1)) }
        end
      end
    end

    # Rails and other libraries make the name of a class of a symbol that a
    # macro is given: `composed_of :price`, `validates :title, kept: true` for
    # KeptValidator.
    #: (Source, String) -> void
    def made_of_a_word(source, word)
      short = word.sub(SUFFIXES, "")
      source.symbols.fetch(short, []).each { handed(source, _1, "gives a word that a library may make its name of") } if short != word
      source.symbols.fetch(word, []).each do |symbol|
        up = around(source, symbol)
        handed(source, symbol, "gives a word that a library may make its name of") if up.is_a?(Prism::CallNode) && up.receiver.nil? && source.def_of(up).nil? && !NAMING.include?(up.name)
      end
    end

    # Every class that a text asks an object for, where the object may be an
    # exception that someone rescued.
    #: () -> void
    def classes_of_any
      holding("class").each do |source|
        source.calls.fetch(:class, []).each { push(source, _1, :class) unless self_of_another?(source, _1) }
        source.calls.fetch(:singleton_class, []).each { |call| handed(source, call, "asks an object for its singleton class") unless self_of_another?(source, call) || on_another?(source, call) }
        source.symbols.fetch("class", []).each { |word| handed(source, word, "names the method class") unless key?(source, word) }
      end
      # A name that a value holds may be `class` too. What it gives is not
      # followed: each call of a class method's name on a value that the text
      # does not show counts as one, and so does a send that passes more than
      # its name.
      @family.classes.each do |name|
        holding(name).each do |source|
          source.calls.fetch(name.to_sym, []).each do |call|
            on = call.receiver if call.is_a?(Prism::CallNode)
            @found.calls << [source.path, call.location.start_line, name] unless (on && constant?(on)) || self_of_another?(source, call)
          end
        end
      end
      [*ClosedWorld::SENDS, *ClosedWorld::TRIES, *ClosedWorld::METHOD_OBJECTS].uniq.each do |name|
        holding(name.to_s).each do |source|
          source.calls.fetch(name, []).each do |call|
            first, *given = arguments(call)
            next if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) || self_of_another?(source, call) || (call.is_a?(Prism::CallNode) && call.receiver && constant?(call.receiver))

            @found.named.merge(@family.classes) if !given.empty? || first.is_a?(Prism::SplatNode) || ClosedWorld::METHOD_OBJECTS.include?(name)
          end
        end
      end
      holding("owner").each do |source|
        source.calls.fetch(:owner, []).each { |call| handed(source, call, "asks for the owner of something beside a method object") } if ClosedWorld::METHOD_OBJECTS.any? { source.calls.key?(_1) }
      end
      %i[subclasses descendants].each do |name|
        holding(name.to_s).each do |source|
          source.calls.fetch(name, []).each do |call|
            on = call.receiver&.slice.to_s.delete_prefix("::") if call.is_a?(Prism::CallNode)
            handed(source, call, "asks for the #{name} of a class") unless bodies.any? { _1 == on || _1.end_with?("::#{on}") }
          end
        end
      end
    end

    # Whether a symbol or a string is the key of a hash: written in one, or asked of one.
    # A method object of `send` takes it in brackets too.
    #: (Source, Prism::Node) -> bool
    def key?(source, word)
      up = source.parent(word)
      return up.key.equal?(word) if up.is_a?(Prism::AssocNode)

      call = up.is_a?(Prism::ArgumentsNode) ? source.parent(up) : nil
      named = call.is_a?(Prism::CallNode) || call.is_a?(Prism::IndexOrWriteNode) || call.is_a?(Prism::IndexOperatorWriteNode) || call.is_a?(Prism::IndexAndWriteNode)
      return false unless named && (!call.is_a?(Prism::CallNode) || KEYED.include?(call.name))

      ClosedWorld::METHOD_OBJECTS.none? do |name|
        holding(name.to_s).any? do |from|
          from.calls.fetch(name, []).any? do |made|
            first = made.arguments&.arguments&.first if made.is_a?(Prism::CallNode)
            first && (!first.is_a?(Prism::SymbolNode) || ClosedWorld::SENDS.include?(first.unescaped.to_sym) || ClosedWorld::TRIES.include?(first.unescaped.to_sym))
          end
        end
      end
    end

    # Whether a call is made on self in a method of a class outside the family,
    # or of a module that nothing of the family mixes in.
    #: (Source, Prism::Node) -> bool
    def self_of_another?(source, call)
      on = call.receiver if call.is_a?(Prism::CallNode)
      return false unless on.nil? || on.is_a?(Prism::SelfNode)

      node = call #: Prism::Node
      while (up = source.parent(node))
        case up
        when Prism::ClassNode then return !@family.names.include?(source.name_of(up)) && !EVERYONE.include?(source.name_of(up))
        when Prism::ModuleNode then return !@family.names.include?(source.name_of(up)) && !EVERYONE.include?(source.name_of(up)) && !mixes?(source.name_of(up))
        when Prism::BlockNode, Prism::LambdaNode, Prism::SingletonClassNode then return false
        when Prism::DefNode then return false unless up.receiver.nil? || up.receiver.is_a?(Prism::SelfNode)
        end
        node = up
      end
      false
    end

    # Whether a file that is no Ruby of the app's names one of the family for
    # something that looks a class up: as a whole value of a file of data, or
    # anywhere in code that no one reads, such as the Ruby that a workflow or a
    # list of jobs hands to a program.
    #: (String, String) -> bool
    def tells?(path, text)
      text = clean(text)
      return @last.any? { text.match?(/\b#{_1}\b/) } if code?(path)

      run = commands(path, text)
      return true if run && @last.any? { run.match?(/\b#{_1}\b/) }
      return true if text.include?("!ruby/") && @last.any? { text.include?(_1) }

      @family.names.any? { |name| text.include?(name) && text.match?(/(?:^|[:\-\[,{]\s*|["'])(?:::)?#{name}(?=["']|\s*(?:$|[,\]}]))/) }
    end

    # Whether a file may hold Ruby, as its name says.
    #: (String) -> bool
    def code?(path) = path.end_with?(".rb", ".rake", ".erb", ".haml", ".slim", ".jbuilder", ".ru") || !File.basename(path).include?(".")

    # Whether a text looks a constant up by a part of its name.
    #: (Source, String) -> bool
    def finds?(source, last)
      LOOKUPS.any? do |name|
        source.calls.fetch(name, []).any? do |call|
          call.is_a?(Prism::CallNode) && [call.receiver, *call.arguments&.arguments].any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && _1.unescaped.split("::").last == last }
        end
      end
    end

    # Whether a constant may be one of the family, by as much of its name as
    # the text writes. A name alone finds only what Ruby can see from there.
    #: (Source, Prism::Node) -> bool
    def named?(source, node)
      written = node.slice.delete_prefix("::")
      return @family.names.any? { _1 == written || (_1.end_with?("::#{written}") && sees?(source, node, _1.delete_suffix("::#{written}"))) } if node.is_a?(Prism::ConstantReadNode)
      return true if @family.names.any? { _1 == written || _1.end_with?("::#{written}") }
      return false unless node.is_a?(Prism::ConstantPathNode)
      return false if bodies.any? { _1 == written || _1.end_with?("::#{written}") }

      # `Object::Cart`, or a path through a class below the one that holds it.
      # Another constant may hold that one.
      *path, last = written.split("::")
      root = path.first.to_s
      return true if @last.include?(last) && (!holding("const_set").empty? || path.any? { |part| holding(part).any? { _1.written.key?(part) } })

      !root.match?(/\A[A-Z]\w*\z/) || root == "Object" || bodies.any? { _1.split("::").include?(root) }
    end

    # Whether Ruby may look in a module for a constant that a text names
    # alone: where the module is one that the text has opened around it, or
    # stands above the innermost of them, or above every object. A page runs in
    # a class that no text opens.
    #: (Source, Prism::Node, String) -> bool
    def sees?(source, node, space)
      return true unless source.path.end_with?(".rb", ".rake") && !source.path.include?("views/")

      opened = source.nesting(node)
      return true if opened.include?(space)

      inner = opened.first
      return true if inner && (!@mixed.key?(inner) || @mixed.fetch(inner).include?(space))

      brought_in = (@brought ||= EVERYONE.flat_map { |name| mixed_by(name) }.to_set)
      last = space.split("::").last
      mixed_late?(space) || brought_in.any? { |brought| brought.nil? || brought == last || @mixed.any? { |name, all| name.split("::").last == brought && all.include?(space) } }
    end

    # What a mixer is given that may be a module: `path.prepend("/")` puts one
    # string in front of another.
    #: (Prism::Node) -> Array[Prism::Node]
    def modules(call)
      arguments(call).grep_v(Prism::StringNode).grep_v(Prism::InterpolatedStringNode).grep_v(Prism::IntegerNode)
    end

    #: (Prism::Node) -> Array[Prism::Node]
    def arguments(call) = (call.arguments&.arguments if call.is_a?(Prism::CallNode)) || []

    # The modules, by the last part of their names, that a text mixes into a
    # class by its name, or in its body.
    #: (String) -> Array[String?]
    def mixed_by(owner)
      %i[include prepend].flat_map do |name|
        holding(name.to_s).flat_map do |source|
          source.calls.fetch(name, []).flat_map do |call|
            next [] unless call.is_a?(Prism::CallNode)

            on = call.receiver
            met = on && constant?(on) ? on.slice.delete_prefix("::") == owner : source.class_of(call) == owner && source.block(call).nil?
            met ? modules(call).map { constant?(_1) ? _1.slice.split("::").last : nil } : []
          end
        end
      end
    end

    # Every class and module that a text opens.
    #: () -> Set[String]
    def bodies = @bodies ||= [*holding("class "), *holding("module ")].uniq.flat_map { |source| source.bodies.map { source.name_of(_1) } }.to_set

    # Why the texts may reach any class or object of the app: a call that
    # gives them all at once, or a text that a value gives. Nil where none may.
    #: () -> String?
    def everywhere
      holding("!ruby/").each { |source| return "#{source.path} spells an object for YAML to build" if source.words.any? { _1.include?("!ruby/") } }
      ALL_AT_ONCE.each do |name|
        holding(name.to_s).each { |source| source.calls.fetch(name, []).each { |call| return "#{source.path}:#{call.location.start_line} asks for #{name}" } }
      end
      ASKED_FOR.each { |name| (at = spelled_apart(name.to_s)) && (return "#{at} names the method #{name}") }
      hooks = holding("inherited")
      return "inherited may be a method that a macro makes" if hooks.any? { |source| !literals(source.tree, "inherited").empty? } || renamed.include?("inherited")

      if (at = loads)
        return "#{at} loads objects of any class from data"
      end
      # Zeitwerk hands a block each constant that it loads, or the one whose
      # name it is given. Active Support's call of the name hands one what a
      # text gave its hook.
      holding("on_load").each do |source|
        source.calls.fetch(:on_load, []).each do |call|
          next if (call.is_a?(Prism::CallNode) && call.receiver&.slice.to_s.delete_prefix("::") == "ActiveSupport") || arguments(call).first.is_a?(Prism::StringNode)

          return "#{source.path}:#{call.location.start_line} asks for each class that is loaded"
        end
      end
      if (body = runs_for_all)
        return "#{body} runs for each object that is made"
      end
      holding("ERB").each do |source|
        source.calls.fetch(:new, []).each do |call|
          next unless call.is_a?(Prism::CallNode) && call.receiver&.slice.to_s.delete_prefix("::") == "ERB"

          return "#{source.path}:#{call.location.start_line} runs a text that a value gives"
        end
      end
      # What a method object, a Binding, or an error stands on.
      %i[receiver binding].each do |name|
        holding(name.to_s).each { |source| source.calls.fetch(name, []).each { |call| return "#{source.path}:#{call.location.start_line} asks for the #{name} of something" if call.is_a?(Prism::CallNode) && call.receiver } }
      end
      %i[subclasses descendants superclass].each do |name|
        holding(name.to_s).each do |source|
          source.calls.fetch(name, []).each do |call|
            on = call.receiver if call.is_a?(Prism::CallNode)
            plain = (on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)) && !EVERYONE.include?(on.slice.delete_prefix("::"))
            return "#{source.path}:#{call.location.start_line} asks for the #{name} of a class" unless plain
          end
        end
      end
      holding("TracePoint").each { |source| return "#{source.path} traces the calls" unless source.constants.fetch("TracePoint", []).empty? }
      ClosedWorld::STRING_EVALS.each do |name|
        holding(name.to_s).each do |source|
          source.calls.fetch(name, []).each do |call|
            code = call.arguments&.arguments&.first if call.is_a?(Prism::CallNode)
            next if code.nil?
            return "#{source.path}:#{call.location.start_line} runs a text that a value gives" unless code.is_a?(Prism::StringNode) || code.is_a?(Prism::InterpolatedStringNode)

            # A heredoc's slice is its opening alone.
            @unparsed["#{source.path}:#{call.location.start_line}.rb"] = code.is_a?(Prism::StringNode) ? code.unescaped : code.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : _1.slice }.join
          end
        end
      end
      nil
    end

    # The first def of a method that Ruby runs for each object of every class:
    # one that a text writes in Object, or in a module that it mixes into it.
    #: () -> String?
    def runs_for_all
      places = %i[include prepend extend].flat_map do |name|
        holding(name.to_s).flat_map do |source|
          source.calls.fetch(name, []).flat_map do |call|
            all = into_all?(source, call) && call.is_a?(Prism::CallNode)
            modules(call).filter_map { |mixed| mixed.slice.delete_prefix("::").split("::").last if all }
          end
        end
      end.to_set
      %i[initialize new allocate].each do |name|
        holding(name.to_s).each do |source|
          source.defs.fetch(name, []).each do |method|
            owner = source.class_of(method)
            return "#{source.path}:#{method.location.start_line}" if !owner.empty? && (EVERYONE.include?(owner) || places.include?(owner.split("::").last))
          end
        end
      end
      nil
    end

    # Whether a call mixes a module into every object.
    #: (Source, Prism::Node) -> bool
    def into_all?(source, call)
      return false unless call.is_a?(Prism::CallNode)

      on = call.receiver
      return source.block(call).nil? && EVERYONE.include?(source.class_of(call)) if on.nil? || on.is_a?(Prism::SelfNode)

      constant?(on) && EVERYONE.include?(on.slice.delete_prefix("::"))
    end

    # The first place where a loader may build an object of any class from data
    # (Loaders), as `Marshal.load(bytes)`.
    #: () -> String?
    def loads
      texts = [*Loaders::REVIVERS, *Loaders::YAMLS, *Loaders::WORDS.map(&:to_s)].flat_map { holding(_1) }.uniq
      return if texts.empty?

      loaders = Loaders.new(Set[nil])
      texts.each do |source|
        nodes = [source.tree] #: Array[Prism::Node]
        nodes.each do |node|
          return "#{source.path}:#{node.location.start_line}" if loaders.builds?(node)

          nodes.concat(node.compact_child_nodes)
        end
      end
      nil
    end

    # The calls that find a class by a name that no text writes, each with
    # what the text shows of the name: what it starts with and what it ends in.
    #: () -> Array[[Source, Prism::Node, [String?, String?]]]
    def lookups
      LOOKUPS.flat_map do |name|
        holding(name.to_s).flat_map do |source|
          source.calls.fetch(name, []).filter_map do |call|
            written = call.is_a?(Prism::CallNode) ? (ON_NAMES.include?(name) ? call.receiver : call.arguments&.arguments&.first) : nil
            next if written.is_a?(Prism::StringNode) || written.is_a?(Prism::SymbolNode)

            found = [source, call, one_word?(source, written) ? [ONE_WORD, nil] : shown(source, written)] #: [Source, Prism::Node, [String?, String?]]
            found
          end
        end
      end
    end

    # Whether a name holds no path: Rails' `demodulize` cuts one off, and what
    # comes after it only bends the word. A private method of the app gives
    # its name where one def has it, and no text runs the name otherwise.
    #: (Source, Prism::Node?, ?Integer) -> bool
    def one_word?(source, node, depth = 0)
      return false unless node.is_a?(Prism::CallNode) && depth < 3

      if node.receiver
        return true if node.name == :demodulize && node.arguments.nil? && !written?(:demodulize)

        BENT.include?(node.name) && node.arguments.nil? && !written?(node.name) && one_word?(source, node.receiver, depth)
      else
        return false if node.arguments || @spelled.include?(node.name.to_s) || renamed.include?(node.name.to_s)

        found = holding(node.name.to_s).flat_map { |from| from.defs.fetch(node.name, []).map { |method| [from, method] } }
        from, method = found.first
        return false unless from && method && found.size == 1 && @hidden.include?([from.class_of(method), node.name.to_s])

        list = method.body
        list.is_a?(Prism::StatementsNode) && list.body.size == 1 && one_word?(from, list.body.first, depth + 1)
      end
    end

    # The first and the last words of a string that the text writes in parts.
    # A local gives its own where it is written once and each read of it
    # leaves the string as it is.
    #: (Source, Prism::Node?) -> [String?, String?]
    def shown(source, node)
      if node.is_a?(Prism::LocalVariableReadNode)
        scope = source.scope_of(node)
        inside = [scope] #: Array[Prism::Node]
        named = [] #: Array[Prism::Node]
        while (part = inside.pop)
          named << part if part.respond_to?(:name) && (_ = part).name == node.name && !part.is_a?(Prism::CallNode) && !part.is_a?(Prism::DefNode)
          inside.concat(part.compact_child_nodes)
        end
        writes, reads = named.partition { !_1.is_a?(Prism::LocalVariableReadNode) }
        only = writes.first
        return [nil, nil] unless writes.size == 1 && only.is_a?(Prism::LocalVariableWriteNode) && reads.all? { reads_only?(source, _1) } && !scope.slice.match?(/\b(?:binding|eval)\b/)

        node = only.value
      end
      return [nil, nil] unless node.is_a?(Prism::InterpolatedStringNode)

      first = node.parts.first
      last = node.parts.last
      [first.is_a?(Prism::StringNode) ? first.unescaped : nil, last.is_a?(Prism::StringNode) ? last.unescaped : nil]
    end

    # Whether a read of a string cannot change it: in another string, in a
    # question of a list, or as the name that a lookup takes.
    #: (Source, Prism::Node) -> bool
    def reads_only?(source, node)
      up = source.parent(node)
      return true if up.is_a?(Prism::StatementsNode) && source.parent(up).is_a?(Prism::EmbeddedStatementsNode)

      call = up.is_a?(Prism::ArgumentsNode) ? source.parent(up) : up
      call.is_a?(Prism::CallNode) && (LOOKUPS.include?(call.name) || (call.name == :include? && !up.equal?(call)))
    end

    # Whether a lookup may find a class of the family by a name of its own.
    # Ruby finds a class by a path as the last word of it, in the module that
    # the path in front names, in one that this module includes, or in one
    # that its class inherits from.
    #: ([String?, String?], Prism::Node) -> bool
    def finds_by?(shown, call)
      start, ending = shown
      if start.equal?(ONE_WORD)
        on = call.receiver if call.is_a?(Prism::CallNode) && call.name == :const_get
        return @family.names.any? { !_1.include?("::") } if on.nil? ? call.is_a?(Prism::CallNode) && call.name != :const_get : on.slice.delete_prefix("::") == "Object"

        return true
      end

      word = ending.to_s.split("::").last.to_s
      return false if ending && @last.none? { ending.include?("::") ? _1 == word : _1.end_with?(ending) }
      return true unless start&.include?("::")

      path = start[0...start.rindex("::")].to_s.delete_prefix("::")
      return true if path.empty? || !holding("const_set").empty? || path.split("::").any? { |name| holding(name).any? { |source| !source.written.fetch(name, []).empty? } }

      @family.names.any? { |name| "::#{name}".include?("::#{path}::") || other_path?(name) }
    end

    # Whether another path may lead to the module that a class is written in:
    # one through a class or a module that stands below it, or one that some
    # text makes, since it does more with the module than to write a path
    # through it.
    #: (String) -> bool
    def other_path?(name)
      space = name.split("::")[0...-1] || []
      space.each_index.any? do |at|
        whole = (space[0..at] || []).join("::")
        last = space.fetch(at)
        next true if @above.include?(whole)

        holding(last).any? do |source|
          source.constants.fetch(last, []).any? { !only_a_path?(source, _1) } || source.bodies.any? { source.name_of(_1) == whole && gives_itself?(source, _1) }
        end
      end
    end

    # Whether a constant stands as a part of a longer path, or names what a
    # `module` or a `class` opens.
    #: (Source, Prism::Node) -> bool
    def only_a_path?(source, node)
      up = source.parent(node)
      up.is_a?(Prism::ConstantPathNode) || ((up.is_a?(Prism::ClassNode) || up.is_a?(Prism::ModuleNode)) && up.constant_path.equal?(node))
    end

    # Whether the body of a module hands the module on, as `base.include(self)`.
    #: (Source, Prism::ClassNode | Prism::ModuleNode) -> bool
    def gives_itself?(source, body)
      inside = [body.body].compact #: Array[Prism::Node]
      while (part = inside.pop)
        return true if part.is_a?(Prism::SelfNode) && source.on_class?(part) && !source.parent(part).is_a?(Prism::DefNode) && !source.parent(part).is_a?(Prism::SingletonClassNode)

        inside.concat(part.compact_child_nodes) unless part.is_a?(Prism::ClassNode) || part.is_a?(Prism::ModuleNode)
      end
      false
    end

    # Whether a call on a value of the family raises, since no class of the
    # process answers the name, which a plain object then does not either, and
    # no text of the app gives one a method of it. A value that a text only may
    # give, as a class that it looks up by a name, is no value of the family
    # where the call runs.
    #: (Prism::CallNode, Symbol) -> bool
    def raises?(call, kind)
      name = call.name
      answered = @answered
      return false if answered.nil? || own?(kind, name.to_s) || brought_in?(name.to_s) || (kind == :object && !@family.alone)

      [name, :method_missing].none? do |one|
        answered.include?(one.to_s) || made?(one.to_s) || holding(one.to_s).any? { |source| source.defs.fetch(one, []).any? { |method| !elsewhere?(source, method) } }
      end
    end

    # Whether a text spells the name where a macro that this file does not know
    # may give the family a method of it: anywhere but on another class, or in a
    # call on a value, which would be followed if it were of the family.
    #: (String) -> bool
    def brought_in?(name)
      return false unless @spelled.include?(name)

      @spells[name] ||= holding(name).any? do |source|
        literals(source.tree, name).any? do |node|
          call = around(source, node)
          next true unless call.is_a?(Prism::CallNode)

          on = call.receiver
          if on && !on.is_a?(Prism::SelfNode) then constant?(on) && !on_another?(source, call)
          else !stands_outside?(source, source.def_of(call) || call)
          end
        end
      end ? :yes : :no
      @spells[name] == :yes
    end

    # What a literal is given to, itself or in a list or a hash.
    #: (Source, Prism::Node) -> Prism::Node?
    def around(source, node)
      up = source.parent(node)
      case up
      when Prism::ArrayNode, Prism::AssocNode, Prism::HashNode, Prism::KeywordHashNode, Prism::ArgumentsNode, Prism::SplatNode then around(source, up)
      else up
      end
    end

    # The symbols and the strings of a text that are the name.
    #: (Prism::Node, String) -> Array[Prism::Node]
    def literals(tree, name)
      found = [] #: Array[Prism::Node]
      pending = [tree] #: Array[Prism::Node]
      while (node = pending.pop)
        found << node if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped == name
        pending.concat(node.compact_child_nodes)
      end
      found
    end

    # Whether a macro may give a method of the name to a class that it does
    # not stand in: one that spells the name, or one whose name a value gives.
    # Code in a string counts by the word, and a module that every object
    # mixes in may bring any name.
    #: (String) -> bool
    def made?(name)
      made = makers | mixed_into_all
      made |= [nil] unless sent_modules.all? { |sent| sent && bodies.any? { _1.split("::").last == sent } }
      made.include?(nil) || made.include?(name) || @unparsed.any? { |path, text| path.match?(/:\d+\.rb\z/) && text.include?(name) }
    end

    # The names that a macro makes a method under, on a class that the text
    # does not show to be outside the family. Nil is one it computes.
    #: () -> Set[String?]
    def makers
      @makers ||= [*DEFINERS, *ClosedWorld::SENDS].flat_map do |macro|
        holding(macro.to_s).flat_map do |source|
          source.calls.fetch(macro, []).filter_map do |call|
            given = arguments(call)
            if ClosedWorld::SENDS.include?(macro)
              first, *given = given
              next unless first.is_a?(Prism::SymbolNode) && DEFINERS.include?(first.unescaped.to_sym)
            end
            next if on_another?(source, call)

            given.flat_map do |one|
              next one.elements.map { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) && PLACES.include?(_1.key.unescaped) ? "" : nil } if one.is_a?(Prism::KeywordHashNode)

              one.is_a?(Prism::SymbolNode) || one.is_a?(Prism::StringNode) ? [one.unescaped] : [nil]
            end
          end
        end
      end.flatten.to_set
    end

    # Whether a macro stands in the body of a class outside the family, or is
    # called on one by its name.
    #: (Source, Prism::Node) -> bool
    def on_another?(source, call)
      on = call.receiver if call.is_a?(Prism::CallNode)
      if on && constant?(on)
        name = on.slice.delete_prefix("::")
        return !EVERYONE.include?(name) && !named?(source, on) && holding(name.split("::").last.to_s).all? { _1.written.fetch(name.split("::").last.to_s, []).empty? }
      end
      (on.nil? || on.is_a?(Prism::SelfNode)) && stands_outside?(source, call)
    end

    # Whether a node stands in a body that says nothing of the family: of a
    # class outside it, or of a module that none of its classes mixes in and
    # no text mixes into every object. A concern's blocks count with it.
    #: (Source, Prism::Node) -> bool
    def stands_outside?(source, node)
      while (up = source.parent(node))
        case up
        when Prism::ClassNode then return !EVERYONE.include?(source.name_of(up)) && !@family.names.include?(source.name_of(up))
        when Prism::ModuleNode
          name = source.name_of(up)
          return !EVERYONE.include?(name) && !@family.names.include?(name) && !mixes?(name)
        when Prism::BlockNode
          run = source.parent(up)
          return false unless run.is_a?(Prism::CallNode)
          # A class with no name is its own; one below the family is handed out.
          return true if MADE.include?([run.receiver&.slice.to_s.delete_prefix("::"), run.name])
          return false unless run.receiver.nil? && CONCERNS.include?(run.name) && source.parent(source.parent(run) || run).is_a?(Prism::ModuleNode)
        when Prism::LambdaNode, Prism::DefNode then return false
        when Prism::SingletonClassNode
          on = up.expression
          return !EVERYONE.include?(on.slice.delete_prefix("::")) && !named?(source, on) if constant?(on)
          return true unless on.is_a?(Prism::SelfNode)
        end
        node = up
      end
      false
    end

    # Whether a value of the family may have what a module gives: the boot
    # mixed it, or one that it holds, into a class of the family, or some text
    # mixes it into what is no class of its own body.
    #: (String) -> bool
    def mixes?(name)
      family = @family.names.flat_map { @mixed.fetch(_1, Set.new).to_a }
      last = name.split("::").last.to_s
      carried = [last, *@mixed.filter_map { |one, all| one.split("::").last if all.include?(name) }]
      return true if family.any? { _1 == name || _1.start_with?("#{name}::") || name.start_with?("#{_1}::") } || sent_modules.include?(nil) || sent_modules.include?(last)

      %i[include prepend extend].any? do |mixer|
        holding(mixer.to_s).any? do |source|
          source.calls.fetch(mixer, []).any? do |call|
            given = modules(call)
            next false unless given.any? { !constant?(_1) || carried.include?(_1.slice.split("::").last) }
            next false if given.all?(Prism::SelfNode) && call.receiver.nil? && source.class_of(call) != name

            !on_a_class?(source, call)
          end
        end
      end
    end

    # Whether a call stands in the block of a load hook, which runs on what a
    # library hands it. One of the family that the app hands to
    # `run_load_hooks` is given to a library there.
    #: (Source, Prism::CallNode) -> bool
    def hooked?(source, call)
      block = source.parent(source.parent(call) || call)
      run = block.is_a?(Prism::BlockNode) ? source.parent(block) : nil
      run.is_a?(Prism::CallNode) && run.name == :on_load && run.receiver&.slice.to_s.delete_prefix("::") == "ActiveSupport"
    end

    # Whether a mixer runs on one class or module that the text names, outside
    # the family: in its body, or on its constant.
    #: (Source, Prism::CallNode) -> bool
    def on_a_class?(source, call)
      on = call.receiver
      on = on.receiver if on.is_a?(Prism::CallNode) && on.name == :singleton_class && on.arguments.nil?
      return !EVERYONE.include?(on.slice.delete_prefix("::")) && !named?(source, on) if on && constant?(on)
      return true if on.nil? && hooked?(source, call)
      return false unless on.nil? || on.is_a?(Prism::SelfNode)

      around = source.class_of(call)
      source.def_of(call).nil? && !EVERYONE.include?(around) && !@family.names.include?(around)
    end

    # The names that a library's module brings to every object, where a text
    # mixes it into Object, as `include FileUtils` at the top of a script does.
    # Nil stands for a module whose names nobody knows. One of the app's shows
    # its defs in the texts. A script that asks for gems of its own runs none
    # of the app's code.
    #: () -> Set[String?]
    def mixed_into_all
      no_name = [] #: Array[String?]
      @mixed_into_all ||= %i[include prepend extend].flat_map do |name|
        holding(name.to_s).flat_map do |source|
          source.calls.fetch(name, []).flat_map do |call|
            next no_name if !into_all?(source, call) || !call.is_a?(Prism::CallNode) || (name == :extend && source.class_of(call).empty? && call.receiver.nil?) || source.calls.key?(:gemfile)

            modules(call).flat_map do |mixed|
              written = mixed.slice.delete_prefix("::")
              bodies.any? { _1 == written || _1.end_with?("::#{written}") } ? [] : BROUGHT.fetch(written, [nil])
            end
          end
        end
      end.to_set
    end

    # Whether a def gives its method to a class outside the family, or to one
    # object. One of the family that a text gives a method so is handed out.
    #: (Source, Prism::DefNode) -> bool
    def elsewhere?(source, method)
      on = method.receiver
      return !constant?(on) || !EVERYONE.include?(on.slice.delete_prefix("::")) && !named?(source, on) if on && !on.is_a?(Prism::SelfNode)

      stands_outside?(source, method)
    end

    # What self does in a body of the family.
    #: (Source, Prism::ClassNode | Prism::ModuleNode) -> void
    def body(source, node)
      if node.is_a?(Prism::ClassNode) && (above = node.superclass) && above.is_a?(Prism::CallNode) && !%w[Struct Data].include?(above.receiver&.slice.to_s.delete_prefix("::"))
        handed(source, node, "derives it from a computed class")
      end
      handed(source, node, "derives it from a class made with a block") if node.is_a?(Prism::ClassNode) && (above = node.superclass).is_a?(Prism::CallNode) && above.block
      if @family.module && extends_itself?(node)
        @itself = true
        @found = @found.with(objects: true)
      end
      pending = [node.body].compact #: Array[Prism::Node]
      while (part = pending.pop)
        next if part.is_a?(Prism::ClassNode) || part.is_a?(Prism::ModuleNode)

        kind = source.on_class?(part) ? :class : :object
        # An object of what mixes a module in is not the module's. Where a
        # module extends itself, its methods run on it.
        kind = :class if @itself
        unless @family.module && kind == :object
          push(source, part, kind) if part.is_a?(Prism::SelfNode) && !source.parent(part).is_a?(Prism::DefNode) && !source.parent(part).is_a?(Prism::SingletonClassNode)
          called(source, part, kind) if part.is_a?(Prism::CallNode) && part.receiver.nil?
        end
        pending.concat(part.compact_child_nodes)
      end
    end

    #: (Prism::ClassNode | Prism::ModuleNode) -> bool
    def extends_itself?(node)
      list = node.body
      list.is_a?(Prism::StatementsNode) && list.body.any? { _1.is_a?(Prism::CallNode) && _1.name == :extend && _1.receiver.nil? && _1.arguments&.arguments&.all?(Prism::SelfNode) }
    end

    # Whether the app gives the value a method of the name.
    #: (Symbol, String) -> bool
    def own?(kind, name)
      (kind == :object ? @family.objects : @family.classes).include?(name) || (@itself && @family.objects.include?(name))
    end

    #: (Source, Prism::Node, Symbol) -> void
    def push(source, node, kind)
      return if @family.thrown && kind == :object

      kinds = (@seen[node] ||= [])
      return if kinds.include?(kind)

      kinds << kind
      @todo << [source, node, kind]
    end

    # Where the value of a node goes.
    #: (Source, Prism::Node, Symbol) -> void
    def place(source, node, kind)
      up = source.parent(node)
      case up
      when nil, Prism::ProgramNode, Prism::EmbeddedStatementsNode, Prism::DefinedNode, Prism::ConstantPathNode then nil
      when Prism::SplatNode
        # `rescue *REFUSALS` compares what was raised with each of a list.
        handed(source, node, "puts it behind a splat") unless source.parent(up).is_a?(Prism::RescueNode) && kind == :classes
      # A class below it is of the family.
      when Prism::ClassNode, Prism::ModuleNode then nil
      when Prism::SingletonClassNode then (handed(source, up, "opens its singleton class") if up.expression.equal?(node) && !constant?(node))
      when Prism::DefNode
        handed(source, up, "gives it a method of its own") if up.receiver.equal?(node)
        returned(source, up, kind)
      when Prism::BlockNode then of_block(source, up, kind)
      when Prism::LambdaNode then handed(source, node, "gives it from a lambda")
      when Prism::InNode then ((case_of = source.parent(up)) && push(source, case_of, kind) if up.statements.equal?(node))
      # A pattern asks for the parts of its value (WALKED).
      when Prism::CaseMatchNode
        return push(source, up, kind) unless up.predicate.equal?(node)

        handed(source, node, "names it in a pattern") if up.conditions.any? { _1.is_a?(Prism::InNode) && binds?(_1.pattern) }
      when Prism::MatchRequiredNode, Prism::MatchPredicateNode
        handed(source, node, "names it in a pattern") if up.value.equal?(node) && binds?(up.pattern)
      when Prism::StatementsNode
        place(source, up, kind) if up.body.last.equal?(node)
      when Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::RescueModifierNode, Prism::AndNode, Prism::OrNode then push(source, up, kind)
      when Prism::RescueNode then (push(source, up, kind) if up.statements.equal?(node))
      when Prism::IfNode, Prism::UnlessNode then (push(source, up, kind) unless up.predicate.equal?(node))
      when Prism::WhileNode, Prism::UntilNode, Prism::EnsureNode then nil
      when Prism::WhenNode
        if up.statements.equal?(node) then (case_of = source.parent(up)) && push(source, case_of, kind)
        elsif kind == :object then handed(source, node, "compares a value with it")
        end
      when Prism::CaseNode
        up.predicate.equal?(node) ? tested(source, up) : push(source, up, kind)
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
        local(source, up, up.name, kind)
        push(source, up, kind)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
           Prism::ClassVariableWriteNode, Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode,
           Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode
        variable(up.name, kind)
        push(source, up, kind)
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
        constant(up.name.to_s, kind)
        push(source, up, kind)
      when Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode then local(source, up, up.name, kind)
      when Prism::ArgumentsNode then jumps(source, up, kind) || argument(source, node, kind)
      when Prism::ArrayNode
        # `@room, @import = room, import`
        return target(source, up, node, kind) if source.parent(up).is_a?(Prism::MultiWriteNode)

        push(source, up, LISTS.fetch(kind) { handed(source, node, "puts it in a list of lists") })
      when Prism::KeywordHashNode, Prism::AssocNode then argument(source, node, kind)
      when Prism::CallNode, Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode
        handed(source, node, "writes it to another object") unless up.receiver.equal?(node)
        called(source, up, kind)
      else handed(source, node, "puts it in a #{up.class.name.to_s.split("::").last.to_s.delete_suffix("Node")}")
      end
    end

    # `return it` and its like.
    #: (Source, Prism::ArgumentsNode, Symbol) -> bool
    def jumps(source, list, kind)
      up = source.parent(list)
      case up
      when Prism::ReturnNode
        method = source.def_of(up) || handed(source, up, "returns it from no method")
        handed(source, up, "returns it in a list") if list.arguments.size > 1
        returned(source, method, kind)
      when Prism::NextNode, Prism::BreakNode then handed(source, up, "gives it from a block")
      else return false
      end
      true
    end

    # What a case tests its value with: a class, a literal.
    #: (Source, Prism::CaseNode) -> void
    def tested(source, node)
      plain = node.conditions.all? do |each|
        each.is_a?(Prism::WhenNode) && each.conditions.all? do |test|
          next compares?(test) if test.is_a?(Prism::ConstantReadNode) || test.is_a?(Prism::ConstantPathNode)

          [Prism::NilNode, Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode].any? { test.is_a?(_1) }
        end
      end
      handed(source, node, "compares it with a value") unless plain
    end

    # Whether a constant of a case is a class that tests a value with Ruby's
    # own `===`, and no lambda or the like that the text puts in it.
    #: (Prism::ConstantReadNode | Prism::ConstantPathNode) -> bool
    def compares?(constant)
      name = constant.name.to_s
      holding("===").none? { _1.defs.key?(:===) } && !renamed.include?("===") && holding(name).all? { _1.written.fetch(name, []).empty? }
    end

    # Whether a pattern writes a local, which may be the whole value, or hands
    # the value to the `===` of a constant that is not Ruby's.
    #: (Prism::Node) -> bool
    def binds?(pattern)
      return !compares?(pattern) if pattern.is_a?(Prism::ConstantReadNode) || pattern.is_a?(Prism::ConstantPathNode)

      pattern.is_a?(Prism::LocalVariableTargetNode) || pattern.is_a?(Prism::PinnedVariableNode) || pattern.is_a?(Prism::PinnedExpressionNode) || pattern.compact_child_nodes.any? { binds?(_1) }
    end

    # What a multiple write with a value for each name writes the value to.
    #: (Source, Prism::ArrayNode, Prism::Node, Symbol) -> void
    def target(source, list, node, kind)
      write = source.parent(list)
      return unless write.is_a?(Prism::MultiWriteNode)

      plain = write.rest.nil? && write.rights.empty? && write.lefts.size == list.elements.size && list.elements.none?(Prism::SplatNode)
      taken = plain ? write.lefts[list.elements.index { _1.equal?(node) }.to_i] : nil
      case taken
      when Prism::InstanceVariableTargetNode then variable(taken.name, kind)
      when Prism::LocalVariableTargetNode then local(source, taken, taken.name, kind)
      end
      handed(source, node, "writes it with others") unless taken.is_a?(Prism::InstanceVariableTargetNode) || taken.is_a?(Prism::LocalVariableTargetNode)
      push(source, write, LISTS.fetch(kind) { handed(source, node, "puts it in a list of lists") })
    end

    #: (Source, Prism::Node, Symbol, Symbol) -> void
    def local(source, node, name, kind)
      scope = source.scope_of(node)
      code = scope.slice
      handed(source, node, "keeps it where a binding may read it") if code.match?(/\b(?:binding|local_variable_get|local_variables|eval)\b/)
      pending = [scope] #: Array[Prism::Node]
      while (part = pending.pop)
        push(source, part, kind) if part.is_a?(Prism::LocalVariableReadNode) && part.name == name
        push(source, part, kind) if (part.is_a?(Prism::LocalVariableOrWriteNode) || part.is_a?(Prism::LocalVariableAndWriteNode)) && part.name == name
        handed(source, part, "passes it to super") if part.is_a?(Prism::ForwardingSuperNode)
        inner = part.is_a?(Prism::DefNode) || part.is_a?(Prism::ClassNode) || part.is_a?(Prism::ModuleNode) || part.is_a?(Prism::SingletonClassNode)
        pending.concat(inner && !part.equal?(scope) ? stood_on(part) : part.compact_child_nodes)
      end
    end

    # What a def or a body of its own scope reads of the scope around it: the
    # object that it is given to, or the class above.
    #: (Prism::Node) -> Array[Prism::Node]
    def stood_on(node)
      case node
      when Prism::DefNode then [node.receiver].compact
      when Prism::SingletonClassNode then [node.expression]
      when Prism::ClassNode then [node.superclass, node.constant_path].compact
      else []
      end
    end

    # A variable of an object counts by its name on every object, and a view
    # reads the ones of its controller.
    #: (Symbol, Symbol) -> void
    def variable(name, kind)
      return unless @names.add?([:variable, name.to_s, kind])

      unparsed(name.to_s)
      holding(name.to_s).each { |source| source.reads.fetch(name, []).each { push(source, _1, kind) } }
      holding("instance_variable").each do |source|
        source.calls.fetch(:instance_variables, []).each { handed(source, _1, "asks for the variables of an object") }
        [*source.calls[:instance_variable_get], *source.calls[:remove_instance_variable]].each do |call|
          first = call.is_a?(Prism::CallNode) ? call.arguments&.arguments&.first : nil
          handed(source, call, "reads a variable by a computed name") unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          push(source, call, kind) if (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && first.unescaped == name.to_s
        end
      end
      holding("class_variable").each do |source|
        [*source.calls[:class_variable_get], *source.calls[:remove_class_variable]].each do |call|
          first = call.is_a?(Prism::CallNode) ? call.arguments&.arguments&.first : nil
          handed(source, call, "reads a variable by a computed name") unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          push(source, call, kind) if first.unescaped == name.to_s
        end
      end
      # A reader that Ruby or Rails makes gives the same value.
      bare = name.to_s.delete("@$")
      holding(bare).each do |source|
        %i[attr_reader attr_accessor attr mattr_reader mattr_accessor cattr_reader cattr_accessor class_attribute].each do |macro|
          source.calls.fetch(macro, []).each do |call|
            next unless call.is_a?(Prism::CallNode) && (call.arguments&.arguments || []).any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && _1.unescaped == bare }

            result(source, call, source.class_of(call), bare, kind, singleton: source.on_class?(call) && call.receiver.nil? && source.parent(source.parent(call) || call).is_a?(Prism::SingletonClassNode))
          end
        end
      end
    end

    #: (String, Symbol) -> void
    def constant(name, kind)
      return unless @names.add?([:constant, name, kind])

      unparsed(name)
      # A name that no text writes may be the constant's too.
      @looked.each { |source, call, (_, ending)| push(source, call, kind) if ending.nil? || name.end_with?(ending.split("::").last.to_s) }
      holding(name).each do |source|
        raise Handed, "#{source.path} spells #{name}" if source.words.any? { _1 == name || _1.end_with?("::#{name}") }

        source.constants.fetch(name, []).each { push(source, _1, kind) }
      end
    end

    #: (String) -> void
    def unparsed(word)
      path, = @unparsed.find { |path, text| code?(path) && clean(text).match?(/(?<![\w@])#{Regexp.escape(word)}(?!\w)/) }
      raise Handed, "#{path} names #{word}, and no one reads that file" if path
    end

    # A def that gives the value.
    #: (Source, Prism::DefNode, Symbol) -> void
    def returned(source, method, kind)
      return if method.name == :initialize

      result(source, method, source.class_of(method), method.name.to_s, kind, singleton: source.on_class?(method.body || method))
    end

    # The calls of a method that gives the value. A library that calls it gets
    # the value too, so its class has to be kept, or the method private.
    #: (Source, Prism::Node, String, String, Symbol, singleton: bool) -> void
    def result(source, node, owner, name, kind, singleton:)
      return unless @names.add?([:method, "#{owner}#{singleton ? "." : "#"}#{name}", kind])

      handed(source, node, "gives it from #{name}, which Ruby calls by itself") if name.match?(WALKED) || !name.match?(/\A[a-z_]\w*[?!]?\z/)
      handed(source, node, "gives it from #{name}, which a text names") if @spelled.include?(name)
      @found.needs << [owner, name] unless @family.names.include?(owner) || @hidden.include?([owner, name])
      callers(name, owner, singleton) { |from, call| push(from, call, kind) }
      holding(name).each do |from|
        from.defs.fetch(name.to_sym, []).each do |method|
          supers(method) { push(from, _1, kind) }
        end
      end
    end

    # Whether a call on self runs a method of the class around it, and not the
    # one of the owner. No class of the app stands below it, so its self is
    # an object of its own.
    #: (Source, Prism::Node, String, String) -> bool
    def answers_itself?(source, call, name, owner)
      around = source.class_of(call)
      return false if around.empty? || around == owner || @above.include?(around)

      up = source.parent(call) #: Prism::Node?
      until up.nil?
        break if up.is_a?(Prism::DefNode)
        return false if up.is_a?(Prism::BlockNode) && !((run = source.parent(up)).is_a?(Prism::CallNode) && ITERATORS.include?(run.name))

        above = source.parent(up)
        return false if above.nil?

        up = above
      end
      return false if up.nil?

      source.defs.fetch(name.to_sym, []).any? { source.class_of(_1) == around && source.on_class?(_1.body || _1) == source.on_class?(call) }
    end

    # The calls of the name that may run a method of the owner. Where the
    # owner is of the family, they are the ones on a value that is followed.
    #: (String, String, bool) { (Source, Prism::Node) -> void } -> void
    def callers(name, owner, singleton, &found)
      if @family.names.include?(owner)
        at = [singleton || @itself ? :class : :object, name.to_sym] #: [Symbol, Symbol]
        (@given[at] ||= []) << found
        @called.fetch(at, []).dup.each { |source, call| found.call(source, call) }
        return
      end

      unparsed(name) if @unparsed.any? { |path, _| path.end_with?(".erb", ".haml", ".slim", ".rb") }
      last = owner.split("::").last.to_s
      own = @hidden.include?([owner, name])
      if own
        computed(singleton ? last : nil) do |source, call|
          found.call(source, call) unless apart?(source, call, owner)
        end
      end
      holding(name).each do |source|
        source.calls.fetch(name.to_sym, []).each do |call|
          receiver = call.receiver
          next if receiver && constant?(receiver) && no_name_of?(receiver, owner)
          # `module_function` hides a method on what mixes the module in alone.
          next if own && receiver && !receiver.is_a?(Prism::SelfNode) && !constant?(receiver)
          next if (receiver.nil? || receiver.is_a?(Prism::SelfNode)) && answers_itself?(source, call, name, owner)

          found.call(source, call)
        end
      end
    end

    # Whether a constant names a class or a module of the app that has no method
    # of the owner, or one of a library. One that a text writes may hold any
    # object.
    #: (Prism::Node, String) -> bool
    def no_name_of?(node, owner)
      written = node.slice.delete_prefix("::")
      last = written.split("::").last.to_s
      return false if holding(last).any? { _1.written.key?(last) }

      bodies.none? { |name| (name == written || name.end_with?("::#{written}")) && (name == owner || !@mixed.key?(name) || @mixed.fetch(name).include?(owner)) }
    end

    # Whether a call on self runs on nothing that has a method of the owner: no
    # class of the app has both the owner and what the call stands in.
    #: (Source, Prism::Node, String) -> bool
    def apart?(source, call, owner)
      around = source.class_of(call)
      return false unless call.is_a?(Prism::CallNode)
      return false unless (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && @mixed.key?(around) && @mixed.key?(owner) && around != owner

      node = call #: Prism::Node
      while (up = source.parent(node)) && !(up.is_a?(Prism::ClassNode) || up.is_a?(Prism::ModuleNode))
        if up.is_a?(Prism::LambdaNode) then return false
        elsif up.is_a?(Prism::BlockNode)
          run = source.parent(up)
          return false unless run.is_a?(Prism::CallNode) && (ITERATORS.include?(run.name) || (run.receiver.nil? && (CONCERNS.include?(run.name) || run.name == :define_method)))
        end
        node = up
      end
      [around, owner].none? { mixed_late?(_1) } && @mixed.none? { |name, all| (all.include?(around) || name == around) && (all.include?(owner) || name == owner) }
    end

    # Whether a text mixes a module into something that is no class or module
    # that the text names.
    #: (String) -> bool
    def mixed_late?(name)
      last = name.split("::").last.to_s
      %i[include prepend extend].any? do |mixer|
        holding(mixer.to_s).any? do |source|
          source.calls.fetch(mixer, []).any? do |call|
            given = modules(call)
            on = call.receiver if call.is_a?(Prism::CallNode)
            given.any? { !constant?(_1) && !_1.is_a?(Prism::SelfNode) || (constant?(_1) && _1.slice.split("::").last == last) } &&
              (on || source.def_of(call) || source.block(call) || source.class_of(call).empty?)
          end
        end
      end || sent_modules.include?(nil) || sent_modules.include?(last)
    end

    # The modules, by the last part of their names, that a send of a mixer by
    # its name takes: `Object.send(:include, Zapper)`. Nil is one that the text
    # does not name.
    #: () -> Set[String?]
    def sent_modules
      @sent_modules ||= [*ClosedWorld::SENDS, *ClosedWorld::TRIES].flat_map do |name|
        holding(name.to_s).flat_map do |source|
          source.calls.fetch(name, []).flat_map do |call|
            first, *given = arguments(call)
            mixer = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
            names = %w[include prepend extend append_features extend_object].include?(mixer) ? given.map { constant?(_1) ? _1.slice.split("::").last : nil } : [] #: Array[String?]
            names
          end
        end
      end.to_set
    end

    # The sends by a name that the text does not show, which may run a private
    # method too, as public_send and try do not. A public one they run on an
    # object that its class keeps.
    # What a constant names is no object, and only of a class's own methods
    # the class, whose name is given.
    #: (String?) { (Source, Prism::Node) -> void } -> void
    def computed(last)
      %i[send __send__ method instance_method singleton_method].each do |name|
        holding(name.to_s).each do |source|
          source.calls.fetch(name, []).each do |call|
            asked = call.arguments&.arguments&.first if call.is_a?(Prism::CallNode)
            next if asked.nil? || asked.is_a?(Prism::SymbolNode) || asked.is_a?(Prism::StringNode)

            receiver = call.receiver if call.is_a?(Prism::CallNode)
            next if (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)) && receiver.slice.split("::").last != last

            handed(source, call, "takes a private method by a computed name") if ClosedWorld::METHOD_OBJECTS.include?(name)
            yield source, call
          end
        end
      end
    end

    #: (Prism::DefNode) { (Prism::Node) -> void } -> void
    def supers(method)
      pending = [method.body].compact #: Array[Prism::Node]
      while (part = pending.pop)
        yield part if part.is_a?(Prism::SuperNode) || part.is_a?(Prism::ForwardingSuperNode)
        pending.concat(part.compact_child_nodes) unless part.is_a?(Prism::DefNode)
      end
    end

    # What the block of a call gives.
    #: (Source, Prism::BlockNode, Symbol) -> void
    def of_block(source, block, kind)
      call = source.parent(block)
      name = call.is_a?(Prism::CallNode) ? call.name : nil
      return if name && call.is_a?(Prism::CallNode) && DROPPED.include?(name) && !app_answers?(source, call) && !(name.start_with?("each") && enumerators?)

      if name && LETS.include?(name) && call.is_a?(Prism::CallNode)
        first = call.arguments&.arguments&.first
        made = first.is_a?(Prism::SymbolNode) ? first.unescaped : "subject"
        holding(made).each { |from| from.calls.fetch(made.to_sym, []).each { push(from, _1, kind) if _1.receiver.nil? } }
        handed(source, call, "gives it to an example that does not name it") if source.words.include?("is_expected") || !source.calls.fetch(:is_expected, []).empty?
        return
      end

      if call.is_a?(Prism::CallNode) && @seen[call.receiver]&.any? { LISTS.value?(_1) }
        # The value is one that the iterator tests, or one of a new list.
        push(source, call, LISTS.fetch(kind) { handed(source, block, "puts it in a list of lists") }) if %i[map flat_map filter_map].include?(name)
        return if EACH.include?(name)
      end
      if call.is_a?(Prism::CallNode) && %i[map filter_map].include?(name) && built_in_map?(source, call)
        push(source, call, LISTS.fetch(kind) { handed(source, block, "puts it in a list of lists") })
        return
      end
      methods = call.is_a?(Prism::CallNode) ? answering(source, call) : nil
      return push(source, call, kind) if call.is_a?(Prism::CallNode) && methods.nil? && THROUGH.include?(name) && !app_answers?(source, call)

      handed(source, block, "gives it from the block of #{name || "a super"}") if methods.nil?
      methods.each do |from, method|
        handed(from, method, "hands its block on") if method.parameters&.block || method.parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode)
        supers(method) { handed(from, _1, "hands its block to a super") }
        inside(method) { handed(from, _1, "makes an enumerator of what it yields") if _1.is_a?(Prism::CallNode) && ENUMERATORS.include?(_1.name) }
        yields(method) { push(from, _1, kind) }
      end
    end

    # Built-in classes whose `map`, `filter_map`, `select`, `each`, or `freeze`
    # could alter how a collection expression's `map` / `filter_map` handles
    # block return values.
    MAP_OWNERS = (EVERYONE | %w[Array Enumerable Range Hash]).freeze #: Set[String]
    MAP_CHAIN_METHODS = %i[map collect filter_map select filter reject].freeze #: Array[Symbol]
    MAP_ARRAY_METHODS = %i[map collect filter_map].freeze #: Array[Symbol]
    MAP_DEFINERS = %i[define_method alias_method redefine_method define_singleton_method redefine_singleton_method
                      remove_method undef_method def_delegator def_delegators delegate
                      def_instance_delegator def_instance_delegators def_single_delegator def_single_delegators
                      instance_delegate single_delegate].freeze #: Array[Symbol]
    MAP_SENSITIVE = %w[define_method redefine_method alias_method define_singleton_method redefine_singleton_method
                       remove_method undef_method def_delegator def_delegators delegate
                       def_instance_delegator def_instance_delegators def_single_delegator def_single_delegators
                       instance_delegate single_delegate eval class_eval module_eval instance_eval
                       class_exec module_exec instance_exec send public_send __send__
                       include prepend extend prepend_features append_features extend_object
                       using refine const_set remove_const stub_const].to_set.freeze #: Set[String]

    # Whether `call` is Ruby's own `map` / `filter_map` on a built-in
    # collection literal, a frozen literal constant, `Array(x)` (with no Array
    # subclass), or a `filter_map` / `select` / `filter` / `reject` / `map`
    # chain over one, with no override, unknown-owner def/mixin, refinement,
    # or dynamic redefinition.
    #: (Source, Prism::CallNode) -> bool
    def built_in_map?(source, call)
      return false unless call.arguments.nil? && call.call_operator != "&."

      kind = built_in_collection_kind(source, call.receiver)
      return false unless kind
      return false if collection_method_altered?(call.name)
      return false if kind != :array && collection_method_altered?(:each)

      true
    end

    # Return `:array`, `:enumerable`, or nil depending on whether a node
    # definitely evaluates to a built-in Array, Range, or Hash.
    #: (Source, Prism::Node?, ?Set[String]) -> Symbol?
    def built_in_collection_kind(source, node, seen = Set.new)
      return nil unless node

      case node
      when Prism::ArrayNode
        :array
      when Prism::RangeNode, Prism::HashNode
        :enumerable
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? built_in_collection_kind(source, body.body.first, seen) : nil
      when Prism::CallNode
        if node.name == :freeze && node.arguments.nil? && node.block.nil? && node.call_operator != "&."
          return nil if collection_method_altered?(:freeze)

          built_in_collection_kind(source, node.receiver, seen)
        elsif node.name == :Array && (node.receiver.nil? || %w[Kernel ::Kernel].include?(node.receiver.slice)) &&
              node.block.nil? && node.call_operator != "&." && (node.arguments&.arguments || []).size == 1
          return nil if collection_method_altered?(:Array) || array_subclass_present?

          :array
        elsif MAP_CHAIN_METHODS.include?(node.name) && node.arguments.nil? && node.call_operator != "&." && !node.block.nil?
          parent_kind = built_in_collection_kind(source, node.receiver, seen) or return nil
          return nil if collection_method_altered?(node.name)
          return nil if parent_kind != :array && collection_method_altered?(:each)

          MAP_ARRAY_METHODS.include?(node.name) ? :array : parent_kind
        end
      when Prism::ConstantReadNode
        name = node.name.to_s
        return nil if name.empty? || seen.include?(name) || constant_mutated?(name)
        return nil if collection_module_defs.key?(name)

        writes = (@cached_constants ||= constant_values)[name]
        return nil if writes.nil? || writes.empty? || writes.any?(&:nil?)

        next_seen = seen | [name]
        kinds = writes.map { |value| frozen_collection_kind(source, value, next_seen) }
        return nil if kinds.any?(&:nil?)

        kinds.all?(:array) ? :array : :enumerable
      else
        nil
      end
    end

    # Require constant collection values to be explicitly frozen so `extend`
    # cannot alter them through any alias or helper method.
    #: (Source, Prism::Node?, Set[String]) -> Symbol?
    def frozen_collection_kind(source, node, seen)
      return nil unless node

      case node
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? frozen_collection_kind(source, body.body.first, seen) : nil
      when Prism::CallNode
        return nil unless node.name == :freeze && node.arguments.nil? && node.block.nil? && node.call_operator != "&."
        return nil if collection_method_altered?(:freeze)

        built_in_collection_kind(source, node.receiver, seen)
      when Prism::ConstantReadNode
        built_in_collection_kind(source, node, seen)
      else
        nil
      end
    end

    # Strip parens, leading `::`, and leading `Object::` prefixes from a constant expression.
    #: (Prism::Node?) -> String?
    def unwrapped_const_name(node)
      return nil unless node

      while node.is_a?(Prism::ParenthesesNode)
        body = node.body
        return nil unless body.is_a?(Prism::StatementsNode) && body.body.one?

        node = body.body.first
      end
      return nil unless node && constant?(node)

      node.slice.delete_prefix("::").sub(/\A(?:Object::)+/, "")
    end

    # Collect all ClassNode and ModuleNode definitions keyed by short name.
    #: () -> Hash[String, Array[[String, Prism::Node]]]
    def collection_module_defs
      @module_defs ||= begin
        found = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[[String, Prism::Node]]]
        @texts.each do |path, text|
          stack = Elsewhere.trees(path, text).map { [_1, ""] } #: Array[[Prism::Node, String]]
          until stack.empty?
            pair = stack.pop or next
            node, outer = pair
            inner = outer
            if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
              raw = node.constant_path.slice.delete_prefix("::")
              full = outer.empty? || node.constant_path.slice.start_with?("::") ? raw : "#{outer}::#{raw}"
              short = full.split("::").last.to_s
              found[short] << [full, node] unless short.empty?
              inner = full
            end
            node.compact_child_nodes.each { stack << [_1, inner] }
          end
        end
        found
      end
    end

    # Collect all `undef` target names across @texts, plus whether any target is dynamic.
    #: () -> [Set[String], bool]
    def undef_targets
      @undef_names ||= begin
        names = Set.new #: Set[String]
        dynamic = false
        @texts.each do |path, text|
          stack = Elsewhere.trees(path, text)
          until stack.empty?
            node = stack.pop or next
            if node.is_a?(Prism::UndefNode)
              node.names.each do |entry|
                if entry.is_a?(Prism::SymbolNode)
                  names << entry.unescaped
                else
                  dynamic = true
                end
              end
            end
            stack.concat(node.compact_child_nodes)
          end
        end
        [names, dynamic]
      end
    end

    # Whether any class in the texts inherits from Array (or creates a class
    # via `Class.new(Array)` or a dynamic superclass), which `Array(x)` returns
    # unchanged.
    #: () -> bool
    def array_subclass_present?
      if @array_subclass.nil?
        found = false
        @texts.each do |path, text|
          nodes = Elsewhere.trees(path, text)
          nodes.each do |node|
            nodes.concat(node.compact_child_nodes)
            case node
            when Prism::ClassNode
              sup = node.superclass
              if sup
                data_or_struct = sup.is_a?(Prism::CallNode) &&
                                 %i[define new].include?(sup.name) &&
                                 sup.receiver &&
                                 %w[Data ::Data Struct ::Struct].include?(unwrapped_const_name(sup.receiver))
                next if data_or_struct

                name = unwrapped_const_name(sup)
                found = true if name.nil? || name == "Array" || name.split("::").last == "Array" || (@cached_constants ||= constant_values).key?(name.split("::").last)
              end
            when Prism::CallNode
              if node.name == :new && node.receiver
                recv_name = unwrapped_const_name(node.receiver)
                if recv_name == "Class" || recv_name&.split("::")&.last == "Class"
                  first = node.arguments&.arguments&.first
                  if first
                    arg_name = unwrapped_const_name(first)
                    found = true if arg_name.nil? || arg_name == "Array" || arg_name.split("::").last == "Array" || (@cached_constants ||= constant_values).key?(arg_name.split("::").last)
                  end
                end
              end
            end
          end
        end
        @array_subclass = found ? :yes : :no
      end
      @array_subclass == :yes
    end

    # Whether any constant matching a built-in collection owner is reassigned
    # or referenced in a constant alias (e.g. `List = Array`, `List = Object::Array`,
    # `List = (Array)`, or `A, B = Array, Hash`).
    #: () -> bool
    def map_owner_reassigned?
      if @map_owner_reassigned.nil?
        values = (@cached_constants ||= constant_values)
        found = values.key?(nil)
        found ||= values.any? do |name, writes|
          next false unless name

          MAP_OWNERS.include?(name) || writes.any? do |w|
            next true if w.nil?

            const = unwrapped_const_name(w)
            const && (MAP_OWNERS.include?(const) || MAP_OWNERS.include?(const.split("::").last.to_s))
          end
        end
        @map_owner_reassigned = found ? :yes : :no
      end
      @map_owner_reassigned == :yes
    end

    # Whether a constant may have been altered by const_set, remove_const, or stub_const.
    # Unfrozen constants are already rejected by `frozen_collection_kind`.
    #: (String) -> bool
    def constant_mutated?(name)
      return true if (@cached_constants ||= constant_values).key?(nil)
      return true if holding("stub_const").any? { |src| !src.calls.fetch(:stub_const, []).empty? }
      return true if holding("remove_const").any? { |src| !src.calls.fetch(:remove_const, []).empty? }

      name.empty?
    end

    # Whether a module mixed in by `call` is uniquely defined in `@texts` and
    # neither defines `method` nor uses `undef`, `alias`, receiver defs, or
    # sensitive definers/mixins.
    #: (Source, Prism::CallNode, Symbol) -> bool
    def safe_mixin_for?(_source, call, method)
      return false if call.block

      args = call.arguments&.arguments || []
      return false if args.empty?

      all_defs = collection_module_defs
      args.all? do |arg|
        full = unwrapped_const_name(arg) or next false
        mod_name = full.split("::").last.to_s
        next false if mod_name.empty?

        entries = all_defs[mod_name]
        next false unless entries.size == 1

        entry_full, mod_node = entries.first
        next false unless entry_full == full && (mod_node.is_a?(Prism::ModuleNode) || mod_node.is_a?(Prism::ClassNode))

        bad_inside = false
        pending = mod_node.compact_child_nodes
        until pending.empty?
          inner = pending.pop or next
          if inner.is_a?(Prism::DefNode) && (inner.name == method || !inner.receiver.nil?)
            bad_inside = true
          elsif inner.is_a?(Prism::CallNode) && MAP_SENSITIVE.include?(inner.name.to_s)
            concern_extend = inner.name == :extend && inner.receiver.nil? && inner.block.nil? &&
                             (inner.arguments&.arguments || []).size == 1 &&
                             %w[ActiveSupport::Concern ::ActiveSupport::Concern].include?(inner.arguments&.arguments&.first&.slice)
            bad_inside = true unless concern_extend
          elsif inner.is_a?(Prism::AliasMethodNode) || inner.is_a?(Prism::UndefNode)
            bad_inside = true
          end
          pending.concat(inner.compact_child_nodes) unless inner.is_a?(Prism::DefNode)
        end
        !bad_inside
      end
    end

    # Whether the app may override or redefine `method` (`:map`, `:filter_map`,
    # `:select`, `:each`, `:freeze`, `:Array`, etc.) on a built-in collection
    # class or via an unknown owner / mixin / dynamic definer.
    #: (Symbol) -> bool
    def collection_method_altered?(method)
      return @collection_map_safe.fetch(method) if @collection_map_safe.key?(method)

      target = method.to_s
      undefs, dyn_undef = undef_targets
      bad = map_owner_reassigned? || dyn_undef || undefs.include?(target) ||
            renamed.include?(target) || renamed.any? { MAP_SENSITIVE.include?(_1) }
      bad ||= %i[prepend_features append_features extend_object].any? do |hook|
        holding(hook.to_s).any? { |src| !src.calls.fetch(hook, []).empty? }
      end
      bad ||= holding(target).any? do |src|
        src.defs.fetch(method, []).any? do |defn|
          owner = src.class_of(defn)
          short = owner&.split("::")&.last.to_s
          method == :Array || !defn.receiver.nil? ||
            owner.nil? || owner.empty? || MAP_OWNERS.include?(owner) || MAP_OWNERS.include?(short) ||
            loose_body?(src, defn) || (@cached_constants ||= constant_values).key?(short)
        end
      end
      bad ||= %i[include prepend extend].any? do |mixin|
        holding(mixin.to_s).any? do |src|
          src.calls.fetch(mixin, []).any? do |call|
            next false unless call.is_a?(Prism::CallNode)

            owner = call.receiver ? unwrapped_const_name(call.receiver) : src.class_of(call)
            short = owner&.split("::")&.last.to_s
            unsafe_owner = owner.nil? || owner.empty? || loose_body?(src, call) ||
                           (@cached_constants ||= constant_values).key?(short)
            if unsafe_owner || MAP_OWNERS.include?(owner) || MAP_OWNERS.include?(short)
              !safe_mixin_for?(src, call, method)
            else
              false
            end
          end
        end
      end
      bad ||= holding("using").any? { |src| !src.calls.fetch(:using, []).empty? }
      bad ||= holding("refine").any? do |src|
        src.calls.fetch(:refine, []).any? do |call|
          next false unless call.is_a?(Prism::CallNode)

          arg = call.arguments&.arguments&.first
          name = unwrapped_const_name(arg)
          arg && (name.nil? || MAP_OWNERS.include?(name) || MAP_OWNERS.include?(name.split("::").last.to_s))
        end
      end
      bad ||= %i[eval class_eval module_eval instance_eval class_exec module_exec instance_exec].any? do |name|
        holding(name.to_s).any? do |src|
          src.calls.fetch(name, []).any? do |call|
            next false unless call.is_a?(Prism::CallNode)
            next true unless (call.arguments&.arguments || []).empty?

            blk = call.block
            next true if blk && !blk.is_a?(Prism::BlockNode)
            next false unless blk.is_a?(Prism::BlockNode)

            bad_blk = false
            pending = blk.compact_child_nodes
            until pending.empty?
              inner = pending.pop or next
              if inner.is_a?(Prism::DefNode) && (inner.name == method || !inner.receiver.nil?)
                bad_blk = true
              elsif inner.is_a?(Prism::CallNode) && MAP_SENSITIVE.include?(inner.name.to_s)
                bad_blk = true
              elsif inner.is_a?(Prism::AliasMethodNode) || inner.is_a?(Prism::UndefNode)
                bad_blk = true
              end
              pending.concat(inner.compact_child_nodes)
            end
            bad_blk
          end
        end
      end
      bad ||= MAP_DEFINERS.any? do |name|
        holding(name.to_s).any? do |src|
          src.calls.fetch(name, []).any? do |call|
            next false unless call.is_a?(Prism::CallNode)

            args = call.arguments&.arguments || []
            args.any? do |arg|
              if arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)
                arg.unescaped == target || MAP_SENSITIVE.include?(arg.unescaped)
              elsif name == :delegate && arg.is_a?(Prism::KeywordHashNode)
                false
              else
                true
              end
            end
          end
        end
      end
      bad ||= BY_NAME.any? do |name|
        holding(name.to_s).any? do |src|
          src.calls.fetch(name, []).any? do |call|
            next false unless call.is_a?(Prism::CallNode)

            args = call.arguments&.arguments || []
            next false if args.empty?
            next true if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

            first = args.first
            if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
              MAP_SENSITIVE.include?(first.unescaped)
            else
              owner = call.receiver ? unwrapped_const_name(call.receiver) : src.class_of(call)
              !call.block.nil? || args.size > 1 ||
                owner.nil? || MAP_OWNERS.include?(owner) || MAP_OWNERS.include?(owner.split("::").last.to_s)
            end
          end
        end
      end
      @collection_map_safe[method] = bad
    end

    # Whether a text makes an enumerator of its own, whose `each` hands what
    # the block gives back.
    #: () -> bool
    def enumerators?
      @enumerators ||= !holding("Enumerator").all? { _1.constants.fetch("Enumerator", []).empty? } || ENUMERATORS.any? { |name| holding(name.to_s).any? { _1.calls.key?(name) } } ? :yes : :no
      @enumerators == :yes
    end

    # Every node of a def's body, without the defs in it.
    #: (Prism::DefNode) { (Prism::Node) -> void } -> void
    def inside(method)
      pending = [method.body].compact #: Array[Prism::Node]
      while (part = pending.pop)
        yield part
        pending.concat(part.compact_child_nodes) unless part.is_a?(Prism::DefNode)
      end
    end

    #: (Prism::DefNode) { (Prism::YieldNode) -> void } -> void
    def yields(method)
      pending = [method.body].compact #: Array[Prism::Node]
      while (part = pending.pop)
        yield part if part.is_a?(Prism::YieldNode)
        pending.concat(part.compact_child_nodes) unless part.is_a?(Prism::DefNode)
      end
    end

    # A call on the value.
    #: (Source, Prism::Node, Symbol) -> void
    def called(source, call, kind)
      index = call.is_a?(Prism::IndexOperatorWriteNode) || call.is_a?(Prism::IndexOrWriteNode) || call.is_a?(Prism::IndexAndWriteNode)
      unless call.is_a?(Prism::CallNode)
        name = index ? "[]" : (call.is_a?(Prism::CallOperatorWriteNode) || call.is_a?(Prism::CallOrWriteNode) || call.is_a?(Prism::CallAndWriteNode) ? call.read_name.to_s : "")
        handed(source, call, "calls #{name} on it") unless !LISTS.value?(kind) && own?(kind, name) && own?(kind, "#{name}=")
        [name, "#{name}="].each { @found.calls << [source.path, call.location.start_line, _1] }
        ran(source, call, kind, name.to_sym)
        return
      end

      name = call.name
      return listed(source, call, kind) if LISTS.value?(kind)

      implicit = call.receiver.nil?
      @found.calls << [source.path, call.location.start_line, name.to_s]
      if own?(kind, name.to_s) && !NOT_OWN.include?(name)
        ran(source, call, kind, name)
        return
      end
      return if STUBS.include?(name)

      if SAME.include?(name) then push(source, call, kind)
      elsif name == :tap || name == :then || name == :yield_self
        push(source, call, kind) if name == :tap
        handed(source, call, "keeps an enumerator of it") if call.block.nil?
        given(source, call, 0, nil, kind)
      elsif ClosedWorld::SENDS.include?(name) || ClosedWorld::TRIES.include?(name) || (name == :method && (implicit || kind == :object))
        # What `method(:quote)` gives runs that one method.
        first = call.arguments&.arguments&.first
        handed(source, call, "calls a method of it by a computed name") unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
        handed(source, call, "calls #{first.unescaped} on it by its name") unless own?(kind, first.unescaped)
        if name == :method
          up = source.parent(call)
          handed(source, call, "keeps a method object of it") unless up.is_a?(Prism::BlockArgumentNode) || (up.is_a?(Prism::CallNode) && up.receiver.equal?(call) && ON_METHODS.include?(up.name))
        end
        @found.named << first.unescaped
        ran(source, call, kind, first.unescaped.to_sym)
      elsif kind == :object
        if name == :class then push(source, call, :class)
        else handed(source, call, "calls #{name} on it") unless ((ASKED.include?(name) || (implicit && FUNCTIONS.include?(name))) && !reopened?(name)) || (!implicit && raises?(call, kind))
        end
      elsif name == :new || name == :allocate || name == :any_instance
        handed(source, call, "calls a new that it defines") if own?(kind, name.to_s)
        push(source, call, :object)
      elsif implicit && %i[include extend].include?(name)
        mixed = (call.arguments&.arguments || []).reject { @itself && _1.is_a?(Prism::SelfNode) }
        handed(source, call, "mixes a module into it") unless mixed.all? { MIXED.include?(_1.slice.delete_prefix("::")) }
      elsif implicit || !raises?(call, kind)
        handed(source, call, "calls #{name} on it") unless (CLASS_ASKED.include?(name) || (implicit && (FUNCTIONS.include?(name) || MACROS.include?(name)))) && !reopened?(name)
      end
    end

    # A call on a list of the values.
    #: (Source, Prism::CallNode, Symbol) -> void
    def listed(source, call, kind)
      name = call.name
      one = LISTS.key(kind) || kind
      handed(source, call, "calls #{name} on a list of it") unless EACH.include?(name) || ONE.include?(name) || SOME.include?(name) || LOOKED.include?(name) || folds?(call)
      push(source, call, one) if ONE.include?(name)
      push(source, call, kind) if SOME.include?(name)
      block = call.block
      if block.is_a?(Prism::BlockArgumentNode)
        named = block.expression
        handed(source, call, "gives it to a block that the text does not show") unless named.is_a?(Prism::SymbolNode)
        handed(source, call, "calls #{named.unescaped} on it") unless own?(one, named.unescaped) || ASKED.include?(named.unescaped.to_sym)
        @found.named << named.unescaped
        ran(source, call, one, named.unescaped.to_sym)
      elsif block
        given(source, call, FOLDS.include?(name) ? 1 : 0, nil, one)
      elsif EACH.include?(name) && !LOOKED.include?(name) && call.arguments.nil?
        handed(source, call, "keeps an enumerator of it")
      end
    end

    # Whether a call folds a list with a block, from a first value of its own.
    # The block names no more than the two values it takes.
    #: (Prism::CallNode) -> bool
    def folds?(call)
      block = call.block
      list = block.is_a?(Prism::BlockNode) ? block.parameters : nil
      FOLDS.include?(call.name) && call.arguments&.arguments&.size == 1 && list.is_a?(Prism::BlockParametersNode) && list.parameters&.requireds&.size == 2 && list.parameters&.rest.nil?
    end

    NOT_OWN = %i[new allocate]
    # A call that runs a method of the family's own.
    #: (Source, Prism::Node, Symbol, Symbol) -> void
    def ran(source, call, kind, name)
      at = [kind, name] #: [Symbol, Symbol]
      (@called[at] ||= []) << [source, call]
      @given.fetch(at, []).dup.each { _1.call(source, call) }
    end

    # The constants that a receiver is one of: itself, or for the parameter
    # of a block the ones in the list that the block runs over.
    #: (Source, Prism::Node) -> Array[String]?
    def constants_of(source, node)
      return [node.slice.delete_prefix("::")] if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
      return unless node.is_a?(Prism::ItLocalVariableReadNode) || node.is_a?(Prism::LocalVariableReadNode)

      up = source.block(node)
      return if up.nil?

      list = up.parameters
      return unless node.is_a?(Prism::ItLocalVariableReadNode) || (list.is_a?(Prism::BlockParametersNode) && (first = list.parameters&.requireds&.first).is_a?(Prism::RequiredParameterNode) && first.name == node.name && list.parameters&.requireds&.size == 1)

      call = source.parent(up)
      return unless call.is_a?(Prism::CallNode) && EACH.include?(call.name) && (made = call.receiver).is_a?(Prism::ArrayNode)

      names = made.elements.filter_map { _1.slice.delete_prefix("::") if _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }
      names if names.size == made.elements.size
    end

    # The methods of the app that a call runs, nil where that is not sure.
    #: (Source, Prism::CallNode) -> Array[[Source, Prism::DefNode]]?
    def answering(source, call)
      receiver = call.receiver
      name = call.name
      singleton = true
      owners = if receiver.nil? || receiver.is_a?(Prism::SelfNode)
                 return nil if other_self?(source, call)

                 singleton = source.on_class?(call)
                 if singleton && name == :new
                   singleton = false
                   name = :initialize
                 end
                 [source.class_of(call)]
               elsif (written = constants_of(source, receiver))
                 found = written.map { |one| holding(one.split("::").last.to_s).flat_map { |each| each.bodies.map { |body| each.name_of(body) } }.select { _1 == one || _1.end_with?("::#{one}") }.uniq }
                 return nil if found.any?(&:empty?) || written.any? { |one| holding(one.split("::").last.to_s).any? { |each| each.written.key?(one.split("::").last.to_s) } }

                 found = found.flatten.uniq

                 if name == :new
                   singleton = false
                   name = :initialize
                 end
                 found
               elsif @seen[receiver]&.any?
                 singleton = !@seen.fetch(receiver).include?(:object)
                 @family.names
               else return nil
               end
      found = holding(name.to_s).flat_map do |each|
        each.defs.fetch(name, []).filter_map do |method|
          next unless owners.include?(each.class_of(method)) && each.on_class?(method.body || method) == singleton

          pair = [each, method] #: [Source, Prism::DefNode]
          pair
        end
      end
      # Each of the classes that the constant may name has to say.
      return nil if found.empty? || (written && !(owners - found.map { |each, method| each.class_of(method) }).empty?)
      return nil if name == :initialize && holding("new").any? { |each| each.defs.fetch(:new, []).any? { |method| owners.include?(each.class_of(method)) } }
      return nil if name != :initialize && renamed.include?(name.to_s)

      # Another def of the name may answer in its place: of a class below, of
      # a module put in front, or on the class by its name.
      below = !written && owners.any? { @above.include?(_1) }
      own = found.map(&:last)
      others = holding(name.to_s).flat_map { |each| each.defs.fetch(name, []).reject { |method| own.any? { _1.equal?(method) } }.map { |method| [each, method] } }
      return nil if others.any? { |each, method| loose_body?(each, method) }
      return nil if !others.empty? && (below || others.any? { |each, method| owners.any? { |owner| in_front(owner).then { |modules| modules.include?(nil) || modules.include?(each.class_of(method).split("::").last) || (each.class_of(method).empty? && !modules.empty?) } } })
      return nil if others.any? { |each, method| (on = method.receiver) && !on.is_a?(Prism::SelfNode) && (!constant?(on) || owners.any? { |owner| owner.split("::").last == on.slice.split("::").last }) }

      found
    end

    # Whether self of a call may be another object than the one of the body
    # around it: in a block that something else may run.
    #: (Source, Prism::Node) -> bool
    def other_self?(source, call)
      node = call #: Prism::Node
      while (up = source.parent(node))
        return false if up.is_a?(Prism::DefNode) || up.is_a?(Prism::ClassNode) || up.is_a?(Prism::ModuleNode) || up.is_a?(Prism::SingletonClassNode)

        if up.is_a?(Prism::BlockNode)
          run = source.parent(up)
          return true unless run.is_a?(Prism::CallNode) && (ITERATORS.include?(run.name) || THROUGH.include?(run.name) || DROPPED.include?(run.name) || LETS.include?(run.name) || EXAMPLES.include?(run.name)) && !app_answers?(source, run)
        end
        node = up
      end
      false
    end

    # Whether a def gives its method to what the text around it does not name:
    # one in a block (`Taker.class_eval do`, `included do`, `refine Taker do`),
    # or in `class << Taker`.
    #: (Source, Prism::Node) -> bool
    def loose_body?(source, method)
      node = method #: Prism::Node
      while (up = source.parent(node))
        return false if up.is_a?(Prism::ClassNode) || up.is_a?(Prism::ModuleNode)
        return true if up.is_a?(Prism::BlockNode) || (up.is_a?(Prism::SingletonClassNode) && !up.expression.is_a?(Prism::SelfNode))

        node = up
      end
      false
    end

    #: (Prism::Node) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # The modules, by the last part of their names, that a text puts in front
    # of the class, or of a class or an object that it does not name. Nil is
    # one that the text does not name.
    #: (String) -> Set[String?]
    def in_front(owner)
      no_name = [] #: Array[String?]
      @in_front[owner] ||= %i[prepend extend].flat_map do |name|
        holding(name.to_s).flat_map do |source|
          source.calls.fetch(name, []).flat_map do |call|
            next no_name unless call.is_a?(Prism::CallNode)

            on = call.receiver
            on = on.receiver if on.is_a?(Prism::CallNode) && on.name == :singleton_class && on.receiver
            met = if on.nil? || on.is_a?(Prism::SelfNode) then name == :prepend && source.class_of(call) == owner
                  elsif constant?(on) then on.slice.split("::").last == owner.split("::").last
                  else name == :prepend || !source.class_of(call).empty?
                  end
            met ? modules(call).map { constant?(_1) ? _1.slice.split("::").last : nil } : no_name
          end
        end
      end.to_set
    end

    # The names that an alias or a macro gives a method, or takes one by. A
    # method of such a name may run with no call that spells it.
    #: () -> Set[String]
    def renamed = @renamed ||= [*holding("alias"), *RENAMES.flat_map { holding(_1.to_s) }].uniq.map(&:renamed).reduce(Set.new) { _1 | _2 }

    # Whether a body of the app may answer the call in place of the method of
    # Ruby, Rails, or a test library that the name says.
    #: (Source, Prism::CallNode) -> bool
    def app_answers?(source, call)
      return true if renamed.include?(call.name.to_s)

      on = call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode) ? source.on_class?(call) : nil
      holding(call.name.to_s).any? do |each|
        each.defs.fetch(call.name, []).any? { |method| on.nil? || each.on_class?(method.body || method) == on || EVERYONE.include?(each.class_of(method)) }
      end
    end

    # Whether the app gives every object a method of the name.
    #: (Symbol) -> bool
    def reopened?(name) = holding(name.to_s).any? { |each| each.defs.fetch(name, []).any? { EVERYONE.include?(each.class_of(_1)) && !elsewhere?(each, _1) } }

    # Whether the app has a method of the name of its own, on any class.
    #: (Symbol) -> bool
    def written?(name) = @spelled.include?(name.to_s) || holding("def ").any? { _1.defs.key?(name) }

    # A value that a call or a yield takes.
    #: (Source, Prism::Node, Symbol, ?last: bool) -> void
    def argument(source, node, kind, last: false)
      key = nil #: String?
      top = node
      up = source.parent(node)
      if up.is_a?(Prism::AssocNode)
        handed(source, node, "is a key of a hash") unless up.value.equal?(node)
        key = up.key.is_a?(Prism::SymbolNode) ? up.key.unescaped : handed(source, node, "puts it in a hash")
        top = up
        up = source.parent(up)
        handed(source, node, "puts it in a hash") unless up.is_a?(Prism::KeywordHashNode)
        top = up
        up = source.parent(up)
      end
      handed(source, node, "puts it in a list") unless up.is_a?(Prism::ArgumentsNode)
      index = up.arguments.index { _1.equal?(top) }.to_i
      handed(source, node, "passes it behind a splat") if up.arguments.first(index).any?(Prism::SplatNode)
      call = source.parent(up)
      case call
      when Prism::YieldNode
        method = source.def_of(call) || handed(source, node, "yields it from no method")
        yielded(source, method, key ? nil : index, key, kind)
      when Prism::CallNode
        return if (COMPARED.include?(call.name) && !written?(call.name) && (IDENTITY.include?(call.name) || !written?(:==)) && !(call.name.end_with?("_includes") && written?(:include?))) || (kind == :class && TOLD.include?(call.name) && !app_answers?(source, call) && described)
        return if @family.thrown && kind == :class && THROWN.include?(call.name) && !app_answers?(source, call)
        return if %i[expect allow expect_any_instance_of allow_any_instance_of].include?(call.name) && stubbed?(source, call)
        return if @itself && call.name == :extend && call.receiver.nil? && node.is_a?(Prism::SelfNode)
        return if index.zero? && stood_in(source, call, kind)

        methods = answering(source, call)
        if methods.nil?
          handed(source, node, "passes it to #{call.name}") if last || call.receiver.nil?
          @later << [source, node, kind]
          return
        end
        methods.each { |from, method| parameter(from, method, key ? nil : index, key, kind) }
      else handed(source, node, "passes it to super")
      end
    end

    # `described_class` gives the class that an example group is told, also in
    # examples of another file that the group shares.
    #: () -> true
    def described
      holding("described_class").each { |from| from.calls.fetch(:described_class, []).each { push(from, _1, :class) } }
      true
    end

    # `Cache.stubs(:current).returns(it)` and `receive(:current).and_return(it)`
    # give the value to each call of the name.
    #: (Source, Prism::CallNode, Symbol) -> bool
    def stood_in(source, call, kind)
      return false unless %i[returns and_return].include?(call.name)

      first = nil #: Prism::Node?
      chain(call.receiver) { first ||= _1.arguments&.arguments&.first if [*STUBS, :receive].include?(_1.name) }
      return false unless first.is_a?(Prism::SymbolNode)

      name = first.unescaped
      handed(source, call, "stands in for #{name}, which Ruby calls by itself") if name.match?(WALKED)
      holding(name).each { |from| from.calls.fetch(name.to_sym, []).each { push(from, _1, kind) } }
      true
    end

    # Whether `expect(X)` only says which method of it a test replaces.
    #: (Source, Prism::CallNode) -> bool
    def stubbed?(source, call)
      up = source.parent(call)
      return false unless up.is_a?(Prism::CallNode) && %i[to not_to to_not].include?(up.name)

      name = nil #: Symbol?
      chain(up.arguments&.arguments&.first) { name = _1.name }
      %i[receive have_received receive_messages].include?(name)
    end

    # The calls of a chain, the last one first.
    #: (Prism::Node?) { (Prism::CallNode) -> void } -> void
    def chain(node)
      return unless node.is_a?(Prism::CallNode)

      yield node
      chain(node.receiver) { yield _1 }
    end

    # The parameter of a def that takes the value.
    #: (Source, Prism::DefNode, Integer?, String?, Symbol) -> void
    def parameter(source, method, index, key, kind)
      list = method.parameters or handed(source, method, "takes no argument")
      if key
        taken = list.keywords.find { (_1.is_a?(Prism::RequiredKeywordParameterNode) || _1.is_a?(Prism::OptionalKeywordParameterNode)) && _1.name.to_s == key }
      else
        places = list.requireds + list.optionals
        taken = places[index.to_i] if list.posts.empty?
        if taken.nil? && list.posts.empty? && (rest = list.rest).is_a?(Prism::RestParameterNode) && (name = rest.name)
          return local(source, rest, name, LISTS.fetch(kind) { handed(source, method, "puts it in a list of lists") })
        end
      end
      handed(source, method, "takes it in a rest") unless taken.is_a?(Prism::RequiredParameterNode) || taken.is_a?(Prism::OptionalParameterNode) || taken.is_a?(Prism::RequiredKeywordParameterNode) || taken.is_a?(Prism::OptionalKeywordParameterNode)
      local(source, taken, taken.name, kind)
    end

    # What a def yields goes to the block of each call of it.
    #: (Source, Prism::DefNode, Integer?, String?, Symbol) -> void
    def yielded(source, method, index, key, kind)
      owner = source.class_of(method)
      name = method.name.to_s
      singleton = source.on_class?(method.body || method)
      return unless @names.add?([:yield, "#{owner}#{singleton ? "." : "#"}#{name}", kind])

      handed(source, method, "yields it from #{name}, which a text names") if @spelled.include?(name) || !name.match?(/\A[a-z_]\w*[?!]?\z/)
      @found.needs << [owner, name] unless @family.names.include?(owner) || @hidden.include?([owner, name])
      inside(method) { handed(source, _1, "makes an enumerator of what it yields") if _1.is_a?(Prism::CallNode) && ENUMERATORS.include?(_1.name) }
      callers(name, owner, singleton) do |from, call|
        given(from, call, index, key, kind) if call.is_a?(Prism::CallNode)
      end
      holding(name).each { |from| from.defs.fetch(method.name, []).each { |each| supers(each) { |node| handed(from, node, "hands a block to a super that yields it") } } }
    end

    # The parameter of the block that a call passes.
    #: (Source, Prism::CallNode, Integer?, String?, Symbol) -> void
    def given(source, call, index, key, kind)
      block = call.block or return
      handed(source, call, "yields it to a block that the text does not show") if key || !block.is_a?(Prism::BlockNode)
      body = block.body or return
      list = block.parameters
      handed(source, call, "yields a list that the block takes apart") if LISTS.value?(kind) && apart_by?(list)
      case list
      when Prism::BlockParametersNode
        taken = list.parameters
        return if taken.nil?

        each = (taken.requireds + taken.optionals)[index.to_i]
        handed(source, call, "yields it to a rest") if taken.rest && each.nil? && !taken.rest.is_a?(Prism::ImplicitRestNode)
        return if each.nil?

        handed(source, call, "takes it apart") unless each.is_a?(Prism::RequiredParameterNode) || each.is_a?(Prism::OptionalParameterNode)
        block_local(source, body, kind) { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == each.name }
        local(source, each, each.name, kind)
      when Prism::NumberedParametersNode
        block_local(source, body, kind) { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == :"_#{index.to_i + 1}" }
      when Prism::ItParametersNode
        block_local(source, body, kind) { _1.is_a?(Prism::ItLocalVariableReadNode) }
      end
    end

    # Whether a block takes a list that it is given apart, as one with more
    # than one parameter does.
    #: (Prism::Node?) -> bool
    def apart_by?(list)
      case list
      when Prism::NumberedParametersNode then list.maximum > 1
      when Prism::BlockParametersNode
        taken = list.parameters
        !taken.nil? && (taken.requireds.size + taken.optionals.size + taken.posts.size > 1 || !taken.rest.nil?)
      else false
      end
    end

    #: (Source, Prism::Node, Symbol) { (Prism::Node) -> bool } -> void
    def block_local(source, body, kind)
      pending = [body] #: Array[Prism::Node]
      while (part = pending.pop)
        push(source, part, kind) if yield(part)
        pending.concat(part.compact_child_nodes) unless part.is_a?(Prism::DefNode)
      end
    end
  end
end
