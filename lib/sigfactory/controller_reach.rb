# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # Pure: the app's texts in; whether what a call stands on may be a
  # controller or a mailer, out. VoidResults asks it of a call whose receiver
  # the checker gave no answer for, as in a template or a test that it does
  # not read: `@stories.index(story)` says nothing of the action `index`.
  #
  # Code has a controller as self, by its name (`controller`, `@controller`),
  # from a `new` with no argument, since Rails gives a controller's class no
  # other, or as what Rails hands a callback. Each such place must stand
  # where it hands nothing on, else no receiver is apart (leaks). The lists
  # below name what is known to hand nothing on, and of Ruby's and Active
  # Support's own methods of every object the ones that do (GIVES, which is
  # the whole of `Object.instance_methods` read one by one).
  #
  # It takes for granted that no gem keeps a controller and gives it to the
  # app under another name (PREMISE), which `sigfactory assumed` prints.
  #
  # It knows Prism and nothing of the checker or files.
  class ControllerReach
    ANY = "*" #: String
    PREMISE = "no gem hands the app one of its controllers or mailers under a name that does not say so" #: String

    NAMED = /(?:controller|mailer)s?\z|\Actrl\z/i #: Regexp
    # A class whose subclasses, or itself, may be a controller's.
    ROOTS = /(?:\A|::)(?:Object|BasicObject|Base|Metal|API)\z/ #: Regexp
    # The key under which Rails keeps the controller of a request.
    KEPT = "action_controller.instance" #: String
    # The name of a request's whole Rack env, which holds the controller under
    # that key, and the calls on it that take one value out by a key.
    ENVS = %i[env @env _env].freeze #: Array[Symbol]
    KEYED = %w[[] []= fetch dig delete key? has_key? include? member?].freeze #: Array[String]
    # In a text that is not read as code, the name where nothing shows that
    # it is a key, a word of another name, or asked for one of its own names.
    PASSED = %r{(?<![\w\-:"'/$])@?_?(?:controller|mailer)(?![\w\-:"'/]|\s*=>|\s*\.\s*(?:name|class|controller_name|controller_path|action_name|request|params)\b)|controller_instance|instance_values|\bself\.class\.new} #: Regexp

    # The methods of every object that give it back, hand it to their block,
    # or give what holds it.
    GIVES = %w[tap then yield_self itself presence presence_in instance_eval instance_exec to_enum enum_for dup clone deep_dup freeze extend binding
               method public_method singleton_method try try! send public_send __send__ with with_options instance_values].freeze #: Array[String]
    SENDS = %w[send public_send __send__ try try! method public_method instance_method public_instance_method].freeze #: Array[String]
    # The calls on any object that may give a controller.
    ODD = %w[receiver controller_instance instance_values self binding].freeze #: Array[String]
    EVALS = %w[eval instance_eval class_eval module_eval].freeze #: Array[String]

    # The macros that hand the controller to a callback that takes a
    # parameter, or to an object.
    CALLBACKS = /\A(?:(?:prepend|append|skip)_)?(?:before|after|around)_(?:action|deliver|render)\z|\A(?:layout|set_callback|skip_callback|protect_from_forgery|default)\z/ #: Regexp
    # The keys of theirs whose value is no code.
    PLAIN = %w[only except prepend raise prefix on].freeze #: Array[String]
    # Ruby's hooks, whose parameter is the class that the module goes into.
    HOOKS = %w[included extended prepended inherited].freeze #: Array[String]
    # The calls whose block defines methods of another class.
    MOVES = %w[class_eval class_exec module_eval module_exec instance_eval instance_exec on_load].freeze #: Array[String]
    # The calls that give a class, a module, or an object the methods of a
    # module.
    MIXES = %w[include extend prepend append_features extend_object prepend_features].freeze #: Array[String]
    # The calls on self that run their block there, or on an object of the class
    # around them, beside IN_PLACE and the callbacks of a controller.
    HERE = %w[included prepended class_methods with_options validate validates_each rescue_from rate_limit allow_browser retry_on discard_on render content_tag
              tag link_to button_to form_with form_for fields_for capture concat content_for provide cache cache_if cache_unless turbo_frame_tag turbo_stream mail stale? send_stream
              authenticate_or_request_with_http_basic authenticate_with_http_basic authenticate_or_request_with_http_token authenticate_with_http_token
              test setup teardown travel_to freeze_time travel perform_enqueued_jobs].freeze #: Array[String]
    HERE_TOO = /\A(?:before|after|around|assert|refute)_\w+\z/ #: Regexp
    # The nodes that read a local or write it.
    LOCALS = [
      Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
    ].freeze #: Array[singleton(Prism::Node)]
    # Where nothing says which class or module is written around a text.
    UNKNOWN = "?" #: String
    # The parameter of a block that names none.
    NUMBERED = /\A_[1-9]\z/ #: Regexp
    # What `ActiveSupport.on_load(:active_record) { ... }` runs its block on:
    # the class itself, which is no controller.
    LOADED = {
      "active_record" => "::ActiveRecord::Base", "active_job" => "::ActiveJob::Base",
      "active_record_mysql2adapter" => "::ActiveRecord::ConnectionAdapters::Mysql2Adapter", "active_record_postgresqladapter" => "::ActiveRecord::ConnectionAdapters::PostgreSQLAdapter",
      "active_record_sqlite3adapter" => "::ActiveRecord::ConnectionAdapters::SQLite3Adapter", "active_record_trilogyadapter" => "::ActiveRecord::ConnectionAdapters::TrilogyAdapter"
    }.freeze #: Hash[String, String]
    # Ruby's own calls that hand their block what the receiver holds.
    ITERATORS = %w[each map flat_map collect select filter filter_map reject find detect each_with_index each_with_object each_slice each_cons each_entry
                   each_key each_value each_pair each_index sort_by min_by max_by sum any? all? none? one? count partition group_by times upto downto step
                   find_index take_while drop_while to_h inject reduce zip cycle].freeze #: Array[String]
    # The calls of Active Record that hand their block records of the model they
    # are called on, and the macros that hand theirs the record they run for. The
    # macros of validation are not among them: Active Model gives them to any class.
    RECORDS = %w[find_each find_in_batches in_batches].freeze #: Array[String]
    # The statements of a schema that hand their block the definition of a table.
    TABLES = %w[create_table change_table create_join_table].freeze #: Array[String]
    RECORD_CALLBACKS = /\A(?:before|after|around)_(?:save|create|update|destroy|commit|rollback|find|initialize|touch)\z|\Aafter_(?:save|create|update|destroy)_commit\z/ #: Regexp
    # What gives a class macros of those names for objects of another kind.
    CHAINS = %w[define_callbacks define_model_callbacks].freeze #: Array[String]
    # Those that hand it the receiver.
    ITSELF = %w[tap then yield_self].freeze #: Array[String]
    # The calls of Ruby and Rails, in a def, that run their block where it is
    # written, so its self is the def's.
    IN_PLACE = (ITERATORS + %w[transaction with_lock synchronize find_each find_in_batches in_batches each_line open create create! build find_or_create_by find_or_create_by!
                               find_or_initialize_by create_or_find_by create_or_find_by! first_or_create first_or_create! first_or_initialize create_with fetch
                               tap then yield_self index_by index_with sort uniq loop catch silence benchmark instrument with_index with_object gsub sub scan delete_if keep_if
                               select! filter! reject! map! collect! sort_by! uniq! define_method respond_to format html json delete measure timeout]).freeze #: Array[String]
    # The calls that run a block they are handed as it was written, on its own self.
    KEEPS_SELF = (ITERATORS + %w[transaction with_lock synchronize find_each find_in_batches in_batches each_line tap then yield_self silence benchmark instrument measure timeout]).freeze #: Array[String]
    # The methods of a test's that take the class they are about.
    ABOUT = %w[describe context feature].freeze #: Array[String]
    # The names that mean something here, so that none may have another one.
    KNOWN = (GIVES + ODD + EVALS + MOVES + MIXES + %w[new allocate on_load alias_method define_method controller mailer refine]).to_set.freeze #: Set[String]
    LITERALS = [
      Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode
    ].freeze #: Array[singleton(Prism::Node)]

    # Where a node stands: the class or module whose self runs it, the one
    # that a constant written there is named below, whether self is an object
    # of the owner rather than the class, the def, and whether a block may run
    # on another self.
    Scope = Data.define(
      :owner, #: String?
      :space, #: String?
      :object, #: bool
      :name, #: String?
      :given, #: Set[String]
      :hook, #: Set[String]
      :routes #: Set[Symbol]
    )

    # @rbs @texts: Hash[String, String]
    # @rbs @leaks: Set[String]
    # @rbs @foreign: Hash[String, Set[Symbol]]
    # @rbs @path: String
    # @rbs @classes: Set[String]
    # @rbs @macros: Set[String]
    # @rbs @built: bool
    # @rbs @handed: Set[Prism::Node]
    # @rbs @strange: Set[[String, Integer]]
    # @rbs @nodes: Array[Prism::Node]
    # @rbs @defs: Hash[String, Array[Prism::DefNode]]
    # @rbs @calls: Hash[String, Array[Prism::CallNode]]
    # @rbs @spelled: Set[String]
    # @rbs @words: Array[String]
    # @rbs @relations: Set[String]
    # @rbs @tested: bool
    # @rbs @held: ^(String) -> String?
    # @rbs @mixed: ^(String, String) -> bool
    # @rbs @named: Set[String]
    # @rbs @loose: Set[String]
    # @rbs @hooked: bool
    # @rbs @made: ^(String) -> bool
    # @rbs @matchers: Set[Prism::CallNode]

    # texts are read as Ruby, the templates' among them; words are not.
    # relations are the names of the models' associations.
    # @rbs texts: Hash[String, String]
    # @rbs words: Array[String]
    # held says of a class or module of the app's own, by its full name, which
    # of the two it is, and nil of any other name; mixed whether each class
    # that holds the first one holds a module of the second name. Where the
    # caller knows no booted app, the texts say it.
    # @rbs relations: Set[String]
    # @rbs held: (^(String) -> String?)?
    # @rbs mixed: ^(String, String) -> bool
    # @rbs made: ^(String) -> bool -- whether a call of the texts, such as alias_method or delegate, may give the name a body
    #: (Hash[String, String], Array[String], ?relations: Set[String], ?held: (^(String) -> String?)?, ?mixed: ^(String, String) -> bool, ?made: ^(String) -> bool) -> void
    def initialize(texts, words, relations: Set.new, held: nil, mixed: ->(_, _) { true }, made: ->(_) { false })
      @texts = texts
      @leaks = Set.new
      @foreign = {}
      handed = Set.new #: Set[Prism::Node]
      @handed = handed.compare_by_identity
      @strange = Set.new
      @path = ""
      @tested = false
      trees = texts.transform_values { Trees.parse(_1).value }
      nodes = trees.transform_values { all(_1) }
      @nodes = nodes.values.flatten
      @defs = defs_of(@nodes).group_by { _1.name.to_s }
      @calls = calls_of(@nodes).group_by { _1.name.to_s }
      @spelled = @nodes.filter_map { |node| node.unescaped.scrub if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) }.to_set
      @words = words
      @relations = relations - @defs.keys
      @classes = controller_classes(@nodes)
      @macros = macros(@nodes)
      @built = @nodes.any? { |node| node.is_a?(Prism::ClassNode) ? controller_class?(node.constant_path) && initialized?(node.body) : node.is_a?(Prism::ModuleNode) && initialized?(node.body) }
      @held = held || written(trees.values)
      @mixed = mixed
      @named = @nodes.filter_map { |node| node.name.to_s if node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode) || node.is_a?(Prism::ConstantTargetNode) }.to_set |
               @nodes.filter_map { |node| last(node.target) if node.is_a?(Prism::ConstantPathWriteNode) || node.is_a?(Prism::ConstantPathOrWriteNode) } | @calls.fetch("const_set", []).flat_map { |call| call.arguments&.arguments || [] }.filter_map { |each| each.unescaped if each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) }
      @loose = Set.new
      @made = made
      # An app that runs or writes the hooks itself may give them any object.
      @hooked = @defs.key?("on_load") || @spelled.include?("run_load_hooks") || @calls.fetch("run_load_hooks", []).any? { |call| (name = call.arguments&.arguments&.first).is_a?(Prism::SymbolNode) ? LOADED.key?(name.unescaped) : true }
      @matchers = @defs.key?("expect") || @spelled.include?("expect") ? Set.new : (@calls.fetch("to", []) + @calls.fetch("not_to", []) + @calls.fetch("to_not", [])).flat_map { matchers(_1) }.to_set.compare_by_identity
      @leaks << ANY if @nodes.any? { renames?(_1) }
      # A comment of YAML or a shell is prose.
      @leaks << ANY if words.any? { _1.gsub(/^\s*#\s.*$/, "").match?(PASSED) }
      trees.each do |path, tree|
        @path = path
        @tested = tested?(nodes.fetch(path))
        read(tree, Scope.new(owner: nil, space: nil, object: false, name: nil, given: Set.new, hook: Set.new, routes: routes(tree)), true)
      end
      nodes.each { |path, found| implicit(path, found) }
      # What a module given to something the boot does not show hands on may
      # be any object.
      @leaks << ANY if @loose.include?(ANY) ? @leaks.any? { @held.(_1) == "module" } : @leaks.any? { @loose.include?(_1.split("::").last.to_s) }
    end

    # The classes and modules whose code hands self on, ANY where the text
    # does not say whose object it is.
    attr_reader :leaks #: Set[String]

    # Whether the text shows that the receiver is no controller, as long as
    # none is handed on.
    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> bool
    def apart?(path, node)
      @texts.key?(path) && other?(path, node)
    end

    private

    # @rbs path: String
    # @rbs node: Prism::Node?
    #: (String, Prism::Node?) -> bool
    def other?(path, node)
      case node
      when Prism::CallNode
        return false if names?(node)

        on = node.receiver
        name = node.name.to_s
        return !GIVES.include?(name) && !%w[subject described_class new allocate].include?(name) if on.nil? || on.is_a?(Prism::SelfNode)
        return constant?(on) && !controller_class?(on) if %w[new allocate].include?(name)

        other?(path, on)
      when Prism::ItLocalVariableReadNode then !@strange.include?([path, node.location.start_offset])
      when Prism::LocalVariableReadNode then (!node.name.start_with?("_") || node.name.match?(NUMBERED)) && node.name != :it && !node.name.match?(NAMED) && !@foreign.fetch(path, Set.new).include?(node.name)
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && other?(path, body.body.last)
      when Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode then !node.name.to_s.match?(NAMED)
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode,
           Prism::ArrayNode, Prism::HashNode, Prism::IntegerNode, Prism::RangeNode, Prism::RegularExpressionNode then true
      else false
      end
    end

    # Whether the call itself names a controller, or takes the name of one.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def names?(node)
      return true if node.name.match?(NAMED) || ODD.include?(node.name.to_s)

      (node.arguments&.arguments || []).any? { |each| (each.is_a?(Prism::StringNode) || each.is_a?(Prism::SymbolNode)) && (each.unescaped.scrub.match?(NAMED) || each.unescaped == KEPT) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # Whether a constant names a class of controllers or mailers, by its own
    # name or by what the texts say it inherits from.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def controller_class?(node) = node.slice.match?(NAMED) || node.slice.match?(ROOTS) || @classes.include?(last(node))

    # @rbs node: Prism::Node
    #: (Prism::Node) -> String
    def last(node) = node.slice.split("::").last.to_s

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def all(tree)
      found = [tree] #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
    end

    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Prism::DefNode]
    def defs_of(nodes) = nodes.filter_map { _1 if _1.is_a?(Prism::DefNode) }

    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Prism::CallNode]
    def calls_of(nodes) = nodes.filter_map { _1 if _1.is_a?(Prism::CallNode) }

    # The last part of the name of each class that inherits from a controller,
    # or constant that may hold one, though its name does not say so.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[String]
    def controller_classes(nodes)
      pairs = [] #: Array[[String, String]]
      found = Set.new #: Set[String]
      nodes.each do |node|
        case node
        when Prism::ClassNode
          above = node.superclass or next
          pairs << [last(node.constant_path), above.slice]
          found << last(node.constant_path) if above.slice.match?(/\A(?:::)?Action(?:Controller|Mailer)::/)
        when Prism::ConstantWriteNode, Prism::ConstantPathWriteNode
          name = node.is_a?(Prism::ConstantWriteNode) ? node.name.to_s : last(node.target)
          pairs << [name, node.value.slice]
          value = node.value
          found << name if value.is_a?(Prism::LocalVariableReadNode) || value.is_a?(Prism::InstanceVariableReadNode) || value.slice.match?(/constantize|const_get/) || (value.is_a?(Prism::CallNode) && !constant?(value.receiver))
        end
      end
      loop do
        more = pairs.select { |name, from| !found.include?(name) && from.split(/\W+/).any? { _1.match?(NAMED) || found.include?(_1) } }
        return found if more.empty?

        found.merge(more.map(&:first))
      end
    end

    # The names of the app's own methods that pass a parameter of theirs to a
    # callback, so what they are given is read as a callback's.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[String]
    def macros(nodes)
      defs = defs_of(nodes)
      found = Set.new #: Set[String]
      loop do
        more = defs.reject { found.include?(_1.name.to_s) }.select do |each|
          names = parameters(each)
          calls_of(all(each)).any? { |call| (call.name.match?(CALLBACKS) || found.include?(call.name.to_s)) && passed(call).any? { |part| parameter?(part, names) } }
        end
        return found if more.empty?

        found.merge(more.map { _1.name.to_s })
      end
    end

    # What a call is given, with the values of its lists and keywords.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def passed(call)
      found = [*(call.arguments&.arguments || []), call.block].compact #: Array[Prism::Node]
      found.each do |part|
        case part
        when Prism::KeywordHashNode, Prism::HashNode, Prism::ArrayNode then found.concat(part.compact_child_nodes)
        when Prism::AssocNode then found << part.value
        end
      end
    end

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Set[String]
    def parameters(node) = node.parameters&.slice.to_s.scan(/[a-z_]\w*/).to_set(&:to_s)

    # Whether a node is a parameter of the def around it, or all of them.
    # @rbs node: Prism::Node
    # @rbs names: Set[String]
    #: (Prism::Node, Set[String]) -> bool
    def parameter?(node, names)
      case node
      when Prism::LocalVariableReadNode then names.include?(node.name.to_s)
      when Prism::SplatNode then (inner = node.expression).nil? || parameter?(inner, names)
      when Prism::AssocSplatNode then (inner = node.value).nil? || parameter?(inner, names)
      when Prism::BlockArgumentNode then (inner = node.expression).nil? || parameter?(inner, names)
      when Prism::ForwardingArgumentsNode then true
      else false
      end
    end

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> bool
    def initialized?(body) = body.is_a?(Prism::StatementsNode) && body.body.any? { _1.is_a?(Prism::DefNode) && _1.name == :initialize && !_1.parameters.nil? }

    # Whether a test's text may be about a controller: it names one where it
    # says what it is about, says it of nothing, or is shared.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def tested?(nodes)
      calls = calls_of(nodes)
      return true if calls.any? { _1.name.match?(/\Ashared_/) }

      about = calls.select { ABOUT.include?(_1.name.to_s) }.flat_map { _1.arguments&.arguments || [] }.select { constant?(_1) }
      about.empty? || about.any? { controller_class?(_1) }
    end

    # The classes and modules that the texts write, by full name.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> ^(String) -> String?
    def written(trees)
      found = {} #: Hash[String, String]
      queue = trees.map { [_1, ""] } #: Array[[Prism::Node, String]]
      while (row = queue.shift)
        node, space = row
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          name = node.constant_path.slice
          space = name.start_with?("::") ? name : "#{space}::#{name}"
          found[space] = node.is_a?(Prism::ClassNode) ? "class" : "module"
        end
        queue.concat(node.compact_child_nodes.map { [_1, space] })
      end
      ->(name) { found[name] }
    end

    # Whether a node gives a second name to a method that means something
    # here, or to one that the text does not name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def renames?(node)
      case node
      when Prism::AliasMethodNode then known?(node.old_name)
      when Prism::CallNode
        name, given = sent(node)
        case name
        when "alias_method" then given.size != 2 || known?(given.fetch(1))
        when "instance_method", "public_instance_method" then given.size != 1 || known?(given.fetch(0))
        when "delegate"
          keys = keywords(node)
          keys["to"].nil? || spread?(node) || itself?(keys["to"]) || (keys.key?("prefix") && given[...-1].to_a.any? { known?(_1) })
        when /\Adef_(?:instance_|single_)?delegator|\A(?:instance_|single_)?delegate\z/ then itself?(given.first) || given.drop(1).any? { known?(_1) }
        else false
        end
      else false
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def spelled(node) = (node.unescaped.scrub if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode))

    # The name and the arguments of a call, or of the one that `send` makes.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> [String, Array[Prism::Node]]
    def sent(node)
      name = node.name.to_s
      given = node.arguments&.arguments || []
      first = given.first
      SENDS.include?(name) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) ? [first.unescaped.scrub, given.drop(1)] : [name, given]
    end

    # The keywords of a call that the text spells.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Hash[String, Prism::Node]
    def keywords(node)
      last = node.arguments&.arguments&.last
      return {} unless last.is_a?(Prism::KeywordHashNode)

      found = {} #: Hash[String, Prism::Node]
      last.elements.each { found[_1.key.slice.delete(":")] = _1.value if _1.is_a?(Prism::AssocNode) }
      found
    end

    # Whether a call takes keywords that the text does not spell.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def spread?(node) = (last = node.arguments&.arguments&.last).is_a?(Prism::KeywordHashNode) && last.elements.any? { !_1.is_a?(Prism::AssocNode) }

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def itself?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && %w[itself self].include?(node.unescaped)

    # Whether a call makes a method of another one, which holds no block that
    # the texts show, or of a name such as itself.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def kept?(node)
      name, given = sent(node)
      return false unless %w[define_method define_singleton_method].include?(name)

      block = node.block
      value = block.is_a?(Prism::BlockArgumentNode) ? block.expression : nil
      given.size > 1 || (value.is_a?(Prism::SymbolNode) && known?(value))
    end

    # Whether a call by its name runs its block on the self around it: Ruby's
    # own and Rails' as far as they are listed, and the app's where each def of
    # the name only yields. Any other one may keep the block and run it on a
    # controller later, as `keep { ... }` does for `define_method(:go, &kept)`.
    # @rbs name: String
    # @rbs own: bool
    #: (String, bool) -> bool
    def here?(name, own)
      return false if @made.call(name)

      defs = @defs[name]
      return defs.all? { yields?(_1, Set[name]) } if defs

      IN_PLACE.include?(name) || (own && (HERE.include?(name) || name.match?(HERE_TOO) || name.match?(CALLBACKS)))
    end

    # Whether a def only yields to its block, calls it, or hands it to what
    # does the same.
    # @rbs node: Prism::DefNode
    # @rbs seen: Set[String]
    #: (Prism::DefNode, Set[String]) -> bool
    def yields?(node, seen)
      return false if node.parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode)

      nodes = all(node)
      return false if nodes.any? { |each| each.is_a?(Prism::ForwardingSuperNode) || each.is_a?(Prism::SuperNode) || (each.is_a?(Prism::CallNode) && (EVALS.include?(each.name.to_s) || %i[proc lambda binding].include?(each.name) || (each.name == :new && each.block.nil? && last(each.receiver || each) == "Proc"))) }
      return true unless (block = node.parameters&.block)

      # Each use of the block is one that gives it to nothing else, and no write makes the name another value.
      calls = calls_of(nodes)
      handed = calls.select { |call| (given = call.block).is_a?(Prism::BlockArgumentNode) && (block.name.nil? ? given.expression.nil? : read?(given.expression, block.name)) }
      asked = nodes.count { |each| (each.is_a?(Prism::IfNode) || each.is_a?(Prism::UnlessNode)) && read?(each.predicate, block.name) }
      run = calls.count { |call| call.name == :call && read?(call.receiver, block.name) }
      named = nodes.count { |each| LOCALS.any? { |kind| each.is_a?(kind) } && each.slice.match?(/\A#{block.name}\b/) }
      return false if named != run + asked + (block.name.nil? ? 0 : handed.size)

      handed.all? do |call|
        name = call.name.to_s
        next false if @made.call(name) || seen.include?(name)

        @defs.key?(name) ? @defs.fetch(name).all? { yields?(_1, seen | [name]) } : KEEPS_SELF.include?(name)
      end
    end

    # @rbs node: Prism::Node?
    # @rbs name: Symbol?
    #: (Prism::Node?, Symbol?) -> bool
    def read?(node, name) = node.is_a?(Prism::LocalVariableReadNode) && node.name == name

    # @rbs name: Prism::Node
    #: (Prism::Node) -> bool
    def known?(name)
      return true unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

      text = name.unescaped.scrub
      KNOWN.include?(text) || text.match?(CALLBACKS) || text.match?(NAMED) || @macros.include?(text)
    end

    # The class or module that a class statement opens, ANY where it may be
    # another one than its name says: the booted app holds none of the name
    # and the text does not make a new class of it, or a text assigns the
    # constant.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    # @rbs scope: Scope
    #: (Prism::ClassNode | Prism::ModuleNode, Scope) -> String
    def opened(node, scope)
      path = node.constant_path
      name = path.slice
      return ANY if (scope.space == UNKNOWN && !name.start_with?("::")) || @named.include?(last(path))

      full = name.start_with?("::") ? name : "#{scope.space}::#{name}"
      return full if @held.(full)

      above = node.is_a?(Prism::ClassNode) ? node.superclass : nil
      return ANY if above.nil? || controller_class?(path)

      # `Struct.new(:a)` and `ActiveRecord::Migration[8.1]` give a class of the constant's.
      from = above.is_a?(Prism::CallNode) ? above.receiver : above
      constant?(from) && !%w[Class Module].include?(from&.slice) && !controller_class?(from || above) ? full : ANY
    end

    # Notes a module given to something the booted app does not show with it.
    # @rbs node: Prism::CallNode
    # @rbs scope: Scope
    # @rbs name: String
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Scope, String, Array[Prism::Node]) -> void
    def mix(node, scope, name, given)
      on = node.receiver
      own = on.nil? || on.is_a?(Prism::SelfNode)
      # On the class around it, extend gives a method the class for its self.
      # The block of a call that nothing knows may run on either.
      return if own && scope.owner != ANY && (name == "extend" ? !scope.object : scope.object)
      return if !own && constant?(on) && !controller_class?(on || node) && @held.("::#{on&.slice.to_s.delete_prefix("::")}") == "class"
      return if own && plain?(scope.owner)
      return if @matchers.include?(node)

      given.each do |each|
        # `config.include Helper, type: :request` takes keywords, and no module is a Hash.
        next if LITERALS.any? { |kind| each.is_a?(kind) } || each.is_a?(Prism::SelfNode) || each.is_a?(Prism::KeywordHashNode)
        next @loose << ANY unless constant?(each)
        next if own && scope.owner && scope.owner != ANY && @mixed.(scope.owner.to_s, each.slice.delete_prefix("::"))

        @loose << last(each)
      end
    end

    # Whether a name is that of a class that is no controller's.
    # @rbs owner: String?
    #: (String?) -> bool
    def plain?(owner)
      return true if owner && LOADED.value?(owner)
      return false if owner.nil? || owner == ANY || owner.match?(NAMED) || owner.match?(ROOTS) || @classes.include?(owner.split("::").last.to_s)

      @held.(owner) == "class"
    end

    # The calls that make what `expect(page).to include(story)` compares with.
    # Ruby asks expect first, and no class or module answers it.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::CallNode]
    def matchers(node)
      asked = node.receiver
      return [] unless asked.is_a?(Prism::CallNode) && asked.name == :expect && asked.receiver.nil?

      found = [] #: Array[Prism::CallNode]
      queue = (node.arguments&.arguments || []).dup #: Array[Prism::Node]
      while (each = queue.shift)
        next if each.is_a?(Prism::BlockNode) || each.is_a?(Prism::LambdaNode)

        found << each if each.is_a?(Prism::CallNode)
        queue.concat(each.compact_child_nodes)
      end
      found
    end

    # @rbs scope: Scope
    #: (Scope) -> void
    def leak(scope) = @leaks << (scope.owner || ANY)

    # Finds where self, or a name of a controller, stands where a value is
    # taken. value says that it does at this node.
    # @rbs node: Prism::Node?
    # @rbs scope: Scope
    # @rbs value: bool
    #: (Prism::Node?, Scope, bool) -> void
    def read(node, scope, value)
      @leaks << ANY if value && rack?(node)
      case node
      when nil then nil
      when Prism::ClassNode, Prism::ModuleNode
        inner = opened(node, scope)
        # A library's module may be on any controller.
        owner = @held.(inner) == "space" ? ANY : inner
        read(node.body, scope.with(owner: owner, space: inner == ANY ? UNKNOWN : inner, object: false, name: nil, given: Set.new, hook: Set.new), true)
      when Prism::SingletonClassNode then read(node.body, node.expression.is_a?(Prism::SelfNode) ? scope.with(object: false, name: nil) : scope.with(owner: ANY, space: UNKNOWN, object: !constant?(node.expression), name: nil), true)
      when Prism::DefNode
        names = parameters(node)
        # A def outside every class is a method of every object.
        on = node.receiver
        inner = scope.with(owner: (on.nil? || on.is_a?(Prism::SelfNode) ? scope.owner : nil) || ANY, object: on.nil? || !(on.is_a?(Prism::SelfNode) || constant?(on)), name: node.name.to_s, given: names, hook: HOOKS.include?(node.name.to_s) ? names : Set.new, routes: routes(node))
        read(node.parameters, inner, true)
        read(node.body, inner, true)
      when Prism::SelfNode then leak(scope) if value && scope.object
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then @leaks << ANY if value && node.name.match?(NAMED) && !scope.routes.include?(node.name)
      # What stands left of && is given only where it is no object, and a text
      # takes a string of what stands in it.
      when Prism::AndNode
        read(node.left, scope, false)
        read(node.right, scope, value)
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode
        read(node.receiver, scope, false)
        (node.compact_child_nodes - [node.receiver]).each { read(_1, scope, true) }
      when Prism::EmbeddedStatementsNode then (node.statements&.body || []).each { read(_1, scope, false) }
      when Prism::IfNode, Prism::UnlessNode
        read(node.predicate, scope, false)
        (node.compact_child_nodes - [node.predicate]).each { read(_1, scope, value) }
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then read(node.value, scope, !(node.name.match?(NAMED) || (ENVS.include?(node.name) && rack?(node.value))))
      when Prism::LambdaNode
        # Whoever calls it may run it on a controller.
        read(node.parameters, scope, true)
        read(node.body, scope.with(owner: ANY, object: true), true)
      when Prism::CallNode then call(node, scope, value)
      when Prism::SuperNode, Prism::ForwardingSuperNode then node.compact_child_nodes.each { read(_1, _1.is_a?(Prism::BlockNode) ? scope.with(owner: ANY, object: true) : scope, true) }
      else node.compact_child_nodes.each { read(_1, scope, true) }
      end
    end

    # The locals of a def, or of the text outside any, that hold the name a
    # route gives, as `controller = route.defaults[:controller]` does: every
    # place that sets one takes such a key.
    # @rbs scope: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def routes(scope)
      found = Set.new #: Set[Symbol]
      others = Set.new #: Set[Symbol]
      queue = scope.compact_child_nodes #: Array[Prism::Node]
      while (node = queue.shift)
        next if node.is_a?(Prism::DefNode)

        queue.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode then (key?(node.value) ? found : others) << node.name
        when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode then others << node.name
        when Prism::ParametersNode then others.merge(node.slice.scan(/[a-z_]\w*/).map { _1.to_s.to_sym })
        end
      end
      found - others
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def key?(node)
      key = node.is_a?(Prism::CallNode) && node.name == :[] ? node.arguments&.arguments&.first : nil
      (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && key.unescaped == "controller"
    end

    # @rbs node: Prism::CallNode
    # @rbs scope: Scope
    # @rbs value: bool
    #: (Prism::CallNode, Scope, bool) -> void
    def call(node, scope, value)
      name = node.name.to_s
      on = node.receiver
      own = on.nil? || on.is_a?(Prism::SelfNode)
      # `order.dup.tap { |copy| ... }` hands its block what stands before it.
      itself = ITSELF.include?(name) && !own && !@defs.key?(name) && other?(@path, on) #: bool
      given = node.arguments&.arguments || []
      @leaks << ANY if odd?(node, name, own, given, value)
      @leaks << ANY if kept?(node)
      made(node, scope, name, on, given) if (value || node.block) && %w[new allocate].include?(name)
      evaluated(given, name == "eval" && own && given.size == 1 ? scope : scope.with(space: UNKNOWN), own) if EVALS.include?(name)
      if MIXES.include?(name) then mix(node, scope, name, given)
      elsif SENDS.include?(name) && given.first.then { |sent| (sent.is_a?(Prism::SymbolNode) || sent.is_a?(Prism::StringNode)) && MIXES.include?(sent.unescaped) } then mix(node, scope, "send", given.drop(1))
      end
      gives = GIVES.include?(name) && !(SENDS.include?(name) && said?(given))
      if own && gives
        leak(scope) if (value || node.block) && (scope.object || name == "binding")
      elsif gives
        # `controller.tap { |c| ... }` hands it on as `foo(controller)` does.
        read(on, scope, true)
        on = nil
      end
      callback(node, scope) if name.match?(CALLBACKS) || @macros.include?(name)
      @leaks << ANY if SENDS.include?(name) && given.first.then { |sent| (sent.is_a?(Prism::SymbolNode) || sent.is_a?(Prism::StringNode)) && (sent.unescaped.match?(CALLBACKS) || @macros.include?(sent.unescaped)) }
      read(on, scope, false)
      given.each { argument(_1, node, scope) }
      block = node.block
      return read(block, scope, true) unless block.is_a?(Prism::BlockNode)

      strange = (!(itself || ITERATORS.include?(name)) || own) && !records?(name) || (on.is_a?(Prism::CallNode) && names?(on)) #: bool
      strange ? foreign(block) : @handed << block
      loaded = loaded(node)
      inner = loaded ? scope.with(owner: loaded, object: false, name: nil, given: Set.new, hook: Set.new) : around(scope, name, on)
      read(block.parameters, inner, true)
      read(block.body, inner, true)
    end

    # Whether a call of the name hands its block a record of a model, a
    # list of them, or the definition of a table. A name that the app gives a body of its own may hand it
    # anything.
    # @rbs name: String
    #: (String) -> bool
    def records?(name)
      return false if @defs.key?(name) || @made.call(name) || @spelled.include?(name)

      RECORDS.include?(name) || TABLES.include?(name) || (name.match?(RECORD_CALLBACKS) && CHAINS.none? { @calls.key?(_1) || @spelled.include?(_1) })
    end

    # Whether the call may give a controller of any class.
    # @rbs node: Prism::CallNode
    # @rbs name: String
    # @rbs own: bool
    # @rbs given: Array[Prism::Node]
    # @rbs value: bool
    #: (Prism::CallNode, String, bool, Array[Prism::Node], bool) -> bool
    def odd?(node, name, own, given, value)
      on = node.receiver
      return true if on && on.slice.delete_prefix("::") == "ObjectSpace"
      return true if ODD.include?(name) && !own
      return true if rack?(on) && !(KEYED.include?(name) && given.first.is_a?(Prism::StringNode))
      return true if value && given.empty? && node.block.nil? && name.match?(NAMED)
      return true if value && on.is_a?(Prism::CallNode) && on.name.match?(/(?:controller|mailer)s\z/i)
      return true if value && @tested && on.nil? && name == "subject" && node.block.nil?
      return true if value && given.any? { _1.is_a?(Prism::StringNode) && _1.unescaped == KEPT }
      return true if name == "instance_variable_get" && given.none? { _1.is_a?(Prism::SymbolNode) && !_1.unescaped.match?(NAMED) }

      # A name that a call runs, as `map(&:new)` and `delegate :a, to: :controller`.
      block = node.block
      run = block.is_a?(Prism::BlockArgumentNode) ? [block.expression] : [] #: Array[Prism::Node?]
      run << given.first if SENDS.include?(name)
      run.concat(passed(node)) if name.match?(/\A(?:delegate|def_|instance_delegate)/)
      run.any? { |each| (each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode)) && (each.unescaped.match?(NAMED) || [*ODD, "new", "allocate"].include?(each.unescaped)) }
    end

    # Whether a send names, in the text, a method that does not give self.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def said?(given)
      name = given.first
      (name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)) && !GIVES.include?(name.unescaped) && !name.unescaped.match?(CALLBACKS) && !@macros.include?(name.unescaped)
    end

    # A `new` of a class that the text does not show to be another. Rails
    # gives a controller's class a `new` with no argument alone, so one that
    # is given something makes no controller.
    # @rbs node: Prism::CallNode
    # @rbs scope: Scope
    # @rbs name: String
    # @rbs on: Prism::Node?
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Scope, String, Prism::Node?, Array[Prism::Node]) -> void
    def made(node, scope, name, on, given)
      sure = given.any? { |each| LITERALS.any? { |kind| each.is_a?(kind) } || !(each.is_a?(Prism::SplatNode) || each.is_a?(Prism::KeywordHashNode) || each.is_a?(Prism::ForwardingArgumentsNode)) || (each.is_a?(Prism::KeywordHashNode) && each.elements.any? { _1.is_a?(Prism::AssocNode) }) }
      return if name == "new" && sure && !@built
      return if on && (constant?(on) ? !controller_class?(on) : other_class?(on, scope))
      if on.nil? || on.slice.match?(/\A(?:self|(?:self\.)?class)\z/)
        # A module's own `new` is that of any class it extends.
        return @held.(scope.owner.to_s) == "module" && !on&.slice.to_s.end_with?("class") ? @leaks << ANY : leak(scope)
      end
      return if on.slice == "described_class" && !@tested

      @leaks << ANY
    end

    # Whether what stands for a class is shown to be no controller's: an
    # association of a model, a parameter that every call gives such a class,
    # or a def that looks a class up in a module of the app's without one.
    # @rbs on: Prism::Node
    # @rbs scope: Scope
    #: (Prism::Node, Scope) -> bool
    def other_class?(on, scope)
      case on
      when Prism::LocalVariableReadNode then scope.given.include?(on.name.to_s) && given_classes?(scope.name.to_s, on.name)
      when Prism::CallNode
        name = on.name.to_s
        return @relations.include?(name) unless on.receiver.nil?

        found = @defs.fetch(name, [])
        body = found.first&.body
        found.size == 1 && body.is_a?(Prism::StatementsNode) && body.body.size == 1 && looked_up?(body.body.first)
      else false
      end
    end

    # @rbs name: String
    # @rbs parameter: Symbol
    #: (String, Symbol) -> bool
    def given_classes?(name, parameter)
      defs = @defs.fetch(name, [])
      one = defs.first
      return false if one.nil? || defs.size > 1 || @spelled.include?(name) || @words.any? { _1.include?(name) }
      return false if all(one).any? { |node| node.class.name.to_s.match?(/LocalVariable\w*(?:Write|Target)Node\z/) && node.slice.start_with?(parameter.to_s) }

      at = one.parameters&.requireds&.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == parameter } or return false
      @calls.fetch(name, []).all? do |call|
        given = call.arguments&.arguments || []
        given.first(at + 1).none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) } && constant?(given[at]) && !controller_class?(given.fetch(at))
      end
    end

    # `Kernel.const_get "Shops::#{name}"`, where the app writes the module
    # and no controller stands in it.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def looked_up?(node)
      return false unless node.is_a?(Prism::CallNode) && node.name == :const_get

      text = node.arguments&.arguments&.first
      start = text.is_a?(Prism::InterpolatedStringNode) ? text.parts.first : text
      top = start.is_a?(Prism::StringNode) ? start.unescaped[/\A(?:::)?([A-Z]\w*)::/, 1] : nil
      return false if top.nil?

      inside = @nodes.select { |each| (each.is_a?(Prism::ModuleNode) || each.is_a?(Prism::ClassNode)) && each.constant_path.slice.delete_prefix("::").split("::").first == top }
      inside.any? && inside.flat_map { all(_1) }.none? { _1.is_a?(Prism::ClassNode) && controller_class?(_1.constant_path) }
    end

    # Code in a string runs on the self around it, or on another's.
    # @rbs given: Array[Prism::Node]
    # @rbs scope: Scope
    # @rbs own: bool
    #: (Array[Prism::Node], Scope, bool) -> void
    def evaluated(given, scope, own)
      code = given.first or return
      text = code.is_a?(Prism::StringNode) ? code.unescaped : filled(code)
      return @leaks << ANY if text.nil?

      code = Trees.parse(text).value
      @leaks << ANY if all(code).any? { renames?(_1) }
      read(code, own ? scope : scope.with(owner: ANY, object: true), true)
    end

    # The text of a string where each value put in is a part of a name, as in
    # `def #{name}` and `self.#{name}`; nil for any other.
    # @rbs code: Prism::Node
    #: (Prism::Node) -> String?
    def filled(code)
      return nil unless code.is_a?(Prism::InterpolatedStringNode)

      text = +""
      code.parts.each do |part|
        if part.is_a?(Prism::StringNode) then text << part.unescaped
        elsif text.match?(/(?:\bdef |[\w.@])\z/) then text << "name"
        else return nil
        end
      end
      text
    end

    # A lambda given to a macro of the class around it runs on its objects.
    # @rbs node: Prism::Node
    # @rbs call: Prism::CallNode
    # @rbs scope: Scope
    #: (Prism::Node, Prism::CallNode, Scope) -> void
    def argument(node, call, scope)
      return (@leaks << ANY if renamed?(call)) if rack?(node)

      own = scope.owner && !scope.object && call.receiver.nil?
      case node
      when Prism::LambdaNode
        return read(node, scope, true) unless own

        read(node.parameters, scope, true)
        read(node.body, scope.with(object: true), true)
      when Prism::KeywordHashNode then node.elements.each { argument(_1, call, scope) }
      when Prism::AssocNode
        read(node.key, scope, true)
        argument(node.value, call, scope)
      else read(node, scope, true)
      end
    end

    # The class that a load hook of Rails runs the block of a call on. An
    # option, such as `yield: true`, leaves self as it was.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def loaded(node)
      given = node.arguments&.arguments || []
      name = given.first
      return unless node.name == :on_load && node.receiver&.slice&.delete_prefix("::") == "ActiveSupport"

      LOADED[name.unescaped] if !@hooked && given.size == 1 && name.is_a?(Prism::SymbolNode)
    end

    # The scope of a call's block: the def's own where the call is known to
    # run it in place, the class's objects where a macro of the class takes
    # it, and any object else.
    # @rbs scope: Scope
    # @rbs name: String
    # @rbs on: Prism::Node?
    #: (Scope, String, Prism::Node?) -> Scope
    def around(scope, name, on)
      own = on.nil? || on.is_a?(Prism::SelfNode)
      # The block of `Module.new` runs on the module, and a proc on what it is given to.
      return scope.with(owner: ANY, object: false, name: nil) if name == "new" && %w[Class Module].include?(on&.slice.to_s.delete_prefix("::"))
      return scope.with(owner: ANY, object: true) if scope.owner.nil? || (own && %w[proc lambda].include?(name)) || (name == "new" && on&.slice.to_s.delete_prefix("::") == "Proc") || name == "refine" || (name == "define_method" && !own) || (MOVES.include?(name) && !own)
      return scope.with(object: true) if here?(name, own)

      scope.with(owner: ANY, object: true)
    end

    # A callback that takes a parameter, or an object that Rails calls with
    # the controller, has it under another name.
    # @rbs node: Prism::CallNode
    # @rbs scope: Scope
    #: (Prism::CallNode, Scope) -> void
    def callback(node, scope)
      on = node.receiver
      parts = [*(node.arguments&.arguments || []), node.block].compact #: Array[Prism::Node]
      return if parts.all? { named?(_1, scope) }

      # On a receiver it is a callback of another class, but for the one that
      # a hook of Ruby's hands the module.
      own = on.nil? || on.is_a?(Prism::SelfNode) || (on.is_a?(Prism::LocalVariableReadNode) && scope.hook.include?(on.name.to_s))
      own ? leak(scope) : @leaks << ANY
    end

    # Whether what a callback is given gets the controller under its name or
    # not at all.
    # @rbs node: Prism::Node
    # @rbs scope: Scope
    #: (Prism::Node, Scope) -> bool
    def named?(node, scope)
      return true if LITERALS.any? { node.is_a?(_1) } || (scope.name && parameter?(node, scope.given))

      case node
      when Prism::KeywordHashNode, Prism::HashNode, Prism::ArrayNode then node.elements.all? { named?(_1, scope) }
      when Prism::AssocNode
        key = node.key
        (key.is_a?(Prism::SymbolNode) && PLAIN.include?(key.unescaped)) || named?(node.value, scope)
      when Prism::BlockNode, Prism::LambdaNode then names(node).all? { _1&.match?(NAMED) }
      when Prism::BlockArgumentNode then node.expression.is_a?(Prism::SymbolNode)
      # `1.minute`, and a text of what is no controller.
      when Prism::CallNode then LITERALS.any? { |kind| node.receiver.is_a?(kind) }
      when Prism::InterpolatedStringNode then true
      else false
      end
    end

    # The names of a block's parameters, nil for one without a plain name.
    # @rbs block: Prism::BlockNode | Prism::LambdaNode
    #: (Prism::BlockNode | Prism::LambdaNode) -> Array[Symbol?]
    def names(block)
      written = block.parameters
      return [] if written.nil?
      return [nil] unless written.is_a?(Prism::BlockParametersNode)

      (written.parameters&.compact_child_nodes || []).map { _1.is_a?(Prism::RequiredParameterNode) ? _1.name : nil }
    end

    # The names under which a call that is none of Ruby's own iterators hands
    # its block a value.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> void
    def foreign(block)
      names = block.parameters&.slice.to_s.scan(/[a-z_]\w*/).map { _1.to_s.to_sym }
      (@foreign[@path] ||= Set.new).merge(names)
    end

    # Notes the blocks and lambdas of a text that name no parameter, where
    # another call than one of Ruby's own iterators hands them the value.
    # @rbs path: String
    # @rbs nodes: Array[Prism::Node]
    #: (String, Array[Prism::Node]) -> void
    def implicit(path, nodes)
      nodes.each do |node|
        next unless (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && !@handed.include?(node)

        case (given = node.parameters)
        when Prism::ItParametersNode then its(node).each { |each| @strange << [path, each.location.start_offset] }
        when Prism::NumberedParametersNode then (@foreign[path] ||= Set.new).merge((1..given.maximum).map { :"_#{_1}" })
        end
      end
    end

    # The reads of the `it` that a block or a lambda gives, and not one inside it.
    # @rbs block: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def its(block)
      found = block.compact_child_nodes
      found.each do |node|
        next if (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && node.parameters.is_a?(Prism::ItParametersNode)

        found.concat(node.compact_child_nodes)
      end
      found.select { _1.is_a?(Prism::ItLocalVariableReadNode) }
    end

    # Whether a node reads the whole Rack env of a request. `Rails.env` is
    # the name of an environment.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def rack?(node)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then ENVS.include?(node.name)
      when Prism::CallNode then node.name == :env && node.arguments.nil? && node.block.nil? && !constant?(node.receiver)
      else false
      end
    end

    # Whether a def of the app may take what the call is given, under a name
    # that does not say it is a Rack env. Each Rack app has a `call`, and takes
    # one as `env` by custom.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def renamed?(call)
      # The class of a library's takes it for what it is.
      return false if call.name == :new && constant?(call.receiver) && @held.("::#{call.receiver&.slice.to_s.delete_prefix("::")}") != "class"

      @defs.fetch(call.name == :new ? "initialize" : call.name.to_s, []).any? { |each| !(call.name == :call && parameters(each).size == 1) && !parameters(each).empty? && !parameters(each).include?("env") }
    end
  end
end
