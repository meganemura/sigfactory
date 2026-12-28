# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "controller_reach"

require_relative "doubts/made_objects"
require_relative "literal"
require_relative "trees"

module Sigfactory
  # Pure: the app's Ruby texts in, the methods whose value no call by name
  # reads, out. `-> void` says that much and no more: it names no class, and it
  # takes the place of an untyped result alone.
  #
  # The rule is an allowlist over each place that names the method, on any
  # receiver. The value is dropped where the call is a statement with another
  # after it, where it is what a def gives whose own value is dropped, and where the method is a
  # plain symbol of a callback macro of Rails. Every other place reads it:
  # a condition, an argument, a variable, the end of a block, a string or a
  # symbol of the name, a template.
  #
  # A block or a lambda written in such a macro runs the same way, so the
  # end of its body drops the value too, and so does that of `with:` in
  # `rate_limit` and `rescue_from`. What a block of `respond_to` ends with is
  # what `respond_to` gives.
  #
  # It says nothing of a call that computes the name, as `send(name)` does:
  # no checker follows one, so its value is untyped there, and `void`, which
  # holds every value, refuses nothing. A name that is spelled counts on a
  # receiver with no type too, since the receiver may gain one. For an action
  # it does not: the value is untyped at that call either way, `show`,
  # `destroy`, and `save` are names that most objects answer, and a run where
  # the receiver has a type reads the call again.
  #
  # Rails drops what an action gives, so an action needs no caller, and only
  # the places that can reach it on the controller itself count, since
  # `create` and `update` are names that every app reads somewhere. A symbol
  # of its name is one of those places only where it names a method to a call
  # (send, delegate, &:show, a macro of its class), or where code sends to
  # self a name it computes, since `kind: :create` is data. What Active
  # Record runs of a migration is dropped the same way. So is what the queue
  # runs of a job, where only `perform_now` hands the value of `perform` on,
  # and what Action Cable runs of a channel. It asks the caller
  # for the methods and for which owners share an object, and knows Prism and nothing of Steep or files.
  class VoidResults
    # A place that names a method. how is "dropped", "read", "given" (it is
    # what the def at line gives), or "symbol" (written, with no call that
    # takes it for a method). owner is the class self is
    # of there, or the one the checker gave the receiver, NONE for a value
    # that is no object of the app's, UNKNOWN for one the checker gave no type, and ANY where nothing shows it. counts
    # is how many positional arguments the call may pass, nil where that is
    # not shown, keys says that it writes a keyword, open that it
    # reaches no private method, and apart that the receiver's text names no
    # controller (ControllerReach). on is a receiver that the checker gave no
    # type.
    Place = Data.define(
      :name, #: String
      :how, #: String
      :path, #: String
      :line, #: Integer?
      :owner, #: String?
      :counts, #: Array[Integer]?
      :keys, #: bool
      :open, #: bool
      :apart, #: bool
      :on #: Prism::Node?
    )

    # A method the caller asks about: where its defs open, whether it may be
    # void as far as its types and its family go, whether it is private, and
    # whether Rails runs it itself, as an action or a migration, through
    # which methods of its own, and inside which around callbacks.
    Asked = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :places, #: Array[[String, Integer]]
      :hidden, #: bool
      :action, #: bool
      :through, #: Array[String]
      :arounds #: Array[String]
    )

    # The macros of Rails that run each symbol they take and drop its value,
    # by the module that a class holds where they are Rails' own.
    ACTION = "AbstractController::Callbacks" #: String
    RECORD = "ActiveRecord::Callbacks" #: String
    JOB = "ActiveJob::Callbacks" #: String
    CHANNEL = "ActionCable::Channel::Callbacks" #: String
    MACROS = {
      ACTION => %w[before_action after_action around_action prepend_before_action prepend_after_action prepend_around_action
                   append_before_action append_after_action append_around_action],
      RECORD => %w[before_validation after_validation before_save around_save after_save before_create around_create after_create
                   before_update around_update after_update before_destroy around_destroy after_destroy after_initialize after_find after_touch
                   before_commit after_commit after_create_commit after_update_commit after_destroy_commit after_save_commit after_rollback validate],
      JOB => %w[before_enqueue around_enqueue after_enqueue before_perform around_perform after_perform],
      CHANNEL => %w[before_subscribe on_subscribe after_subscribe before_unsubscribe on_unsubscribe after_unsubscribe]
    }.freeze #: Hash[String, Array[String]]
    HOSTS = MACROS.flat_map { |host, names| names.map { [_1, host] } }.to_h.freeze #: Hash[String, String]

    # The options of those macros that name actions and run nothing.
    ACTIONS = %w[only except].freeze #: Array[String]
    # The calls whose first argument names a template or an action.
    RENDERS = %w[render redirect_to].freeze #: Array[String]
    # The macros of actionpack-page_caching and actionpack-action_caching,
    # which take the names of actions and run none.
    CACHES = %w[caches_page caches_action].freeze #: Array[String]
    # The options of a macro that name a method whose value it reads.
    CONDITIONS = %w[if unless].freeze #: Array[String]
    ANY = "*" #: String
    # Self in a block outside every class and def.
    LOOSE = "*block" #: String
    NONE = "-" #: String
    UNKNOWN = "?" #: String
    # The modules of Rails that hold `rate_limit` and `respond_to`.
    LIMITS = "ActionController::RateLimiting" #: String
    RESPONDS = "ActionController::MimeResponds" #: String
    # What Active Record runs of a migration, each time as a statement.
    MIGRATES = %w[up down change].freeze #: Array[String]
    MIGRATION = "ActiveRecord::Migration" #: String
    # Rails' own methods that run an action, and a migration. An override in
    # the app may read what they give.
    RUNS_ACTION = %w[process_action send_action].freeze #: Array[String]
    RUNS_MIGRATION = %w[exec_migration migrate revert].freeze #: Array[String]
    # Those that run a job's perform, and a channel's methods.
    RUNS_JOB = %w[perform_now _perform_job execute].freeze #: Array[String]
    RUNS_CHANNEL = %w[perform_action dispatch_action subscribe_to_channel unsubscribe_from_channel].freeze #: Array[String]
    # Those of them that code runs by a name, as `map(&:perform_now)`. The
    # text of such a name may read what they give.
    GIVES = { RUNS_JOB => %w[perform_now _perform_job], RUNS_CHANNEL => RUNS_CHANNEL }.freeze #: Hash[Array[String], Array[String]]
    # The other ways of Rails to read what runs a job or a channel, by the
    # word alone: a callback around the run set by the name of its event, a
    # run of the callbacks written out, and the calls that take a command to
    # its channel. They are rare, and each has more forms than one.
    WAYS = {
      RUNS_JOB => [[/\b(?:set|run|reset|define_model)_callbacks?\b/, /\b(?:perform|execute)\b/]],
      RUNS_CHANNEL => [[/\b(?:set|run|reset|define_model)_callbacks?\b/, /\b(?:subscribe|unsubscribe|command)\b/],
                       [/\b(?:execute_command|handle_channel_command|around_command)\b/]]
    }.freeze #: Hash[Array[String], Array[Array[Regexp]]]
    RUNS_CONNECTION = %w[handle_open handle_close].freeze #: Array[String]
    # What Action Cable runs of a connection, each time as a statement.
    CONNECTION = "ActionCable::Connection::Base" #: String
    CONNECTS = %w[connect disconnect].freeze #: Array[String]
    RUNS = [*RUNS_ACTION, *RUNS_MIGRATION, *RUNS_JOB, *RUNS_CHANNEL, *RUNS_CONNECTION].freeze #: Array[String]
    # What it runs of a channel beside its actions.
    SUBSCRIBES = %w[subscribed unsubscribed].freeze #: Array[String]
    # The calls that hand the value of a channel's method on: Action Cable's
    # own on any object, with the name of an action in the data, and by
    # each, that of its test case on self, with the name as an argument.
    HANDS_ON = { "perform_action" => "perform", "dispatch_action" => "perform", "unsubscribe_from_channel" => "unsubscribe" }.freeze #: Hash[String, String]
    EVERY = "*every" #: String
    # The calls that run their block and give what it gives, or drop it:
    # Active Record's on a class, and those of a Rails test. None looks at
    # the value.
    WRAPS = %w[transaction uncached].freeze #: Array[String]
    CHECKS = %w[assert_difference assert_no_difference assert_changes assert_no_changes assert_nothing_raised assert_raises assert_raise
                assert_enqueued_jobs assert_no_enqueued_jobs assert_enqueued_with assert_performed_jobs assert_no_performed_jobs assert_performed_with
                assert_enqueued_emails assert_no_enqueued_emails assert_emails assert_no_emails assert_broadcasts assert_no_broadcasts assert_broadcast_on
                assert_queries_count assert_no_queries perform_enqueued_jobs].freeze #: Array[String]
    # The calls that take the name of a method.
    NAMED = %w[send public_send __send__ try try! method public_method instance_method public_instance_method alias_method
               to_enum enum_for layout delegate def_delegator def_delegators def_instance_delegator def_instance_delegators helper_method reduce inject].freeze #: Array[String]
    # The calls that run a method by a name, for where the name is computed.
    SENDS = %w[send public_send __send__ try try! method public_method instance_method public_instance_method].freeze #: Array[String]
    # The ones that run a public method alone.
    PUBLIC_SENDS = %i[public_send try try! public_method public_instance_method].freeze #: Array[Symbol]
    # More arguments than a call writes.
    MANY = 1_000_000 #: Integer
    # The classes that say nothing of an object.
    ROOTS = %w[::Object ::BasicObject ::Kernel].freeze #: Array[String]
    EVALS = %w[eval class_eval module_eval instance_eval].freeze #: Array[String]
    # The calls that take a def for its name and run nothing by it.
    VISIBILITY = %w[private public protected module_function private_class_method public_class_method].freeze #: Array[String]
    # The calls whose block runs on another self.
    MOVES = %w[instance_eval instance_exec class_eval class_exec module_eval module_exec].freeze #: Array[String]

    # The words of a call or a hook that gives the names of methods.
    LISTS = /\A(?:(?:public_|private_|protected_)?instance_methods|(?:public_|private_|protected_|singleton_)?methods|(?:singleton_)?method_added)\z/ #: Regexp
    LOOKS = /\A(?:expect|assert\w*|refute\w*)\z/ #: Regexp

    # What the walk is in: the class or module written around it, the line
    # of the def, its name, whether it is directly in a class body, and
    # whether a block is around it in the def.
    Frame = Data.define(
      :owner, #: String?
      :line, #: Integer?
      :name, #: String?
      :body, #: bool
      :block #: bool
    )

    TOP = Frame.new(owner: nil, line: nil, name: nil, body: false, block: false) #: Frame

    # @rbs @path: String
    # @rbs @found: Array[Place]
    # @rbs @defined: Set[String]
    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @remade: Hash[String, bool]
    # @rbs @given: Hash[String, bool]
    # @rbs @spelled: Set[String]?
    # @rbs @listed: bool -- whether some text asks a class or an object for the names of its methods, or is told each one
    # @rbs @texts: Hash[String, String]
    # @rbs @pages: Hash[String, String]
    # @rbs @open_calls: Array[[String, Prism::Node?, String, Prism::CallNode]]?
    # @rbs @holds: ^(String, String) -> bool
    # @rbs @types: Hash[[String, Integer, String], Array[String]]
    # @rbs @shapes: Hash[[String, Integer], Range[Integer]]
    # @rbs @assigned: Set[String]
    # @rbs @keyed: Set[[String, Integer]]
    # @rbs @opened: Hash[[String, Integer], Integer]
    # @rbs @jobs: Array[[String?, String]] -- the class and the name of each around callback of a job, "" for one that may read the value
    # @rbs @runner: String? -- the name of the block that the around callback read now was handed
    # @rbs @ran: Integer -- how often its value was dropped
    # @rbs @classes: Hash[String, Array[String]]
    # @rbs @overrides: Hash[String, Array[[String?, bool]]]
    # @rbs @computing: Hash[String, Array[String]]
    # @rbs @senders: Hash[String, Array[String]]
    # @rbs @forwards: bool
    # @rbs @caches: Set[String]
    # @rbs @named: Hash[String, Array[Place]]
    # @rbs @words: Array[String] -- the texts that are no Ruby the checker reads
    # @rbs @ways: Hash[Array[String], bool]
    # @rbs @yields: Hash[String, Array[String]]
    # @rbs @above: Hash[String, String?]
    # @rbs @reach: ControllerReach
    # @rbs @page: bool
    # @rbs @made: MadeObjects?

    # What says of a receiver whether it may be a controller.
    attr_reader :reach #: ControllerReach

    # texts are the app's Ruby, checked or not; pages the Ruby that its
    # templates compile to; words the texts that are not read as code; holds says whether a class of the app
    # holds a module of Rails.
    # @rbs texts: Hash[String, String]
    # @rbs pages: Hash[String, String]
    # @rbs words: Array[String]
    # @rbs holds: ^(String, String) -> bool
    # @rbs types: Hash[[String, Integer, String], Array[String]] -- by the path, line, and name of a call, what the checker gave its receivers
    # @rbs definitions: Array[Redefined::Definition] -- every definition the texts make
    # @rbs relations: Set[String] -- the names of the models' associations
    # @rbs code: Array[String] -- the parts of words that are code and no data
    # @rbs owned: (^(String) -> String?)? -- "class" or "module" for a name of the app's own that the booted app holds
    # @rbs mixed: ^(String, String) -> bool -- whether the booted app shows a module on what holds another
    # @rbs classes: Array[String] -- the full name of each class and module of the app's own
    #: (Hash[String, String], Hash[String, String], Array[String], ^(String, String) -> bool, ?Hash[[String, Integer, String], Array[String]], ?definitions: Array[Redefined::Definition], ?relations: Set[String], ?code: Array[String], ?owned: (^(String) -> String?)?, ?mixed: ^(String, String) -> bool, ?classes: Array[String]) -> void
    def initialize(texts, pages, words, holds, types = {}, definitions: Redefined.definitions(texts), relations: Set.new, code: words, owned: nil, mixed: ->(_, _) { true }, classes: [])
      @texts = texts
      @pages = pages
      @words = words
      @ways = {}
      @holds = holds
      @types = types
      @shapes = {}
      @keyed = Set.new
      @assigned = Set.new
      @opened = Hash.new(0)
      @jobs = []
      @runner = nil
      @ran = 0
      @classes = classes.map { "::#{_1.delete_prefix("::")}" }.group_by { _1.split("::").last.to_s }
      @overrides = {}
      @computing = {}
      @senders = {}
      @forwards = false
      @caches = Set.new
      @path = ""
      @found = []
      @yields = {}
      @above = {}
      @page = false
      @made = nil
      @definitions = definitions.reject { _1.def || _1.label.start_with?("prepend") }
      @remade = {}
      @given = {}
      @listed = false
      @reach = ControllerReach.new(texts.merge(pages), code, relations: relations, held: owned, mixed: mixed, made: ->(name) { given?(name) })
      trees = texts.transform_values { Trees.parse(_1).value }
      @defined = Set.new
      trees.each do |path, tree|
        defined_in(path, tree)
        computed_in(path, tree, nil, false, nil)
      end
      trees.each do |path, tree|
        @path = path
        walk(tree, "dropped", TOP)
      end
      # Action View may take what a template ends with for its text.
      @page = true
      pages.each do |path, text|
        @path = path
        walk(Trees.parse(text).value.statements, "read", TOP)
      end
      words.each do |text|
        text.scan(/#{Literal::WORD}[?!]?/o).uniq.each { |word| note(word.to_s, "read", nil, TOP) }
        # Self is no controller there, and what stands before a dot may be
        # one, but for a class, as in `Password.create`.
        text.scan(/(\b[A-Z]\w*)?\s*\.\s*(#{Literal::WORD}[?!]?)/o) do
          before, word = $1.to_s, $2.to_s
          held = before.match?(/[a-z]/) && !@assigned.include?(before)
          note(word, "read", nil, TOP.with(owner: held ? "singleton(#{ANY})" : ANY))
        end
      end
      @named = @found.group_by(&:name)
    end

    # The methods whose value nobody reads: the largest set in which each
    # one is only read by another of the set, since a ring of methods that
    # give each other's value gives it to nobody. called says of the class a
    # call stands in whether it, or an object of it, answers with the owner's
    # methods, as a class does with those of a concern's `class_methods`.
    # @rbs asked: Array[Asked]
    # @rbs related: ^(String?, String) -> bool
    # @rbs called: ^(String?, String) -> bool
    # @rbs helpers: Set[String]
    #: (Array[Asked], ^(String?, String) -> bool, ?called: ^(String?, String) -> bool, ?helpers: Set[String]) -> Array[Asked]
    def dropped(asked, related, called: related, helpers: Set.new)
      left = asked.select { |method| candidate?(method, related, called, helpers) }
      loop do
        lines = left.flat_map(&:places).to_set
        kept = left.select { |method| places(method, related).all? { |place| place.how != "given" || lines.include?([place.path, place.line]) } }
        return kept if kept.size == left.size

        left = kept
      end
    end

    # The places that may call a method on a controller, but for Rails' own
    # dispatch, or nil where the texts do not show them all: a controller is
    # handed on, or a name that the text computes may be called on one. A
    # symbol that no call takes for a method is no place, and neither is one
    # that a callback macro takes.
    # @rbs method: Asked
    # @rbs related: ^(String?, String) -> bool
    #: (Asked, ^(String?, String) -> bool) -> Array[Place]?
    def callers(method, related)
      return nil if @forwards || @reach.leaks.any? { reaches?(_1, method.owner, related) }
      return nil if open_calls.any? { |path, receiver, on, _| !(receiver && @reach.apart?(path, receiver)) && reaches?(on, method.owner, related) }

      places(method, related).reject { |place| place.how == "symbol" || (place.how == "dropped" && place.line.nil?) }
    end

    # The place of a send by a name that the texts do not spell, or of a text
    # run as code, that may run a method named among these on an object of the
    # class, nil with none. Where a controller is handed on (leaks), any object
    # may be one. A public_send reaches no private method and is not asked
    # about, and neither is a send whose names the block gives.
    # @rbs owner: String
    # @rbs names: Set[String]
    # @rbs related: ^(String?, String) -> bool
    # @rbs &given: (String, String, Prism::Node) -> Array[String]?
    #: (String, Set[String], ^(String?, String) -> bool) { (String, String, Prism::Node) -> Array[String]? } -> String?
    def computed_call(owner, names, related, &given)
      handed = @reach.leaks.any? { reaches?(_1, owner, related) }
      found = open_calls.find do |path, receiver, on, node|
        next false if PUBLIC_SENDS.include?(node.name) || !reaches?(on, owner, related) || (receiver && !handed && @reach.apart?(path, receiver))

        first = node.arguments&.arguments&.first
        next true unless first && SENDS.include?(node.name.to_s)
        asked = given.call(path, (@texts[path] || @pages[path]).to_s, first)
        next (names & asked).any? if asked

        shape = VoidResults.name_shape(first)
        names.any? { shape.match?(_1) }
      end
      found && "#{found.first}:#{found.last.location.start_line}"
    end

    # The names of the defs of a text that spell a word.
    # @rbs text: String
    # @rbs word: String
    #: (String, String) -> Array[String]
    def self.defs_with(text, word)
      return [] unless text.include?(word)

      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each { |node| nodes.concat(node.compact_child_nodes) }
      nodes.filter_map { |node| node.name.to_s if node.is_a?(Prism::DefNode) && node.slice.include?(word) }
    end

    # The names that a node may give, as far as its text spells them.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Regexp
    def self.name_shape(node)
      parts = node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode) ? node.parts : [node]
      /\A#{parts.map { |part| part.is_a?(Prism::StringNode) ? Regexp.escape(part.unescaped) : ".*" }.join}\z/m
    end

    private

    # The calls that run a method or a text that is not spelled there, each
    # with its receiver, where it has one, and the class that self or the
    # receiver is of, and the call itself.
    #: () -> Array[[String, Prism::Node?, String, Prism::CallNode]]
    def open_calls
      @open_calls ||= (@texts.to_a + @pages.to_a).flat_map do |path, text|
        found = [] #: Array[[String, Prism::Node?, String, Prism::CallNode]]
        queue = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, String?]]
        while (pair = queue.pop)
          node, owner = pair
          owner = inside(node, owner) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          node.compact_child_nodes.each { queue << [_1, owner] }
          next unless node.is_a?(Prism::CallNode) && open?(node)

          receiver = node.receiver
          # A bare `new` makes one of the class around it.
          own = receiver.nil? || receiver.is_a?(Prism::SelfNode) || (receiver.is_a?(Prism::CallNode) && receiver.name == :new && receiver.receiver.nil?) #: bool
          # A template's self is its view.
          next if own && @pages.key?(path)

          found << [path, own ? nil : receiver, own ? owner || ANY : ANY, node]
        end
        found
      end
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def open?(node)
      name = node.name.to_s
      first = node.arguments&.arguments&.first
      return !first.nil? && !first.is_a?(Prism::SymbolNode) && !first.is_a?(Prism::StringNode) if SENDS.include?(name)
      return false unless EVALS.include?(name) || MOVES.include?(name)

      node.block.is_a?(Prism::BlockArgumentNode) || (EVALS.include?(name) && !first.nil? && !first.is_a?(Prism::StringNode))
    end

    # Whether every place but those at the end of a def drops the value. A
    # writer that a macro made has no def to show, and needs none: what it
    # gives shows at its calls alone.
    # @rbs method: Asked
    # @rbs related: ^(String?, String) -> bool
    # @rbs called: ^(String?, String) -> bool
    # @rbs helpers: Set[String]
    #: (Asked, ^(String?, String) -> bool, ^(String?, String) -> bool, Set[String]) -> bool
    def candidate?(method, related, called, helpers)
      return false if (method.places.empty? && !method.name.match?(/\w=\z/)) || method.places.any? { @opened[_1] > 1 }
      return false if method.through == RUNS_CHANNEL && @named.key?(EVERY)
      return false if GIVES.fetch(method.through, []).any? { |name| @named.fetch(name, []).any? { _1.line.nil? && _1.counts.nil? && _1.how != "dropped" } }
      return false if WAYS.key?(method.through) && (way?(method.through) || behind?(method.name))
      return false if method.name == "perform" && !@jobs.all? { |owner, around| handed?(around) || !reaches?(owner, method.owner, related) }
      return false if method.action && !(method.arounds.all? { handed?(_1) } && method.through.all? { |name| passed?(name, method, related) })

      found = places(method, related)
      # The API class need not include its helpers. A route's call
      # can reach one if the checker resolved it on the endpoint.
      if !method.singleton && helpers.include?("#{method.owner}##{method.name}")
        return false if open_calls.any? do |_, _, _, call|
          first = call.arguments&.arguments&.first
          !first || !SENDS.include?(call.name.to_s) || VoidResults.name_shape(first).match?(method.name)
        end

        return !found.empty? && found.all? { _1.how == "dropped" }
      end

      # A call that only the method itself makes, as its own super, does not
      # say that the app is what calls it.
      return false if !method.action && found.none? { !(_1.how == "given" && method.places.include?([_1.path, _1.line])) && reaches?(_1.owner, method.owner, called) }
      found.all? { |place| %w[dropped given].include?(place.how) || (method.action && place.how == "symbol" && @computing.fetch(place.path, []).none? { reaches?(_1, method.owner, related) }) }
    end

    # Whether a body that is no def takes the name, as the block of
    # `define_singleton_method(:present)`, in a text where a super may read
    # what the def behind it gives.
    # @rbs name: String
    #: (String) -> bool
    def behind?(name) = @definitions.any? { |one| one.names&.any? { _1 === name } && @texts.fetch(one.path, "").match?(/\bsuper\b/) }

    # Whether a text names one of the other ways to what runs the method.
    # @rbs through: Array[String]
    #: (Array[String]) -> bool
    def way?(through)
      @ways.fetch(through) do
        texts = [*@texts.values, *@pages.values, *@words].map(&:scrub)
        @ways[through] = WAYS.fetch(through).any? { |said| texts.any? { |text| said.all? { text.match?(_1) } } }
      end
    end

    # Whether the call may run the method: a call with a receiver runs no
    # private one, and Ruby raises where the arguments are too many or few.
    # @rbs method: Asked
    # @rbs place: Place
    #: (Asked, Place) -> bool
    def takes?(method, place)
      return false if place.open && method.hidden

      counts = place.counts
      counts.nil? || method.places.empty? || method.places.any? { |at| fits?(at, counts, place.keys) }
    end

    # A def with no keywords takes the ones a call writes as one argument more.
    # @rbs at: [String, Integer]
    # @rbs counts: Array[Integer]
    # @rbs keys: bool
    #: ([String, Integer], Array[Integer], bool) -> bool
    def fits?(at, counts, keys)
      shape = @shapes[at] or return true
      counts = counts.last(1) if keys && !@keyed.include?(at)
      counts.any? { shape.cover?(_1) }
    end

    # How many positional arguments a def takes.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Range[Integer]
    def shape(node)
      parameters = node.parameters
      return 0..0 if parameters.nil?

      least = parameters.requireds.size + parameters.posts.size
      return least..MANY if parameters.rest || parameters.keyword_rest.is_a?(Prism::ForwardingParameterNode)

      least..(least + parameters.optionals.size)
    end

    # The places that may be a call of the method. Those of an action are
    # the ones where an object of its class may stand,
    # super in a def under it, and the symbols there: what an order answers
    # by the name `create` says nothing of it.
    # @rbs method: Asked
    # @rbs related: ^(String?, String) -> bool
    #: (Asked, ^(String?, String) -> bool) -> Array[Place]
    def places(method, related)
      found = @named.fetch(method.name, []).select { takes?(method, _1) }
      return found unless method.action

      # A receiver that names no controller is none, where no code hands
      # one on. That says nothing of a migration.
      apart = !@forwards && method.through == RUNS_ACTION && @reach.leaks.none? { reaches?(_1, method.owner, related) }
      # `perform` of a value with no type may be a job's: few names are as
      # rare on other objects.
      job = method.through == RUNS_JOB #: bool
      # An action of an object that a text makes from a class it does not name
      # runs with no callback ahead of it.
      made = lambda do |place|
        on = place.on
        method.through == RUNS_ACTION && !on.nil? && (@made ||= MadeObjects.new(@texts.merge(@pages))).made?(place.path, on)
      end #: ^(Place) -> bool
      found.select { |place| (made.call(place) || ((place.owner != UNKNOWN || job) && !(apart && place.apart))) && at_home?(place) && (place.owner != LOOSE || method.through != RUNS_MIGRATION) && (@forwards || !place.owner.to_s.start_with?("singleton(")) && reaches?(place.owner, method.owner, related) }
    end

    # Whether self may be a controller at the place: outside every class and
    # def, and in a template, it is none.
    # @rbs place: Place
    #: (Place) -> bool
    def at_home?(place) = !place.owner.nil? || !place.line.nil?

    # Whether self may answer with the owner's methods in the class or
    # module named. One that the caller does not know, as in a test, may
    # where the class it is written under does.
    # @rbs name: String?
    # @rbs owner: String
    # @rbs related: ^(String?, String) -> bool
    # @rbs seen: Array[String]
    #: (String?, String, ^(String?, String) -> bool, ?Array[String]) -> bool
    def reaches?(name, owner, related, seen = [])
      # A class that answers names it does not define may hand on to any.
      return true if name.nil? || [ANY, UNKNOWN, LOOSE, "singleton(#{ANY})"].include?(name) || seen.include?(name) || (@forwards && name.start_with?("singleton("))
      return false if name == NONE

      name = name.delete_prefix("singleton(").delete_suffix(")")
      return related.call(name, owner) unless @above.key?(name) && !related.call(name, name)

      above = @above[name]
      above ? reaches?(above, owner, related, [*seen, name]) : false
    end

    # Whether the app may answer the name in place of Rails, on any class.
    # @rbs name: String
    #: (String) -> bool
    def replaced?(name) = @defined.include?(name) || remade?(name)

    # Whether the app may reach the method of Rails that runs a handler or
    # a limit, and so what that one gives: it replaces it, or names it.
    # @rbs name: String
    #: (String) -> bool
    def taken?(name) = replaced?(name) || @texts.each_value.any? { _1.include?(name) }

    # Whether the app may give the name a body by another way than a def:
    # an alias, define_method, a string that is run, or a name that the
    # text computes and spells.
    # @rbs name: String
    #: (String) -> bool
    def remade?(name)
      @remade.fetch(name) do
        @remade[name] = @definitions.any? { |one| ClosedWorld.gives_in_sight?(one, name) { Outline.spelled_in(@texts.fetch(one.path), [name]).to_set } }
      end
    end

    # Whether the app may give a method that takes a block a body by another
    # way than a def. A name that a text computes may be spelled in any file,
    # as in a list that a constant holds, as a word of a longer string, or as
    # the name of a def, and a list of a module's methods may hold any.
    # @rbs name: String
    #: (String) -> bool
    def given?(name)
      @given.fetch(name) do
        @given[name] = @definitions.any? { |one| ClosedWorld.gives_in_sight?(one, name) { spelled } || (spelled && @listed && (one.names.nil? || ClosedWorld.gives?(one, name))) }
      end
    end

    # The names of the calls with a block that some text spells.
    #: () -> Set[String]
    def spelled
      @spelled ||= begin
        nodes = @texts.values.map { Trees.parse(_1).value } #: Array[Prism::Node]
        trees = nodes.dup
        names = Set.new #: Set[String]
        words = Set.new #: Set[String]
        # A test that only looks at such a list hands it to no definition.
        looked = Set.new.compare_by_identity #: Set[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::CallNode
            names << node.name.to_s if node.block
            looked.merge(node.arguments&.arguments || []) if node.name.match?(LOOKS)
            looked << node.receiver if node.receiver && node.name == :include?
            @listed = true if node.name.match?(LISTS) && !looked.include?(node)
          when Prism::DefNode
            words << node.name.to_s
            @listed = true if node.name.match?(LISTS)
          when Prism::StringNode, Prism::SymbolNode
            @listed = true if node.unescaped.scrub.match?(LISTS)
            node.unescaped.scrub.scan(/[a-zA-Z_]\w*[?!=]?/) { words << $~.to_s }
          end
        end
        (names & words) | trees.flat_map { Outline.spelled_names(_1, names.to_a) }
      end
    end

    # Whether an around callback of the app drops what the action gives it,
    # or gives it back to Rails, which drops it.
    # @rbs name: String
    #: (String) -> bool
    def handed?(name) = @defined.include?(name) && !remade?(name) && !@yields.fetch(name, []).include?("read")

    # The same of the overrides of Rails' own method that runs an action or
    # a migration: each has to hand on to Rails, since one that does not may
    # run the method by any name.
    # @rbs name: String
    # @rbs method: Asked
    # @rbs related: ^(String?, String) -> bool
    #: (String, Asked, ^(String?, String) -> bool) -> bool
    def passed?(name, method, related)
      return false if remade?(name)

      # A module that holds one may be put ahead of the class of Rails that
      # runs a job or a channel, in a text that names no class of the app.
      ahead = WAYS.key?(method.through) #: bool
      found = @overrides.fetch(name, []).select { |owner, handed| (owner && reaches?(owner, method.owner, related)) || (ahead && (handed || name != "execute")) }
      found.empty? || (found.all?(&:last) && !@yields.fetch(name, []).include?("read") && @named.fetch(name, []).all? { _1.how != "read" && _1.how != "symbol" })
    end

    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, Prism::Node) -> void
    def defined_in(path, node)
      queue = [node] #: Array[Prism::Node]
      while (part = queue.shift)
        queue.concat(part.compact_child_nodes)
        case part
        when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode then @assigned << part.name.to_s
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then @assigned << part.target.name.to_s
        when Prism::DefNode
          @defined << part.name.to_s
          @opened[[path, part.location.start_line]] += 1
          @shapes[[path, part.location.start_line]] = shape(part)
          @keyed << [path, part.location.start_line] if part.parameters && (part.parameters&.keywords&.any? || part.parameters&.keyword_rest)
        end
      end
    end

    # Where code runs a method by a name that the text does not spell there:
    # on self, any symbol of the file may be the name, and in a def, any
    # that a caller hands it. A send on self runs a method of that class. Also whether a class answers names it does not
    # define, so that a call on a constant may end at an object.
    # @rbs path: String
    # @rbs node: Prism::Node
    # @rbs name: String? -- of the def around the node
    # @rbs single: bool -- whether self is a class or a module there, or may be
    # @rbs owner: String? -- the class or module written around the node
    #: (String, Prism::Node, String?, bool, String?) -> void
    def computed_in(path, node, name, single, owner)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        single = node.is_a?(Prism::ModuleNode)
        owner = inside(node, owner)
      when Prism::SingletonClassNode then single = true
      when Prism::DefNode
        name = node.name.to_s
        # One of the app's own that hands on to the gem's is as good as it.
        @caches << name if CACHES.include?(name) && !passes?(node.body)
        @forwards = true if name == "method_missing" && (single || node.receiver)
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        @forwards = true if single && node.name == :delegate_missing_to
        if first && SENDS.include?(node.name.to_s) && !first.is_a?(Prism::SymbolNode) && !first.is_a?(Prism::StringNode)
          on = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? owner || ANY : ANY
          (@computing[path] ||= []) << on unless on == ANY
          # `[]` on a value of no type would make every `params[:show]` one.
          (@senders[name] ||= []) << on if name&.match?(/\A[a-zA-Z_]/)
        end
      end
      node.compact_child_nodes.each { computed_in(path, _1, name, single, owner) }
    end

    # @rbs name: String
    # @rbs how: String
    # @rbs line: Integer?
    # @rbs frame: Frame
    # @rbs counts: Array[Integer]?
    # @rbs keys: bool
    # @rbs open: bool
    # @rbs apart: bool
    # @rbs on: Prism::Node?
    #: (String, String, Integer?, Frame, ?counts: Array[Integer]?, ?keys: bool, ?open: bool, ?apart: bool, ?on: Prism::Node?) -> void
    def note(name, how, line, frame, counts: nil, keys: false, open: false, apart: false, on: nil)
      # Two defs on a line cannot be told apart.
      how = "read" if how == "given" && line && @opened[[@path, line]] > 1
      @found << Place.new(name: name, how: how, path: @path, line: line, owner: frame.owner, counts: counts, keys: keys, open: open, apart: apart, on: on)
    end

    # Reads a node whose value has the fate that how says.
    # @rbs node: Prism::Node?
    # @rbs how: String
    # @rbs frame: Frame
    #: (Prism::Node?, String, Frame) -> void
    def walk(node, how, frame)
      case node
      when nil then nil
      when Prism::ProgramNode then all(node.statements.body, "dropped", frame)
      when Prism::StatementsNode
        all(node.body[...-1] || [], "dropped", frame)
        walk(node.body.last, how, frame)
      when Prism::ParenthesesNode then walk(node.body, how, frame)
      when Prism::ClassNode, Prism::ModuleNode
        walk(node.superclass, "read", frame) if node.is_a?(Prism::ClassNode)
        inner = inside(node, frame.owner)
        # A module may be mixed into any class, so it is not in the list.
        @above[inner] = node.superclass&.slice&.then { "::#{_1.delete_prefix("::")}" } if node.is_a?(Prism::ClassNode) && (node.superclass || !@above.key?(inner))
        # `LIST = class Page ... end` takes the value of its last statement.
        walk(node.body, how == "dropped" ? how : "read", Frame.new(owner: inner, line: nil, name: nil, body: true, block: false))
      when Prism::SingletonClassNode
        walk(node.expression, "read", frame)
        walk(node.body, how == "dropped" ? how : "read", frame.with(line: nil, name: nil, body: false, block: false))
      when Prism::DefNode
        inner = frame.with(line: node.location.start_line, name: node.name.to_s, body: false, block: false)
        (@overrides[node.name.to_s] ||= []) << [frame.owner, passes?(node.body)] if RUNS.include?(node.name.to_s)
        walk(node.receiver, "read", frame)
        # A block with a name can be called, kept, and handed on.
        (@yields[node.name.to_s] ||= []) << "read" if node.parameters&.block
        walk(node.parameters, "read", inner)
        # Ruby gives the new object and never what initialize gives.
        walk(node.body, node.name == :initialize ? "dropped" : "given", inner)
      when Prism::ReturnNode
        values = node.arguments&.arguments || []
        # A block may become a method or a lambda, and then its return gives
        # the value to whoever runs it.
        fate = "read"
        fate = frame.name == "initialize" ? "dropped" : "given" if frame.line && !frame.block
        values.size == 1 ? walk(values.first, fate, frame) : all(values, "read", frame)
      when Prism::IfNode
        walk(node.predicate, "read", frame)
        walk(node.statements, how, frame)
        walk(node.subsequent, how, frame)
      when Prism::UnlessNode
        walk(node.predicate, "read", frame)
        walk(node.statements, how, frame)
        walk(node.else_clause, how, frame)
      when Prism::ElseNode then walk(node.statements, how, frame)
      when Prism::CaseNode, Prism::CaseMatchNode
        walk(node.predicate, "read", frame)
        node.conditions.each do |each|
          statements = each.is_a?(Prism::WhenNode) || each.is_a?(Prism::InNode) ? each.statements : nil
          all(each.compact_child_nodes - [statements].compact, "read", frame)
          walk(statements, how, frame)
        end
        walk(node.else_clause, how, frame)
      when Prism::BeginNode
        walk(node.statements, node.else_clause ? "dropped" : how, frame)
        walk(node.rescue_clause, how, frame)
        walk(node.else_clause, how, frame)
        body(node.ensure_clause&.statements, frame)
      when Prism::RescueNode
        all(node.exceptions, "read", frame)
        walk(node.reference, "read", frame)
        walk(node.statements, how, frame)
        walk(node.subsequent, how, frame)
      when Prism::RescueModifierNode
        walk(node.expression, how, frame)
        walk(node.rescue_expression, how, frame)
      when Prism::WhileNode, Prism::UntilNode
        walk(node.predicate, "read", frame)
        body(node.statements, frame)
      when Prism::LambdaNode
        all(node.compact_child_nodes, "read", elsewhere(frame).with(body: false, block: true))
      when Prism::BlockNode then all(node.compact_child_nodes, "read", elsewhere(frame).with(body: false, block: true))
      when Prism::SuperNode, Prism::ForwardingSuperNode
        note(frame.name.to_s, how, frame.line, frame)
        all(node.compact_child_nodes, "read", frame)
      when Prism::YieldNode
        (@yields[frame.name.to_s] ||= []) << how
        walk(node.arguments, "read", frame)
      when Prism::CallNode then call(node, how, frame)
      when Prism::AssocNode
        key = node.key
        # A pair that is no option of a call on self, as in a constant, may
        # reach a macro of any class.
        key.is_a?(Prism::SymbolNode) && CONDITIONS.include?(key.unescaped) ? handed(node, frame.with(owner: ANY)) : all(node.compact_child_nodes, "read", frame.with(body: false))
      when Prism::SymbolNode then literal(node.unescaped, frame)
      when Prism::AliasMethodNode, Prism::BlockArgumentNode then handed(node, node.is_a?(Prism::AliasMethodNode) ? frame : frame.with(owner: ANY))
      when Prism::StringNode
        text = node.unescaped.scrub
        literal(text, frame) if text.match?(/\A[a-zA-Z_]\w*[?!=]?\z/)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
        places_of(node.receiver, node.read_name.to_s, node.location.start_line, frame).each { note(node.read_name.to_s, "read", nil, _1) }
        all(node.compact_child_nodes, "read", frame)
      else all(node.compact_child_nodes, "read", frame.with(body: false))
      end
    end

    # The full name of a class or a module written in another.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    # @rbs owner: String?
    #: (Prism::ClassNode | Prism::ModuleNode, String?) -> String
    def inside(node, owner)
      name = node.constant_path.slice
      name.start_with?("::") || owner.nil? || owner == LOOSE ? "::#{name.delete_prefix("::")}" : "#{owner}::#{name}"
    end

    # A name written as a symbol or a string, in a class or a def, may be
    # sent to an object of any class.
    # @rbs name: String
    # @rbs frame: Frame
    #: (String, Frame) -> void
    def literal(name, frame) = note(name, "symbol", nil, frame.owner == LOOSE || (frame.owner.nil? && frame.line.nil?) ? frame.with(owner: nil) : frame.with(owner: ANY))

    # The same of each name in a node that a call takes for a method.
    # @rbs node: Prism::Node
    # @rbs frame: Frame
    #: (Prism::Node, Frame) -> void
    def handed(node, frame)
      queue = [node] #: Array[Prism::Node]
      while (part = queue.shift)
        queue.concat(part.compact_child_nodes)
        note(part.unescaped.scrub, "read", nil, frame) if part.is_a?(Prism::SymbolNode) || part.is_a?(Prism::StringNode)
      end
      all(node.compact_child_nodes, "read", frame.with(body: false))
    end

    # @rbs nodes: Array[Prism::Node]
    # @rbs how: String
    # @rbs frame: Frame
    #: (Array[Prism::Node], String, Frame) -> void
    def all(nodes, how, frame) = nodes.each { walk(_1, how, frame) }

    # The statements of a body whose value nobody takes.
    # @rbs node: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node?, Frame) -> void
    def body(node, frame) = walk(node, "dropped", frame)

    # @rbs node: Prism::CallNode
    # @rbs how: String
    # @rbs frame: Frame
    #: (Prism::CallNode, String, Frame) -> void
    def call(node, how, frame)
      name = node.name.to_s
      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      runs = false
      given = node.arguments&.arguments || []
      on = places_of(node.receiver, name, node.location.start_line, frame)
      counts = counted(given)
      last = given.last
      keys = last.is_a?(Prism::KeywordHashNode) && last.elements.any? { _1.is_a?(Prism::AssocNode) }
      receiver = node.receiver
      untyped = !@types.key?([@path, node.location.start_line, name])
      apart = !receiver.nil? && untyped && @reach.apart?(@path, receiver)
      # `shop.name = value` gives the value on its right wherever it stands,
      # to Ruby and to the checker, and never what `name=` returns.
      fate = node.attribute_write? ? "dropped" : how
      on.each do |place|
        note(name, fate, frame.line, place, counts: counts, keys: keys, open: !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode), apart: apart, on: (receiver if untyped || place.owner == UNKNOWN))
      end
      hands_on(node, name, given, how, on, frame)
      walk(node.receiver, "read", frame)
      # `memoize def total` hands the name on, as `memoize :total` does.
      given.each { note(_1.name.to_s, "read", nil, frame) if _1.is_a?(Prism::DefNode) } unless VISIBILITY.include?(name)
      run(given.first) if EVALS.include?(name) || (name == "new" && node.receiver&.slice.to_s.delete_prefix("::") == "ERB")

      given.each { handed(_1, frame.with(owner: ANY)) } if NAMED.include?(name)
      @senders.fetch(name, []).uniq.each { |one| given.each { |part| handed(part, frame.with(owner: one)) } }
      handed(node.receiver, frame.with(owner: ANY)) if name == "to_proc" && node.receiver
      if name == "[]" && parameters?(node.receiver, frame) && given.all?(Prism::SymbolNode)
        # A key of the request, which names no method.
      elsif own && callbacks?(name, frame)
        given.each { registered(_1, frame) }
        runs = true
      elsif own && RENDERS.include?(name) && !replaced?(name)
        first = given.first
        given = given.drop(1) if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
        given.each { |part| part.is_a?(Prism::KeywordHashNode) ? part.elements.each { |pair| option(pair, ["action"], frame) } : walk(part, "read", frame.with(body: false)) }
      elsif own && name == "rescue_from" && frame.body && holds?(frame, ACTION) && !replaced?(name) && !taken?("handler_for_rescue")
        given.each { |part| part.is_a?(Prism::KeywordHashNode) ? part.elements.each { |pair| option(pair, ["with"], frame) } : walk(part, "read", frame) }
        runs = true
      elsif own && name == "rate_limit" && frame.body && holds?(frame, LIMITS) && !replaced?(name) && !taken?("rate_limiting")
        # Rails runs `with:` in a before callback. It reads what the others give.
        pairs = [] #: Array[Prism::Node]
        given.each { pairs.concat(_1.elements) if _1.is_a?(Prism::KeywordHashNode) }
        all(given.grep_v(Prism::KeywordHashNode), "read", frame.with(body: false))
        pairs.each { |pair| option?(pair, [*ACTIONS, "with"]) ? option(pair, [*ACTIONS, "with"], frame) : handed(pair.is_a?(Prism::AssocNode) ? pair.value : pair, frame) }
      elsif own && frame.body && holds?(frame, ACTION)
        # `only:` and `except:` name actions to a macro of the app or a gem
        # too, as `rate_limit only: :create`. Any other symbol may name a
        # method that it runs, as `rate_limit by: :account`.
        given.each do |part|
          named, others = part.is_a?(Prism::KeywordHashNode) ? part.elements.partition { option?(_1, ACTIONS) } : [[], [part]] #: [Array[Prism::Node], Array[Prism::Node]]
          named.each { option(_1, ACTIONS, frame) }
          plain = VISIBILITY.include?(name) || (CACHES.include?(name) && !@caches.include?(name) && !remade?(name)) #: bool
          others.each { plain ? walk(_1, "read", frame.with(body: false)) : handed(_1.is_a?(Prism::AssocNode) ? _1.value : _1, frame) }
        end
      elsif own && frame.body
        given.each { |part| part.is_a?(Prism::KeywordHashNode) ? part.elements.each { |pair| option(pair, [], frame) } : walk(part, "read", frame.with(body: false)) }
      else
        all(given, "read", frame.with(body: false))
      end
      # The block of a concern's `included` runs in the body of each class
      # that includes it.
      block = node.block
      if own && name == "included" && given.empty? && frame.body && block.is_a?(Prism::BlockNode) && block.parameters.nil? && !replaced?(name)
        body(block.body, frame)
      elsif name == "around_perform"
        # Only one written in the body of a job is that job's alone.
        around(given, block, own && frame.body && holds?(frame, JOB) ? frame : frame.with(owner: ANY))
      elsif block.is_a?(Prism::BlockNode) && wraps?(node, name, own, frame)
        walk(block.parameters, "read", frame)
        walk(block.body, name == "times" ? "dropped" : how, elsewhere(frame).with(body: false, block: true))
      elsif runs && block.is_a?(Prism::BlockNode)
        ran(block, frame)
      elsif own && name == "respond_to" && given.empty? && !replaced?(name) && holds?(frame, RESPONDS) && (formats = formats(block))
        formats.each do |format|
          all(format.arguments&.arguments || [], "read", frame)
          walk(format.block.is_a?(Prism::BlockNode) ? format.block.body : nil, how, frame.with(body: false, block: true))
        end
      else
        walk(block, "read", MOVES.include?(name) ? frame.with(owner: ANY, body: false) : frame.with(body: false))
      end
    end

    # Notes the methods of a job or a channel whose value a call gives on:
    # perform_now and execute that of a job's perform, and the calls that run
    # an action of a channel that of the one they name, or of each one.
    # @rbs node: Prism::CallNode
    # @rbs name: String
    # @rbs given: Array[Prism::Node]
    # @rbs how: String
    # @rbs on: Array[Frame]
    # @rbs frame: Frame
    #: (Prism::CallNode, String, Array[Prism::Node], String, Array[Frame], Frame) -> void
    def hands_on(node, name, given, how, on, frame)
      receiver = node.receiver
      constant = !receiver.nil? && constant?(receiver)
      if name == "perform_now" || (name == "execute" && constant)
        named = constant && receiver ? named(receiver) : on.map { |each| job(each.owner) }
        named.each { |owner| note("perform", how, frame.line, frame.with(owner: owner)) }
      elsif name == "call" && @runner && receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name.to_s == @runner && given.empty? && how == "dropped"
        @ran += 1
      elsif how != "dropped" && (HANDS_ON.key?(name) || (HANDS_ON.value?(name) && (receiver.nil? || receiver.is_a?(Prism::SelfNode))))
        first = given.first
        asked = "unsubscribed" if name.start_with?("unsubscribe")
        asked ||= first.unescaped.scrub if name == "perform" && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
        note(asked || EVERY, "read", nil, frame.with(owner: ANY))
      end
    end

    # The class of the app that runs the job, or ANY where the checker gives
    # none: a value with no type, a class it does not name, a job with
    # options (`PackJob.set(queue: :low)`).
    # @rbs owner: String?
    #: (String?) -> String
    def job(owner)
      name = owner.to_s.delete_prefix("singleton(").delete_suffix(")")
      @classes.fetch(name.split("::").last.to_s, []).include?(name) ? name : ANY
    end

    # The classes of the app that a constant may be, by the last part of its
    # name, or ANY where the app has none of the name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def named(node)
      written = "::#{node.slice.delete_prefix("::")}"
      found = (@classes[written.split("::").last.to_s] || []).select { _1.end_with?(written) }
      found.empty? ? [ANY] : found
    end

    # Reads an around callback of a job: one that calls the block it is
    # handed, and drops what that gives, drops what perform gives.
    # @rbs given: Array[Prism::Node]
    # @rbs block: Prism::Node?
    # @rbs frame: Frame
    #: (Array[Prism::Node], Prism::Node?, Frame) -> void
    def around(given, block, frame)
      given.each { |node| @jobs << [frame.owner, node.is_a?(Prism::SymbolNode) ? node.unescaped : ""] unless node.is_a?(Prism::KeywordHashNode) }
      return if block.nil?

      parameters = block.is_a?(Prism::BlockNode) ? block.parameters : nil
      second = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters&.requireds&.at(1) : nil
      unless block.is_a?(Prism::BlockNode) && second.is_a?(Prism::RequiredParameterNode)
        @jobs << [frame.owner, ""]
        return walk(block, "read", frame.with(body: false))
      end

      name = second.name.to_s
      @runner = name
      @ran = 0
      ran(block, frame)
      @runner = nil
      queue = [block] #: Array[Prism::Node]
      spelled = 0
      while (part = queue.shift)
        queue.concat(part.compact_child_nodes)
        spelled += 1 if part.location.slice.match?(/\A#{Regexp.escape(name)}\b/) && part.compact_child_nodes.empty?
      end
      # One is the parameter itself. Any other place that spells it may read
      # or keep the block.
      @jobs << [frame.owner, ""] unless spelled == @ran + 1 && !block.slice.match?(/\b(?:binding|yield|eval|_2)\b/)
    end

    # Whether a call runs its block in place and does nothing with the value
    # but to give it.
    # @rbs node: Prism::CallNode
    # @rbs name: String
    # @rbs own: bool
    # @rbs frame: Frame
    #: (Prism::CallNode, String, bool, Frame) -> bool
    def wraps?(node, name, own, frame)
      receiver = node.receiver
      return name == "times" && !replaced?(name) if receiver.is_a?(Prism::IntegerNode)
      return own && CHECKS.include?(name) && !replaced?(name) unless WRAPS.include?(name) && !replaced?(name)
      return holds?(frame, RECORD) if own

      !receiver.nil? && constant?(receiver) && (receiver.slice.delete_prefix("::") == "ActiveRecord::Base" || named(receiver).all? { @holds.call(_1, RECORD) })
    end

    # The frames that say whose method a call by the name may run: self's,
    # one for each class the checker gave the receivers of that name on the
    # line, or ANY.
    # @rbs receiver: Prism::Node?
    # @rbs name: String
    # @rbs line: Integer
    # @rbs frame: Frame
    #: (Prism::Node?, String, Integer, Frame) -> Array[Frame]
    def places_of(receiver, name, line, frame)
      return [frame] if receiver.nil? || receiver.is_a?(Prism::SelfNode)

      # A constant that no text writes a value to is a class or a module.
      return [frame.with(owner: "singleton(#{ANY})")] if constant?(receiver) && !@types.key?([@path, line, name])

      # Only a call that the checker answered shows a value of no type. One
      # in a file it does not read may have any.
      @types.fetch([@path, line, name], ["::Object"]).flat_map { _1 == "untyped" ? [UNKNOWN] : classes(_1) }.uniq.map { frame.with(owner: _1) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def constant?(node)
      return false unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

      name = node.name.to_s
      name.match?(/[a-z]/) && !@assigned.include?(name)
    end

    # The classes a type names, ANY for one that may be an object of any.
    # @rbs type: String
    #: (String) -> Array[String]
    def classes(type)
      plain = type.dup
      nil while plain.gsub!(/\[[^\[\]]*\]/, "")
      plain = plain[1...-1].to_s if plain.start_with?("(")
      plain.split(" | ").map do |arm|
        next ANY if ROOTS.include?(arm)

        case arm
        when /\A(?:::[A-Z]\w*)+\z/, /\Asingleton\((?:::[A-Z]\w*)+\)\z/ then arm
        when "nil", "bool", "true", "false", "", /\A(?::[^:]|["\d-])/ then NONE
        else ANY
        end
      end
    end

    # How many positional arguments a call may pass: keywords are one where
    # the method takes none, and nil where a splat is among them.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Integer]?
    def counted(given)
      return nil if given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      given.last.is_a?(Prism::KeywordHashNode) ? [given.size - 1, given.size] : [given.size]
    end

    # Reads each word that a text run as code writes as a call.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> void
    def run(node)
      queue = [node].compact #: Array[Prism::Node]
      while (part = queue.shift)
        said(part.unescaped.scrub, TOP.with(owner: ANY)) if part.is_a?(Prism::StringNode)
        queue.concat(part.compact_child_nodes)
      end
    end

    # @rbs text: String
    # @rbs frame: Frame
    #: (String, Frame) -> void
    def said(text, frame) = text.scan(/#{Literal::WORD}[?!]?/o) { |word| note(word.to_s, "read", nil, frame) }

    # Whether the call is Rails' own macro, in a class or in a def that a
    # class runs, as a concern's `allow_everyone`. No object of those classes
    # answers the names but `validate`, which takes no method.
    # @rbs name: String
    # @rbs frame: Frame
    #: (String, Frame) -> bool
    def callbacks?(name, frame)
      host = HOSTS.fetch(name.delete_prefix("skip_"), nil)
      !host.nil? && !replaced?(name) && holds?(frame, host)
    end

    # @rbs frame: Frame
    # @rbs host: String
    #: (Frame, String) -> bool
    def holds?(frame, host)
      owner = frame.owner
      !owner.nil? && @holds.call(owner, host)
    end

    # @rbs node: Prism::Node
    # @rbs frame: Frame
    #: (Prism::Node, Frame) -> void
    def registered(node, frame)
      case node
      when Prism::SymbolNode then note(node.unescaped, "dropped", nil, frame)
      when Prism::KeywordHashNode then node.elements.each { option(_1, ACTIONS, frame) }
      when Prism::LambdaNode then ran(node, frame)
      else walk(node, "read", frame.with(body: false))
      end
    end

    # Whether the pair has one of the keys.
    # @rbs node: Prism::Node
    # @rbs keys: Array[String]
    #: (Prism::Node, Array[String]) -> bool
    def option?(node, keys)
      key = node.is_a?(Prism::AssocNode) ? node.key : nil
      key.is_a?(Prism::SymbolNode) && keys.include?(key.unescaped)
    end

    # Whether the node is what a controller's `params` gives.
    # @rbs node: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node?, Frame) -> bool
    def parameters?(node, frame) = node.is_a?(Prism::CallNode) && node.name == :params && node.receiver.nil? && node.arguments.nil? && !replaced?("params") && holds?(frame, ACTION)

    # The frame of a block outside every class and def, which a library may
    # run on a controller, as it does one of a content security policy. A
    # template's runs on its view.
    # @rbs frame: Frame
    #: (Frame) -> Frame
    def elsewhere(frame) = !@page && frame.owner.nil? && frame.line.nil? ? frame.with(owner: LOOSE) : frame

    # A block or a lambda that Rails runs on an object of the class and
    # whose value it drops.
    # @rbs node: Prism::BlockNode | Prism::LambdaNode
    # @rbs frame: Frame
    #: (Prism::BlockNode | Prism::LambdaNode, Frame) -> void
    def ran(node, frame)
      inner = frame.with(body: false, block: true)
      walk(node.parameters, "read", inner)
      body(node.body, inner)
    end

    # The calls that make up the block of a `respond_to`, where each is one on
    # its parameter with a block of no parameter: Rails gives what the block
    # of the format it answers gives. Nil for any other block.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::CallNode]?
    def formats(block)
      return nil unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode) && block.locals.size == 1

      named = block.parameters
      parameters = named.is_a?(Prism::BlockParametersNode) ? named.parameters : nil
      return nil unless parameters && parameters.requireds.size == 1

      statements = block.body.body
      calls = statements.filter_map { |node| node if node.is_a?(Prism::CallNode) && asks?(node, block.locals.first) } #: Array[Prism::CallNode]
      return nil unless calls.size == statements.size

      calls
    end

    # Whether the call names a format on the parameter, with a block of no
    # parameter or none.
    # @rbs node: Prism::CallNode
    # @rbs name: Symbol?
    #: (Prism::CallNode, Symbol?) -> bool
    def asks?(node, name)
      on = node.receiver
      on.is_a?(Prism::LocalVariableReadNode) && on.name == name && on.depth.zero? && !SENDS.include?(node.name.to_s) && plain?(node.block)
    end

    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def plain?(block) = block.nil? || (block.is_a?(Prism::BlockNode) && block.parameters.nil?)

    # Whether a body calls super.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def passes?(node)
      return false if node.nil?

      node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) || node.compact_child_nodes.any? { passes?(_1) }
    end

    # An option of a macro. A symbol of one that names an action or a
    # handler is no place that reads a value.
    # @rbs node: Prism::Node
    # @rbs quiet: Array[String]
    # @rbs frame: Frame
    #: (Prism::Node, Array[String], Frame) -> void
    def option(node, quiet, frame)
      key = node.is_a?(Prism::AssocNode) ? node.key : nil
      # A condition runs on an object of the class that the macro is in.
      return handed(node, frame) if key.is_a?(Prism::SymbolNode) && CONDITIONS.include?(key.unescaped)
      return walk(node, "read", frame.with(body: false)) unless node.is_a?(Prism::AssocNode) && key.is_a?(Prism::SymbolNode) && quiet.include?(key.unescaped)

      value = node.value
      case value
      when Prism::SymbolNode then note(value.unescaped, "dropped", nil, frame) if key.unescaped == "with"
      when Prism::StringNode then nil
      when Prism::LambdaNode then key.unescaped == "with" ? ran(value, frame) : walk(value, "read", frame)
      when Prism::ArrayNode then all(value.elements.reject { _1.is_a?(Prism::SymbolNode) }, "read", frame)
      else walk(value, "read", frame)
      end
    end
  end
end
