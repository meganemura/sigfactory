# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "assigned"
require_relative "doubts/varied_callbacks"
require_relative "facts"
require_relative "names/ruby_calls"
require_relative "trees"

module Sigfactory
  # Pure: the app's texts and the booted app's controllers in, whether each
  # read of an instance variable on a controller comes after a write, out.
  #
  #   module BookScoped
  #     included { before_action :set_book }
  #     private def set_book = @book = Book.find(params[:book_id])
  #   end
  #
  # Assigned asks the same of a class by the names its text calls. That
  # leaves out the methods a module brings, and one `record.send(name)`
  # anywhere makes every action one that may run without its callbacks. Here
  # the booted controller says which def answers each name and in which order
  # its callbacks run, and the caller says which places of the app may call a
  # method on it at all (VoidResults#callers).
  #
  # It is an allowlist over every def that a controller holds and every def
  # above those. A def starts with the variable written where
  # - it is an action that only Rails' dispatch runs, and a before_action
  #   with no condition writes the variable for that action and before each
  #   place where a callback runs the method itself,
  # - it is private, each before_action that runs it comes after such a one
  #   for each action it runs for, and each call of it comes after a write.
  # Every other def starts with it unset, and one read there of an unset
  # variable leaves the answer at no, as does a read outside a def, such as
  # in a block of `rescue_from`.
  #
  # An action that only a template makes has no name here, so a callback with
  # `only:` never writes for it, and one without runs for it.
  #
  # It knows Prism and nothing of Steep, files, or the order of the rounds.
  class WrittenFirst
    # The macros whose symbols name a method that runs where the facts'
    # callbacks say, and nowhere else.
    BEFORE = %i[before_action prepend_before_action append_before_action skip_before_action].freeze #: Array[Symbol]
    # The macros that run a method they are given by name at another time.
    HANDLERS = %i[after_action prepend_after_action append_after_action around_action prepend_around_action append_around_action
                  rescue_from helper_method layout define_method alias_method].freeze #: Array[Symbol]
    # The macros whose names run nothing before a callback has run: what runs
    # after the action, what a view asks for, and what no longer runs. The
    # method that names a layout runs as soon as an earlier callback renders.
    AFTERWARDS = %i[after_action append_after_action prepend_after_action skip_after_action skip_around_action helper_method
                    private protected public].freeze #: Array[Symbol]
    # What decides which def an action runs, and whether its callbacks run
    # first, where a controller has a def of its own by the name.
    DISPATCH = %i[method_for_action _find_action_name send_action run_callbacks action_name].freeze #: Array[Symbol]
    # The names that change the callbacks of a controller, or run an action
    # without them, wherever a text calls or spells one.
    CHANGES = %w[send_action action_name= remove_instance_variable reset_callbacks __callbacks _process_action_callbacks _run_process_action_callbacks
                 __callbacks= _process_action_callbacks= set_callbacks __update_callbacks].to_set.freeze #: Set[String]
    # The calls whose block a file under config/ runs while the app boots.
    BOOT = %i[to_prepare on_load after_initialize configure class_eval each].freeze #: Array[Symbol]
    # The calls in the body of a class or a module whose block runs there and
    # then, or when a class takes the module, on that same class.
    THERE = %i[included prepended class_methods concerning with_options].freeze #: Array[Symbol]
    # The tests, whose own classes no text of the app holds.
    TESTS = %r{\A(?:test|spec)/} #: Regexp
    # The files whose top level runs on a mapper of routes, a schema, or an
    # inflector, so that a name there is one of a path, a table, or a word.
    APART = %r{\A(?:config/routes(?:\.rb\z|/)|config/initializers/inflections\.rb\z|db/)} #: Regexp
    # The macros of Active Support that take the name of a chain first.
    CHAINS = %i[skip_callback set_callback].freeze #: Array[Symbol]

    # The actions of Rails' resources. Ruby's own code calls `update` on what
    # it is given, as on a digest, and the caller shows that no controller is
    # given to anything.
    ACTIONS = %i[index show new create edit update destroy].freeze #: Array[Symbol]

    # The calls that run a template.
    RENDERS = %i[render render_to_string render_to_body respond_to respond_with mail default_render].freeze #: Array[Symbol]

    # A def of the texts, with the class or module around it.
    Row = Data.define(
      :owner, #: String?
      :name, #: Symbol
      :path, #: String
      :line, #: Integer
      :node #: Prism::DefNode
    )

    # A variable read, or a name called on self, in no instance method.
    Loose = Data.define(
      :owner, #: String?
      :name, #: Symbol
      :path, #: String
      :line #: Integer
    )

    # The classes and modules whose objects hand a call that they do not
    # define on to another object, by the names that Ruby and Active Support
    # give such a class, nil for one that the text does not name. A
    # `method_missing` of the app's sends a name that it computes, which the
    # callers count wherever it stands.
    # @rbs text: String
    #: (String) -> Array[String?]
    def self.handing(text)
      return [] unless text.match?(/\b(?:DelegateClass|(?:Simple)?Delegator|delegate_missing_to)\b/)

      found = [] #: Array[String?]
      queue = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, String?]]
      while (pair = queue.shift)
        node, owner = pair
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          written = node.constant_path.slice
          owner = written.start_with?("::") ? written : "#{owner}::#{written}"
          if node.is_a?(Prism::ClassNode) && node.superclass&.slice.to_s.match?(/\b(?:DelegateClass|(?:Simple)?Delegator)\b/)
            found << owner
            queue << [node.body, owner] if node.body
            next
          end
        end
        found << owner if node.is_a?(Prism::CallNode) && node.name == :delegate_missing_to
        found << nil if (node.is_a?(Prism::CallNode) && node.name == :DelegateClass) || (node.is_a?(Prism::ConstantReadNode) && %i[Delegator SimpleDelegator].include?(node.name))
        node.compact_child_nodes.each { queue << [_1, owner] }
      end
      found
    end

    # What the texts hold.
    class Texts
      # @rbs @macros: Set[String] -- the class methods that call a macro of a before_action
      # @rbs @later: Integer -- how many defs, and blocks that may run after the boot, are around the node
      # @rbs @apart: Integer -- how many blocks and lambdas are around it that may run on another class, or later
      # @rbs @loaded: ^(String) -> bool

      attr_reader :rows #: Array[Row]
      attr_reader :reads #: Array[Loose]
      attr_reader :calls #: Array[Loose]
      attr_reader :symbols #: Hash[String, Set[String?]] -- the names that a symbol or a string spells in no instance method and no before_action, each with the classes and modules around it
      attr_reader :handled #: Hash[String, Set[String?]] -- the names that a macro of a class body takes to run at a time the callbacks do not say, as `rescue_from Lost, with: :lost` does
      attr_reader :befores #: Set[String] -- the names that a before_action takes
      attr_reader :odd #: String? -- a place that may change how Rails runs an action
      attr_reader :varied #: Array[VariedCallbacks::Place] -- the places that give a controller other callbacks in another process

      # @rbs texts: Hash[String, String]
      # @rbs loaded: ^(String) -> bool -- whether the boot loads the file, as the autoloaders do
      #: (Hash[String, String], ^(String) -> bool) -> void
      def initialize(texts, loaded)
        @loaded = loaded
        @apart = 0
        @rows = []
        @reads = []
        @calls = []
        @symbols = {}
        @handled = {}
        @befores = Set.new
        @odd = nil
        @macros = Set.new
        @later = 0
        trees = texts.sort.map { |path, text| [path, Trees.parse(text)] } #: Array[[String, Prism::ParseResult]]
        trees.each { |path, parsed| @odd ||= "#{path} does not parse" unless parsed.success? }
        loop do
          size = @macros.size
          trees.each { |_, parsed| macros(parsed.value, nil) }
          break if @macros.size == size
        end
        trees.each { |path, parsed| visit(parsed.value, path, nil, false, false) }
        @varied = VariedCallbacks.places(trees.to_h { |path, parsed| [path, parsed.value] }, @macros)
      end

      private

      # Whether the defs in the node are the class's own: Active Support
      # puts the ones of a `class_methods` block there.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> bool
      def of_class?(node)
        node.is_a?(Prism::SingletonClassNode) || (node.is_a?(Prism::ModuleNode) && node.constant_path.slice == "ClassMethods") ||
          (node.is_a?(Prism::CallNode) && node.name == :class_methods && node.receiver.nil?)
      end

      # Whether the boot runs the place, so that the booted app's callbacks
      # hold what it does.
      # @rbs path: String
      #: (String) -> bool
      def at_boot?(path) = path.start_with?("config/") && @later.zero?

      # Whether the booted app's callbacks hold what a macro with no receiver
      # does there: in the body of a class or a module that the boot loads.
      # A block may run on a class that the boot never saw, as that of
      # `Class.new(OrdersController) { skip_before_action :set_order }`.
      # @rbs path: String
      # @rbs owner: String?
      #: (String, String?) -> bool
      def told?(path, owner) = path.match?(TESTS) || at_boot?(path) || (!owner.nil? && @apart.zero? && @loaded.call(path))

      # Finds the class methods that call a macro of a before_action, as a
      # concern's `allow_everyone` does.
      # @rbs node: Prism::Node
      # @rbs name: String?
      #: (Prism::Node, String?) -> void
      def macros(node, name)
        name = node.name.to_s if node.is_a?(Prism::DefNode)
        @macros << name if name && node.is_a?(Prism::CallNode) && (BEFORE.include?(node.name) || @macros.include?(node.name.to_s))
        node.compact_child_nodes.each { macros(_1, name) }
      end

      # @rbs node: Prism::Node
      # @rbs path: String
      # @rbs owner: String?
      # @rbs inside: bool -- whether an instance method is around the node
      # @rbs quiet: bool -- whether the node is an argument of a before_action
      # @rbs single: bool -- whether a def there is the class's own
      #: (Prism::Node, String, String?, bool, bool, ?bool) -> void
      def visit(node, path, owner, inside, quiet, single = false)
        line = node.location.start_line
        case node
        when Prism::ClassNode, Prism::ModuleNode
          written = node.constant_path.slice
          owner = written.start_with?("::") ? written : "#{owner}::#{written}"
          inside = single = false
        when Prism::DefNode
          inside = node.receiver.nil? && !single
          rows << Row.new(owner:, name: node.name, path:, line:, node:) if inside
          @odd ||= "#{path}:#{line} is a method that changes the callbacks of a controller while an action runs" if inside && @macros.include?(node.name.to_s)
        when Prism::SymbolNode, Prism::StringNode
          name = node.unescaped.scrub
          # What a method does with a name, VoidResults reads.
          if quiet then befores << name
          elsif !inside && !path.match?(APART) then (symbols[name] ||= Set.new) << owner
          end
          dispatches(name, path, line)
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          reads << Loose.new(owner:, name: node.name, path:, line:) unless inside
        when Prism::CallNode
          own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          dispatches(node.name, path, line) if CHANGES.include?(node.name.to_s)
          calls << Loose.new(owner:, name: node.name, path:, line:) if own && !inside
          handles(node.arguments, owner) if !inside && (own ? !owner.nil? : node.name == :rescue_from) && !BEFORE.include?(node.name) && !AFTERWARDS.include?(node.name)
          if CHAINS.include?(node.name) && !((first = node.arguments&.arguments&.first).is_a?(Prism::SymbolNode) && first.unescaped != "process_action")
            @odd ||= "#{path}:#{line} changes a chain of callbacks"
          end
          @odd ||= "#{path}:#{line} tells a controller of a handler while an action runs" if inside && HANDLERS.include?(node.name)
          if BEFORE.include?(node.name) || @macros.include?(node.name.to_s)
            # On another class, or while an action runs, it changes what the
            # booted app said.
            @odd ||= "#{path}:#{line} changes the callbacks of a controller" if inside || !(own ? told?(path, owner) : at_boot?(path))
            return registered(node, path, owner) if BEFORE.include?(node.name)
          end
        when Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then dispatches(node.write_name, path, line) if CHANGES.include?(node.write_name.to_s)
        end
        single ||= of_class?(node)
        later = node.is_a?(Prism::DefNode) || (node.is_a?(Prism::CallNode) && !node.block.nil? && !BOOT.include?(node.name)) #: bool
        apart = node.is_a?(Prism::LambdaNode) || (node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode) && !(THERE.include?(node.name) && node.receiver.nil?)) #: bool
        @later += 1 if later
        @apart += 1 if apart
        node.compact_child_nodes.each { visit(_1, path, owner, inside, false, single) }
        @later -= 1 if later
        @apart -= 1 if apart
      end

      # @rbs node: Prism::CallNode
      # @rbs path: String
      # @rbs owner: String?
      #: (Prism::CallNode, String, String?) -> void
      def registered(node, path, owner)
        (node.arguments&.arguments || []).each do |argument|
          pairs = argument.is_a?(Prism::KeywordHashNode) ? argument.elements : nil
          next visit(argument, path, owner, false, argument.is_a?(Prism::SymbolNode)) unless pairs

          pairs.each do |pair|
            key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
            # `only:` and `except:` name actions, which VoidResults reads.
            next if key.is_a?(Prism::SymbolNode) && %w[only except raise].include?(key.unescaped)

            handles(pair, owner)
            visit(pair, path, owner, false, false)
          end
        end
        visit(node.block, path, owner, false, false) if node.block
      end

      # Keeps the names that a macro takes. An action that `only:` names runs
      # nothing there.
      # @rbs node: Prism::Node?
      # @rbs owner: String?
      #: (Prism::Node?, String?) -> void
      def handles(node, owner)
        case node
        when nil, Prism::DefNode, Prism::BlockNode then nil
        when Prism::SymbolNode, Prism::StringNode then (handled[node.unescaped.scrub] ||= Set.new) << owner
        when Prism::AssocNode
          key = node.key
          handles(node.value, owner) unless key.is_a?(Prism::SymbolNode) && %w[only except].include?(key.unescaped)
        else node.compact_child_nodes.each { handles(_1, owner) }
        end
      end

      # @rbs name: Symbol | String
      # @rbs path: String
      # @rbs line: Integer
      #: (Symbol | String, String, Integer) -> void
      def dispatches(name, path, line)
        @odd ||= "#{path}:#{line} names #{name}, which decides what Rails runs around an action" if CHANGES.include?(name.to_s) || BEFORE.include?(name.to_sym) || @macros.include?(name.to_s)
      end
    end

    # What Flow asks while it reads a def on one controller, where the booted
    # app says which def answers a name.
    class Host < Assigned::Verdict
      attr_reader :controller #: Facts::Controller

      # @rbs @held: Hash[Symbol, Row]

      # @rbs code: Assigned::Code
      # @rbs controller: Facts::Controller
      # @rbs held: Hash[Symbol, Row]
      # @rbs name: Symbol
      #: (Assigned::Code, Facts::Controller, Hash[Symbol, Row], Symbol) -> void
      def initialize(code, controller, held, name)
        super(code, [controller], controller.name, name)
        @controller = controller
        @held = held
      end

      # Forgets the calls of the flows before.
      #: () -> void
      def again = @calls = Hash.new { |hash, at| hash[at] = [] }

      # Whether the variable was written at each call on self of the name.
      #: (Symbol) -> Array[bool]
      def sites(name) = @calls.fetch([@owner, name], [])

      # Every call on self counts, so that one in a def above counts too.
      #: (String, Symbol) -> [String, Symbol]
      def target(klass, name) = [klass, name]

      # Whether the def that answers the name writes the variable on every
      # path that returns, or that goes on to the action where halts says so.
      #: (String, Symbol, bool) -> bool
      def writes?(klass, name, halts)
        key = [klass, name, halts] #: [String, Symbol, bool]
        return @memo.fetch(key) if @memo.key?(key)

        @memo[key] = false
        row = @held[name] or return false
        # What it calls on the way is no call of a def that runs with the
        # variable unset, so none of it is kept.
        kept = @calls
        again
        flow = Assigned::Flow.new(self, klass, @name, halts:)
        written = flow.run(row.node.body, flow.run(row.node.parameters, false) == true)
        @calls = kept
        @memo[key] = written != false && !flow.early_return
      end
    end

    # What the texts and the booted app say of one variable on one controller:
    # the defs it answers with, every def it may run, and whether each of its
    # callbacks writes the variable whenever the action goes on.
    Survey = Data.define(
      :host, #: Host
      :held, #: Hash[Symbol, Row]
      :rows, #: Array[Row]
      :writers #: Array[bool]
    )

    # @rbs @code: Assigned::Code
    # @rbs @texts: Texts
    # @rbs @controllers: Hash[String, Facts::Controller]
    # @rbs @hierarchy: Receivers::Hierarchy
    # @rbs @runs: ^(String, String) -> bool
    # @rbs @hidden: ^(String, String) -> bool
    # @rbs @library: ^(String, String) -> bool
    # @rbs @replaced: Set[[String, Integer]]
    # @rbs @callers: ^(Facts::Controller, Row, bool) -> Array[[String, Integer?]]?
    # @rbs @asked: Hash[[String, Symbol], Array[[String, Integer?]]?]
    # @rbs @reasons: Hash[[String, Symbol], String?]
    # @rbs @surveys: Hash[[String, Symbol], Survey | String]
    # @rbs @known: Hash[[String, Symbol, String], bool]

    # @rbs code: Assigned::Code
    # @rbs texts: Hash[String, String] -- every Ruby text that may run in the app
    # @rbs controllers: Array[Facts::Controller]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs runs: ^(String, String) -> bool -- whether objects of a class may run the defs of another class or module
    # @rbs hidden: ^(String, String) -> bool -- whether the booted app holds the method of a class or module as private
    # @rbs library: ^(String, String) -> bool -- whether a library may call the method on the class
    # @rbs replaced: Set[[String, Integer]] -- the defs that other code may give another body
    # @rbs loaded: ^(String) -> bool -- whether the boot loads the file
    # @rbs callers: ^(Facts::Controller, Row, bool) -> Array[[String, Integer?]]? -- where the app may call a def on the controller, nil where no text shows it
    #: (Assigned::Code, Hash[String, String], Array[Facts::Controller], Receivers::Hierarchy, runs: ^(String, String) -> bool, hidden: ^(String, String) -> bool, library: ^(String, String) -> bool, replaced: Set[[String, Integer]], loaded: ^(String) -> bool, callers: ^(Facts::Controller, Row, bool) -> Array[[String, Integer?]]?) -> void
    def initialize(code, texts, controllers, hierarchy, runs:, hidden:, library:, replaced:, loaded:, callers:)
      @code = code
      @texts = Texts.new(texts, loaded)
      @controllers = controllers.to_h { [_1.name, _1] }
      @hierarchy = hierarchy
      @runs = runs
      @hidden = hidden
      @library = library
      @replaced = replaced
      @callers = callers
      @asked = {}
      @reasons = {}
      @surveys = {}
      @known = {}
    end

    # Why some read of the variable may come before a write, on the
    # controller or on one that inherits from it, or nil where none does.
    # @rbs owner: String
    # @rbs name: String
    #: (String, String) -> String?
    def reason(owner, name)
      family = [owner, *Receivers.descendants(@hierarchy, owner.delete_prefix("::")).map { "::#{_1}" }]
      family.each do |each|
        why = on(each, name.to_sym)
        return why if why
      end
      nil
    end

    # The same for a module, whose defs run on the classes that take it: nil
    # where each of them is a controller and none reads the variable before
    # a write. A module that some unknown class may take, or that a class or
    # a module extends, has other objects too.
    # @rbs source: String
    # @rbs name: String
    # @rbs hosted: Receivers::Hierarchy
    #: (String, String, Receivers::Hierarchy) -> String?
    def module_reason(source, name, hosted)
      takers = Receivers.takers(hosted, source.delete_prefix("::")) or return "code outside the app may take the module, or nothing does"
      takers.each do |taker|
        return "#{taker} takes the module and is no controller" unless controller?("::#{taker}")

        why = reason("::#{taker}", name)
        return why if why
      end
      nil
    end

    # Whether a before_action with no condition writes the variable on the
    # controller before the action starts, or, with none named, before any
    # action does, one that only a template makes included.
    # @rbs owner: String
    # @rbs action: String?
    # @rbs name: String
    #: (String, String?, String) -> bool
    def enters?(owner, action, name)
      found = survey(owner, name.to_sym)
      return false if found.is_a?(String) || found.writers.none?

      controller = found.host.controller
      return [*controller.actions, nil].all? { |each| ready?(controller, found.writers, each, controller.callbacks.size) } && controller.actions.all? { |each| starts_by_dispatch?(found, each) || silent?(found, each) } if action.nil?

      ready?(controller, found.writers, action, controller.callbacks.size) && starts_by_dispatch?(found, action)
    end

    # Whether nothing runs the def that answers the name on the controller
    # but what the booted app says: Rails' dispatch and the callbacks for an
    # action, and the calls that the controller's own defs make for a private
    # one. Guarded, whose types stand on the callbacks, follows those calls.
    # @rbs owner: String
    # @rbs name: Symbol
    # @rbs variable: String
    #: (String, Symbol, String) -> bool
    def known_ways?(owner, name, variable)
      key = [owner, name, variable] #: [String, Symbol, String]
      @known.fetch(key) { @known[key] = shown_ways?(owner, name, variable) }
    end

    # Whether the owner is a controller of the booted app.
    # @rbs owner: String
    #: (String) -> bool
    def controller?(owner) = @controllers.key?(owner)

    private

    # Whether only the controller's own defs call the action and it renders
    # nothing, as a helper that is public by mistake.
    # @rbs survey: Survey
    # @rbs action: String
    #: (Survey, String) -> bool
    def silent?(survey, action)
      row = survey.held.fetch(action.to_sym, nil) or return false
      lines = survey.rows.to_set { [_1.path, _1.line] }
      found = callers(survey.host.controller, row, false)
      !found.nil? && found.all? { |path, line| !line.nil? && lines.include?([path, line]) } && !renders?(row.node)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def renders?(node) = (node.is_a?(Prism::CallNode) && RENDERS.include?(node.name)) || node.compact_child_nodes.any? { renders?(_1) }

    # An action that no text defines has no caller to look for.
    # @rbs survey: Survey
    # @rbs action: String
    #: (Survey, String) -> bool
    def starts_by_dispatch?(survey, action)
      row = survey.held.fetch(action.to_sym, nil)
      row ? dispatched?(survey.host.controller, row) : !survey.host.controller.defined.key?(action)
    end

    # @rbs owner: String
    # @rbs name: Symbol
    #: (String, Symbol) -> String?
    def on(owner, name)
      key = [owner, name] #: [String, Symbol]
      return @reasons[key] if @reasons.key?(key)

      @reasons[key] = decide(owner, name)
    end

    # @rbs owner: String
    # @rbs name: Symbol
    #: (String, Symbol) -> String?
    def decide(owner, name)
      found = survey(owner, name)
      return found if found.is_a?(String)
      return "a generated reader can run before a write" if @code.reader?(owner, name)

      loose = @texts.reads.find { _1.name == name && runs?(owner, _1.owner) }
      return "#{loose.path}:#{loose.line} reads it outside a method" if loose
      return "no before_action without a condition writes it" if found.writers.none?

      first = unsettled(found, name) or return nil

      "#{first.join(":")} reads it before a write"
    end

    # @rbs owner: String
    # @rbs name: Symbol
    # @rbs variable: String
    #: (String, Symbol, String) -> bool
    def shown_ways?(owner, name, variable)
      found = survey(owner, variable.to_sym)
      return false if found.is_a?(String)

      row = found.held.fetch(name, nil) or return false
      controller = found.host.controller
      callbacks = controller.callbacks.filter_map { |callback| (method = callback.method) && found.held.fetch(method.to_sym, nil) }
      return false if [row, *callbacks].any? { @replaced.include?([_1.path, _1.line]) }

      outside = @texts.calls.any? { _1.name == name && runs?(owner, _1.owner) }
      !outside && ways_known?(found, row, controller.callbacks.any? { _1.method == name.to_s }, called: true)
    end

    # @rbs owner: String
    # @rbs name: Symbol
    #: (String, Symbol) -> (Survey | String)
    def survey(owner, name) = @surveys[[owner, name]] ||= surveyed(owner, name)

    # @rbs owner: String
    # @rbs name: Symbol
    #: (String, Symbol) -> (Survey | String)
    def surveyed(owner, name)
      controller = @controllers[owner] or return "the booted app says nothing of the callbacks of #{owner}"
      odd = @texts.odd
      return odd if odd

      varied = @texts.varied.find { runs?(owner, _1.owner) }
      return "#{varied.path}:#{varied.line} gives a controller other callbacks where another process boots" if varied

      rows = @texts.rows.select { runs?(owner, _1.owner) }
      own = rows.find { DISPATCH.include?(_1.name) }
      return "#{own.path}:#{own.line} decides what Rails runs for an action" if own

      held = {} #: Hash[Symbol, Row]
      rows.each do |row|
        place = controller.defined[row.name.to_s] or next
        next unless place.path == row.path && place.line == row.line
        return "#{row.path}:#{row.line} opens two methods" if held.key?(row.name)

        held[row.name] = row
      end
      host = Host.new(@code, controller, held, name)
      Survey.new(host:, held:, rows:, writers: controller.callbacks.map { |callback| writer?(host, held, callback) })
    end

    # @rbs owner: String
    # @rbs other: String?
    #: (String, String?) -> bool
    def runs?(owner, other) = other.nil? || other == owner || @runs.call(owner, other)

    # @rbs host: Host
    # @rbs held: Hash[Symbol, Row]
    # @rbs callback: Facts::ActionCallback
    #: (Host, Hash[Symbol, Row], Facts::ActionCallback) -> bool
    def writer?(host, held, callback)
      row = (method = callback.method) && held[method.to_sym]
      return false if callback.conditional || row.nil? || @replaced.include?([row.path, row.line])

      host.writes?(host.controller.name, row.name, true)
    end

    # The first read that may find the variable unset, with its place.
    # @rbs survey: Survey
    # @rbs name: Symbol
    #: (Survey, Symbol) -> [String, Integer]?
    def unsettled(survey, name)
      host = survey.host
      rows = survey.rows
      owner = host.controller.name
      outside = @texts.calls.select { runs?(owner, _1.owner) }.to_set(&:name)
      entries = {} #: Hash[Row, bool]
      entries.compare_by_identity
      loop do
        host.again
        found = [] #: Array[[String, Integer]]
        rows.each do |row|
          flow = Assigned::Flow.new(host, owner, name, halts: false)
          flow.run(row.node.body, flow.run(row.node.parameters, entries.fetch(row, false)) == true)
          flow.unsettled.each { found << [row.path, _1.start_line] }
        end
        return nil if found.empty?

        changed = false
        survey.held.each_value do |row|
          next if entries[row]
          next if @replaced.include?([row.path, row.line])
          next unless starts?(survey, row, outside)

          entries[row] = changed = true
        end
        return found.min unless changed
      end
    end

    # Whether every way into the def comes after a write.
    # @rbs survey: Survey
    # @rbs row: Row
    # @rbs outside: Set[Symbol]
    #: (Survey, Row, Set[Symbol]) -> bool
    def starts?(survey, row, outside)
      host = survey.host
      writers = survey.writers
      sites = host.sites(row.name)
      controller = host.controller
      name = row.name.to_s
      return false unless sites.all? && !outside.include?(row.name)

      runs = controller.callbacks.each_index.select { controller.callbacks.fetch(_1).method == name }
      return false if controller.arounds.any? { _1.method == name }
      return false unless runs.all? { |index| actions(controller, controller.callbacks.fetch(index)).all? { |action| ready?(controller, writers, action, index) } }
      return false unless @hidden.call(row.owner.to_s, name) || (controller.actions.include?(name) && ready?(controller, writers, name, controller.callbacks.size))

      ways_known?(survey, row, !runs.empty?, called: !sites.empty?)
    end

    # Whether every way into the def is one that the booted app or a def of
    # the controller shows.
    # @rbs survey: Survey
    # @rbs row: Row
    # @rbs callback: bool -- whether a callback of the controller runs it
    # @rbs called: bool -- whether a def of the controller calls it, as far as the caller knows
    #: (Survey, Row, bool, called: bool) -> bool
    def ways_known?(survey, row, callback, called:)
      controller = survey.host.controller
      name = row.name.to_s
      return false if (RubyCalls.may_call?(row.name) && !ACTIONS.include?(row.name)) || @library.call(controller.name, name)

      if @hidden.call(row.owner.to_s, name)
        return false if @texts.symbols.fetch(name, []).any? { runs?(controller.name, _1) }

        # One that nothing here calls may be for a library, unless another
        # controller takes it for a callback.
        return false if !callback && !called && !@texts.befores.include?(name)

        found = callers(controller, row, true) or return false
        # The flow has seen each call that a def of the controller makes.
        lines = survey.rows.to_set { [_1.path, _1.line] }
        found.all? { |path, line| !line.nil? && (lines.include?([path, line]) || foreign?(controller, path, line)) }
      else
        # A macro that names an action, as after_action does, runs it once more.
        return false if controller.named.include?(name)
        return false unless controller.actions.include?(name)
        # A public method may be a callback too, and then runs in its place.
        return false if @texts.handled.fetch(name, []).any? { runs?(controller.name, _1) }

        dispatched?(controller, row)
      end
    end

    # Whether nothing but Rails' dispatch runs the action, or the action
    # itself, once it has started.
    # @rbs controller: Facts::Controller
    # @rbs row: Row
    #: (Facts::Controller, Row) -> bool
    def dispatched?(controller, row)
      found = callers(controller, row, false)
      !found.nil? && found.all? { |path, line| path == row.path && line == row.line }
    end

    # Whether the place stands in a def that the controller never runs, as
    # one of a class below it, which is asked about for itself.
    # @rbs controller: Facts::Controller
    # @rbs path: String
    # @rbs line: Integer
    #: (Facts::Controller, String, Integer) -> bool
    def foreign?(controller, path, line)
      found = @texts.rows.select { _1.path == path && _1.line == line }
      !found.empty? && found.none? { runs?(controller.name, _1.owner) }
    end

    # @rbs controller: Facts::Controller
    # @rbs row: Row
    # @rbs hidden: bool
    #: (Facts::Controller, Row, bool) -> Array[[String, Integer?]]?
    def callers(controller, row, hidden)
      key = [controller.name, row.name] #: [String, Symbol]
      return @asked[key] if @asked.key?(key)

      @asked[key] = @callers.call(controller, row, hidden)
    end

    # The actions a callback runs for, with nil for one that has only a
    # template and so no name here.
    # @rbs controller: Facts::Controller
    # @rbs callback: Facts::ActionCallback
    #: (Facts::Controller, Facts::ActionCallback) -> Array[String?]
    def actions(controller, callback) = [*(controller.actions | callback.only.to_a), nil].select { |action| covers?(callback, action) }

    # @rbs callback: Facts::ActionCallback
    # @rbs action: String?
    #: (Facts::ActionCallback, String?) -> bool
    def covers?(callback, action)
      return callback.only.nil? if action.nil?

      (callback.only.nil? || callback.only.to_a.include?(action)) && !callback.except.include?(action)
    end

    # Whether a callback ahead of the one at the index writes the variable
    # for the action.
    # @rbs controller: Facts::Controller
    # @rbs writers: Array[bool]
    # @rbs action: String?
    # @rbs index: Integer
    #: (Facts::Controller, Array[bool], String?, Integer) -> bool
    def ready?(controller, writers, action, index)
      controller.callbacks.first(index).each_with_index.any? { |callback, at| writers.fetch(at) && covers?(callback, action) && (action || callback.except.empty?) }
    end
  end
end
