# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require "steep"
require_relative "set_up"
require_relative "checker/asserted"
require_relative "checker/back_references"
require_relative "checker/self_notes"
require_relative "checker/generic_tails"
require_relative "picked_values"
require_relative "request_conversions"
require_relative "checker/implements"
require_relative "interfaces"
require_relative "hand_lines"
require_relative "parameters"
require_relative "passed_blocks"
require_relative "diagnosis"
require_relative "registry"
require_relative "results"
require_relative "nil_reads"
require_relative "filled_parameters"
require_relative "other_overloads"
require_relative "checker/overloads"
require_relative "checker/nil_arguments"
require_relative "signatures"
require_relative "checker/steepfile"
require_relative "default_values"
require_relative "checker/templates"
require_relative "checker/declared_overloads"
require_relative "checker/library_files"
require_relative "checker/rake_files"
require_relative "raises"
require_relative "refusals/lent_nils"
require_relative "refusals/missed_nils"
require_relative "refusals/wrapped_lists"
require_relative "reader_tests"
require_relative "doubts/reassigned"
require_relative "unchecked"

module Sigfactory
  # How Steep joins types while sigfactory reads bodies. Steep's own join
  # of the arms of an `if` or a `case` leaves an untyped arm out, so
  # `c ? "s" : x` with x untyped is a String, and it leaves an untyped
  # element of a hash literal and an untyped arm of a `rescue` out the same
  # way. A checker that reports may do that. A type that sigfactory writes
  # would leave out every value x can be, and so would each type built on
  # it, as `[1].map { c ? "s" : x }.first`. Here the join says untyped, and
  # Steep itself carries it to wherever the value goes. Only within exact:
  # `sigfactory check` reports what Steep reports.
  module SteepJoins
    KEY = :sigfactory_exact_joins #: Symbol

    ANSWERS = :sigfactory_untyped_answers #: Symbol

    # Runs the block with joins that keep untyped, where on is true, and with
    # the types that calls by some names have on an untyped receiver.
    # @rbs on: bool
    # @rbs answers: Hash[String, String]
    # @rbs &: () -> untyped
    #: (bool, ?Hash[String, String]) { () -> untyped } -> untyped
    def self.exact(on, answers = {})
      previous = [Thread.current[KEY], Thread.current[ANSWERS]]
      begin
        Thread.current[KEY] = on
        Thread.current[ANSWERS] = answers.transform_values { type(_1) }
        yield
      ensure
        Thread.current[KEY], Thread.current[ANSWERS] = previous
      end
    end

    # Steep's type of an answer's text.
    # @rbs text: String
    #: (String) -> untyped
    def self.type(text)
      type = Steep::AST::Types::Boolean.instance #: untyped
      text.end_with?("?") ? Steep::AST::Types::Union.build(types: [type, Steep::AST::Types::Nil.instance]) : type
    end

    # Whether a type is untyped or holds it, as `::Array[untyped]` does.
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.open?(type) = type.to_s.match?(/\buntyped\b/)

    # What Construction calls on the class of Steep's that it is put on. The
    # gem ships this signature and Steep ships none of that class, so the
    # self type names the methods and not the class.
    # @rbs!
    #   interface _Typing
    #     def union_type: (*untyped) -> untyped
    #     def union_type_unify: (*untyped) -> untyped
    #     def no_subtyping?: (sub_type: untyped, super_type: untyped, **untyped) -> untyped
    #     def type_hash: (untyped, hint: untyped) -> untyped
    #     def type_send: (untyped, **untyped) -> untyped
    #     def synthesize: (untyped, **untyped) -> untyped
    #     def context: () -> untyped
    #   end

    # Steep's own methods, where joins keep untyped.
    # @rbs module-self _Typing
    module Construction
      ANY = Steep::AST::Types::Any #: untyped
      BOT = Steep::AST::Types::Bot #: untyped
      UNION = Steep::AST::Types::Union #: untyped
      HASH = Steep::AST::Builtin::Hash #: untyped
      LOGIC = Steep::AST::Types.const_get(:Logic)::Env #: untyped
      FOLDS = %i[inject reduce].freeze #: Array[Symbol]
      KEPT = { or_asgn: :or, and_asgn: :and }.freeze #: Hash[Symbol, Symbol]

      # A `||=` or a `&&=` on a local that holds a value. Steep types
      # `x ||= y` as `x = y`, which leaves out what x keeps, so here it is
      # typed as `x = x || y`.
      # @rbs node: untyped
      # @rbs options: untyped
      #: (untyped, **untyped) -> untyped
      def synthesize(node, **options)
        return super unless Thread.current[KEY]

        unless (kind = KEPT[node.type]) && (target = node.children[0]).type == :lvasgn && context.type_env[name = target.children[0]]
          pair = super
          return pair if options[:condition] || !pair.type.is_a?(LOGIC)

          return pair.constr.add_typing(node, type: value_of(pair.type))
        end

        value = node.updated(kind, [target.updated(:lvar, [name]), node.children[1]])
        pair = super(target.updated(nil, [name, value]), **options)
        pair.constr.add_typing(target, type: pair.type).constr.add_typing(node, type: pair.type)
      end

      # The right side of `a && (b || c)`. Steep reads it as a condition, so
      # its type holds what each outcome says of the locals, and Steep takes
      # that for the value's type without looking inside. No signature can
      # spell it.
      # @rbs types: untyped
      #: (*untyped) -> untyped
      def union_type(*types)
        Thread.current[KEY] ? super(*types.map { value_of(_1) }) : super
      end

      # The arms of an `if` and a `case`. Steep keeps the larger of two
      # types where one holds the other. `::Array[untyped]` and
      # `::Array[::String]` hold each other for it, so it may keep either:
      # here the one with the untyped part stands.
      # @rbs types: untyped
      #: (*untyped) -> untyped
      def union_type_unify(*types)
        return super unless Thread.current[KEY]

        arms = types.flat_map { _1.is_a?(UNION) ? _1.types : [_1] }.reject { _1.is_a?(BOT) }.uniq
        return ANY.instance if arms.any? { _1.is_a?(ANY) }
        return super if arms.size < 2 || arms.none? { SteepJoins.open?(_1) }

        kept = [] #: Array[untyped]
        arms.each do |arm|
          at = kept.index { !no_subtyping?(sub_type: _1, super_type: arm) || !no_subtyping?(sub_type: arm, super_type: _1) }
          next kept << arm unless at

          joined = exact_join(kept.fetch(at), arm)
          joined ? kept[at] = joined : kept << arm
        end
        union_type(*kept)
      end

      # Steep leaves out an arm of a `rescue` whose type is below bot, as a
      # `raise` is. It takes untyped for one too.
      # @rbs sub_type: untyped
      # @rbs super_type: untyped
      # @rbs options: untyped
      #: (sub_type: untyped, super_type: untyped, **untyped) -> untyped
      def no_subtyping?(sub_type:, super_type:, **options)
        sub_type = Steep::AST::Types::Top.instance if Thread.current[KEY] && sub_type.is_a?(ANY) && super_type.is_a?(BOT)
        super
      end

      # A call by a name that gives one type whoever answers it, on a value
      # with no type. A block that breaks gives the call another value.
      # @rbs node: untyped
      # @rbs options: untyped
      #: (untyped, **untyped) -> untyped
      def type_send(node, **options)
        pair = super
        send_node = options.fetch(:send_node)
        return pair.constr.add_typing(node, type: ANY.instance) if folds_open?(pair, send_node, options[:block_body])
        return pair unless pair.type.is_a?(ANY) && %i[send csend].include?(send_node.type) && (receiver = send_node.children[0])

        type = (Thread.current[SteepJoins::ANSWERS] || {})[send_node.children[1].to_s]
        return pair unless type && pair.constr.typing.type_of(node: receiver).is_a?(ANY) && !breaks?(options[:block_body])

        pair.constr.add_typing(node, type:)
      end

      # The keys and the values of a hash literal, each untyped where one
      # of them is.
      # @rbs hash_node: untyped
      # @rbs hint: untyped
      #: (untyped, hint: untyped) -> untyped
      def type_hash(hash_node, hint:)
        pair = super
        return pair unless Thread.current[KEY] && HASH.instance_type?(pair.type)

        parts = hash_node.children.map { |element| element.children.map { exact_part(pair.constr.typing, _1, element.type) } }
        key, value = pair.type.args
        key = ANY.instance if parts.any? { _1.first == :untyped }
        value = ANY.instance if parts.any? { _1.last == :untyped }
        return pair if [key, value] == pair.type.args

        pair.constr.add_typing(hash_node, type: HASH.instance_type(key, value))
      end

      private

      # @rbs type: untyped
      #: (untyped) -> untyped
      def value_of(type) = type.is_a?(LOGIC) ? value_of(type.type) : type

      # Whether a fold hands on a value that its type leaves out. Steep solves
      # the type from the first value alone, and takes any untyped part of what
      # the block gives to fit it.
      # @rbs pair: untyped
      # @rbs send_node: untyped
      # @rbs body: untyped
      #: (untyped, untyped, untyped) -> bool
      def folds_open?(pair, send_node, body)
        return false unless Thread.current[KEY] && body && FOLDS.include?(send_node.children[1]) && !pair.type.is_a?(ANY)

        given = pair.constr.typing.type_of(node: body)
        SteepJoins.open?(given) && given != pair.type
      rescue Steep::Typing::UnknownNodeError
        true
      end

      # Two types of which one holds the other, as one type that leaves no
      # untyped part of either out. nil where neither can stand for both, as
      # with `{ a: untyped, b: String }` and `{ a: Integer, b: untyped }`:
      # the union then keeps the two.
      # @rbs one: untyped
      # @rbs other: untyped
      #: (untyped, untyped) -> untyped
      def exact_join(one, other)
        wider = no_subtyping?(sub_type: one, super_type: other) ? one : other
        dropped = wider.equal?(one) ? other : one
        return wider unless SteepJoins.open?(dropped)
        dropped unless SteepJoins.open?(wider) || no_subtyping?(sub_type: wider, super_type: dropped)
      end

      # @rbs node: untyped
      #: (untyped) -> bool
      def breaks?(node) = node.is_a?(Parser::AST::Node) && (node.type == :break || node.children.any? { breaks?(_1) })

      # :untyped for a key or a value the checker did not type, and for a
      # `**` of anything but a Hash with both typed.
      # @rbs typing: untyped
      # @rbs node: untyped
      # @rbs kind: Symbol
      #: (untyped, untyped, Symbol) -> Symbol
      def exact_part(typing, node, kind)
        type = typing.type_of(node: node)
        return type.is_a?(ANY) ? :untyped : :typed unless kind == :kwsplat

        HASH.instance_type?(type) && type.args.none? { _1.is_a?(ANY) } ? :typed : :untyped
      rescue Steep::Typing::UnknownNodeError
        :untyped
      end
    end

    Steep::TypeConstruction.prepend(Construction)

    # What Tests calls on the class of Steep's that it is put on.
    # @rbs!
    #   interface _Interpreter
    #     def typing: () -> untyped
    #     def guess_type_from_method: (untyped) -> untyped
    #     def evaluate_node: (env: untyped, node: untyped, ?type: untyped) -> untyped
    #   end

    # What a test says of the value it asks. Steep reads `x.is_a?(String)`
    # on an untyped x from the name, and only while the call has no type.
    # @rbs module-self _Interpreter
    module Tests
      # @rbs env: untyped
      # @rbs node: untyped
      # @rbs type: untyped
      #: (env: untyped, node: untyped, ?type: untyped) -> untyped
      def evaluate_node(env:, node:, type: typing.type_of(node: node))
        type = Steep::AST::Types::Any.instance if type.is_a?(Steep::AST::Types::Boolean) && told?(node)
        super
      end

      private

      # Whether the call has its type from the answers alone.
      # @rbs node: untyped
      #: (untyped) -> bool
      def told?(node)
        return false unless %i[send csend].include?(node.type) && (receiver = node.children[0])

        (Thread.current[SteepJoins::ANSWERS] || {}).key?(node.children[1].to_s) && typing.type_of(node: receiver).is_a?(Steep::AST::Types::Any)
      end
    end

    Steep::TypeInference::LogicTypeInterpreter.prepend(Tests)
  end

  # Takes the errors Steep logs while it checks a file, while a caller
  # collects them: Steep rescues an error of its own in a node or a file,
  # logs it as FATAL with its backtrace, and types the node or the file
  # as untyped. The caller says which file it was and why, and the log
  # stays quiet.
  module SteepErrors
    KEY = :sigfactory_steep_errors #: Symbol

    # Steep's own, which logs the error with its backtrace.
    LOGGED = Steep.method(:log_error) #: Method

    # Runs the block with each error Steep logs put in errors instead.
    # @rbs errors: Array[Exception]
    # @rbs &: () -> untyped
    #: (Array[Exception]) { () -> untyped } -> untyped
    def self.collect(errors)
      previous = Thread.current[KEY] #: Array[Exception]?
      Thread.current[KEY] = errors
      begin
        yield
      ensure
        Thread.current[KEY] = previous
      end
    end

    # Keeps the error where a caller collects them, else logs it as Steep
    # does.
    # @rbs exn: Exception
    # @rbs options: untyped
    #: (Exception, **untyped) -> void
    def self.log(exn, **options)
      errors = Thread.current[KEY] #: Array[Exception]?
      return LOGGED.call(exn, **options) unless errors

      errors << exn
    end
  end

  Steep.define_singleton_method(:log_error, SteepErrors.method(:log).to_proc)

  # Type checks a project from its Steepfile, in process, the way `steep
  # check` does, and hands back each diagnostic with the registry call it
  # sits on. Steep's type check service is not a public API, so this file is
  # the one place that touches it. ScarpProject answers the same from scarp.
  class Project
    # @rbs @overloads: DeclaredOverloads?
    # @rbs @library_texts: [untyped, Hash[String, String]]?
    # @rbs @plain_inference: bool
    # @rbs @generic_tails: bool
    # @rbs @picks: Array[Symbol]
    # @rbs @conversions: Set[[Symbol, String]]
    # @rbs @checked_reads: Set[[String, Integer, Integer, Symbol]]
    # @rbs @raise_ends: Set[[String, Integer, Integer]]
    # @rbs @exact_joins: bool
    # @rbs @untyped_answers: Hash[String, String]
    # @rbs @steepfile: String
    # @rbs @libraries: Array[String]
    # @rbs @tests: bool
    # @rbs @apart: bool
    # The files that only the rounds read, with what they follow from.
    # @rbs @only_read: [[String, Array[String]], Set[String]]?
    # Which of the added files only the rounds need (only_reading).
    # @rbs @silent: { tests: bool, scripts: bool }
    # @rbs @db: bool
    # @rbs @scripts: bool
    # @rbs @beside: Set[String]
    # @rbs @known: ^(String) -> bool
    # @rbs @self_of: ^(String) -> String?
    # @rbs @instance_of: ^(String) -> String?
    # @rbs @unsaved_at: Hash[String, Hash[Integer, String]]
    # @rbs @held_at: Hash[String, Hash[Integer, [String, String]]]
    # @rbs @widened_at: Hash[String, Hash[Integer, [String, String]]]
    # @rbs @guarded_at: Hash[String, Hash[Integer, String]]
    # @rbs @locals_at: Hash[String, Hash[Integer, [String, String]]]
    # @rbs @lists_at: Hash[String, Set[Integer]]
    # @rbs @told_at: Hash[String, Array[ReaderTests::Place]]
    # @rbs @missed_nils: bool
    # @rbs @decided_types: Hash[String, Set[Set[String]]]
    # @rbs @setups: Hash[String, SetUp::Narrowed]
    # @rbs @test_results: Hash[String, String]
    # @rbs @in_place: Hash[String, String]
    # @rbs @signed: Hash[String, String]
    # @rbs @said_anew: Hash[String, String]
    # @rbs @read_texts: Hash[String, String]
    # @rbs @written_out: Hash[String, String]
    # @rbs @mixed_at: Hash[String, Hash[Integer, String]]
    # @rbs @modules_at: Hash[String, Hash[Integer, String]]
    # @rbs @raking: bool
    # @rbs @file_owners: Hash[String, String]
    # @rbs @templates: Hash[String, Templates::Read]
    # @rbs @pages: Array[Templates::Read]
    # @rbs @asking: bool?
    # @rbs @pages_as_files: bool
    # @rbs @moved: Set[Diagnostic]
    # @rbs @view_locals: Hash[String, Array[String]]
    # @rbs @view_passed: Hash[String, Hash[String, String]]
    # @rbs @view_loaded: Hash[String, Hash[String, String]]
    # @rbs @view_held: Hash[String, Array[String]]
    # @rbs @loaded: bool
    # @rbs @checked: Hash[Pathname, untyped]
    # @rbs @failed: Hash[String, String]
    # The Steepfile's text as the app wrote it while the rounds read it
    # with implicitly_returns_nil! on; nil when they do not.
    # @rbs @unmarked: String?
    # @rbs @alias_builder: untyped

    # The diagnostics about a call's arguments. Any other diagnostic is about
    # something else, even when it sits inside the arguments.
    ARGUMENT_DIAGNOSTICS = [
      "Ruby::ArgumentTypeMismatch",
      "Ruby::UnresolvedOverloading",
      "Ruby::UnexpectedKeywordArgument",
      "Ruby::UnexpectedPositionalArgument",
      "Ruby::InsufficientPositionalArguments"
    ].freeze #: Array[String]

    # A key or a value reaches its call through these nodes only.
    ARGUMENT_PARTS = %i[pair kwargs hash].freeze #: Array[Symbol]

    SEVERITIES = { 1 => "error", 2 => "warning" }.freeze #: Hash[Integer, String]

    # What Steep reports when it raised while it checked a node, and when a
    # file did not parse. Its default severities hide both.
    UNEXPECTED = "Ruby::UnexpectedError" #: String
    NO_METHOD = "Ruby::NoMethod" #: String
    DEPRECATED_NAME = "RBS::DeprecatedTypeName" #: String
    UNRESOLVED = "Ruby::UnresolvedOverloading" #: String
    SYNTAX = "Ruby::SyntaxError" #: String

    # The ids of what sigfactory reports about code Steep did not check.
    NOT_CHECKED = "Sigfactory::NotChecked" #: String
    UNTYPED_CALL = "Sigfactory::UntypedCall" #: String

    # The nodes that name a parameter, of a method or of a block.
    PARAMETERS = %i[arg optarg restarg kwarg kwoptarg kwrestarg blockarg shadowarg procarg0].freeze #: Array[Symbol]

    # The nodes that give a local variable a value: a parameter, an
    # assignment, and a pattern.
    BINDINGS = [*PARAMETERS, :lvasgn, :match_var].freeze #: Array[Symbol]

    # What Steep says of a def that no signature declares.
    UNDECLARED_DEFINITION = "Ruby::UndeclaredMethodDefinition" #: String

    # The nodes that open a scope of local variables of their own. A block
    # shares the variables of the scope around it.
    LOCAL_SCOPES = %i[def defs class module sclass].freeze #: Array[Symbol]

    # The app has no Steepfile, so there is nothing to type check.
    class NoSteepfile < StandardError; end

    # Two libraries declare one name, so no signature loads and no file is
    # checked. The message names them and the way to leave one out.
    class LibraryConflict < StandardError; end

    attr_reader :root #: String

    # The libraries the project reads that its Steepfile does not name.
    attr_reader :added_libraries #: Array[String]

    # The libraries of Ruby itself that the Steepfile names and the rbs here
    # ships no signatures for, which the project leaves out.
    attr_reader :unshipped_libraries #: Array[String]

    # The other libraries the Steepfile names that no signatures are found
    # for. No signature loads with one of them.
    attr_reader :unknown_libraries #: Array[String]

    # The files Steep raised an error on when it last checked them, by
    # path, each with what it raised and where. Steep gives the code it
    # raised on, or the whole file, no typing, and says nothing of what
    # that code calls or writes, so none of the file's answers are whole.
    attr_reader :failed #: Hash[String, String]

    # Why the checker does not read test/ and spec/, db/, or the app's other
    # Ruby, although the app turns check_tests, check_db, or check_scripts
    # on, nil when it reads them or every switch is off.
    attr_reader :tests_unread #: String?

    # The text of each file as refused_by_choice last gave it to Steep, by path.
    # @rbs @sent: Hash[String, String]?

    # @rbs root: String
    def initialize(root) #: void
      @overloads = nil
      @library_texts = nil
      @plain_inference = false
      @generic_tails = false
      @picks = []
      @conversions = Set.new
      @checked_reads = Set.new
      @raise_ends = Set.new
      @exact_joins = false
      @untyped_answers = {}
      @root = File.expand_path(root)
      raise NoSteepfile, "there is no Steepfile in #{@root}" unless File.file?(File.join(@root, "Steepfile"))

      # Steep logs its own reasoning; sigfactory prints diagnostics only.
      Steep.logger.level = ::Logger::FATAL
      @unshipped_libraries, @unknown_libraries = undeclared_libraries.partition { Project.ruby_ships?(_1) }
      @steepfile = written_steepfile
      @steep = steep_of(@steepfile)
      @added_libraries = []
      @libraries = []
      @tests = false
      @apart = false
      @db = false
      @scripts = false
      @beside = Set.new #: Set[String]
      @tests_unread = nil
      @silent = { tests: false, scripts: false }
      @known = ->(_) { false } #: ^(String) -> bool
      @self_of = ->(_) {} #: ^(String) -> String?
      @instance_of = ->(_) {} #: ^(String) -> String?
      @unsaved_at = {}
      @held_at = {}
      @widened_at = {}
      @guarded_at = {}
      @locals_at = {}
      @lists_at = {}
      @told_at = {}
      @missed_nils = false
      @setups = {}
      @test_results = {}
      @in_place = {}
      @signed = {}
      @said_anew = {}
      @read_texts = {}
      @written_out = {}
      @mixed_at = {}
      @modules_at = {}
      @decided_types = {}
      @raking = false
      @file_owners = {}
      @templates = {}
      @pages = []
      @pages_as_files = false
      @moved = Set.new
      @view_locals = {}
      @view_passed = {}
      @view_held = {}
      @view_loaded = {}
      @loaded = false
      @checked = {}
      @failed = {}
      @unmarked = nil
    end

    # Reads the signatures of the libraries named too, as if the Steepfile
    # named them, in each target that uses no RBS collection: the booted
    # app says which standard libraries it has loaded, and the Steepfile,
    # which init writes once, cannot. A collection's lock already names the
    # standard libraries of the bundle, some by signatures of its own, and
    # the same library from two places is declared twice. The file on disk
    # stays as it is: both checkers read the text made here.
    # @rbs libraries: Array[String]
    #: (Array[String]) -> void
    def reading(libraries)
      @libraries = libraries
      written = written_steepfile
      plain = steep_of(written)
      missing = lambda do |options|
        named = options.libraries.map { _1.split(":").first }
        options.collection_config_path ? [] : libraries - named
      end #: ^(untyped) -> Array[String]
      shared = plain.targets.any? { _1.target_options.nil? } ? missing.call(plain.global_options) : [] #: Array[String]
      own = plain.targets.select(&:target_options).to_h { [_1.name.to_s, missing.call(_1.target_options)] }
      @steepfile = Steepfile.with_libraries(written, shared, own)
      @steepfile = with_tests(@steepfile) if @tests || @db || @scripts
      @steep = steep_of(@steepfile)
      @service = nil
      @loaded = false
      @checked.clear
      # A target the text does not show under its name got none.
      @added_libraries = (@steep.targets.flat_map { _1.options.libraries } - plain.targets.flat_map { _1.options.libraries }).uniq.sort
    end

    # Reads the app's test/ and spec/ too, in the one target that checks
    # app/, or as the Steepfile says again: config/sigfactory.rb turns
    # check_tests on, so an app need not change its own Steepfile, which
    # init writes once and never owns. With apart, the facts hold what a
    # test helper's require mixes in, and the tests get a target of their
    # own that reads it (with_tests). Whether it changed what the checker
    # reads.
    # @rbs on: bool
    # @rbs apart: bool
    #: (bool, ?apart: bool) -> bool
    def checking_tests(on, apart: false)
      return false if on == @tests && apart == @apart

      before = @steepfile
      @tests = on
      @apart = apart
      @tests_unread = nil
      reading(@libraries)
      @steepfile != before
    end

    # Reads the app's db/ too, in the same target as the tests, as
    # config/sigfactory.rb's check_db says. Whether it changed what the
    # checker reads.
    # @rbs on: bool
    #: (bool) -> bool
    def checking_db(on)
      return false if on == @db

      before = @steepfile
      @db = on
      @tests_unread = nil
      reading(@libraries)
      @steepfile != before
    end

    # Reads the app's other Ruby too (Project#scripts), in the same target
    # as the tests, as config/sigfactory.rb's check_scripts says. Whether it
    # changed what the checker reads. The files that never run beside the
    # app (ToolFiles) are left out: a deploy script calls the names of its
    # tool, and what it defines answers nothing in the app.
    # @rbs on: bool
    # @rbs beside: Set[String]
    #: (bool, ?beside: Set[String]) -> bool
    def checking_scripts(on, beside: Set.new)
      return false if on == @scripts && beside == @beside

      before = @steepfile
      @scripts = on
      @beside = beside
      @tests_unread = nil
      reading(@libraries)
      @steepfile != before
    end

    # Says which of the files that checking_tests and checking_scripts added
    # are read for the types of the app's own code alone: what they call and
    # hand over counts, and what the checker says of their own lines is not
    # reported unless a caller names the file.
    # @rbs tests: bool
    # @rbs scripts: bool
    #: (tests: bool, scripts: bool) -> void
    def only_reading(tests:, scripts:)
      @silent = { tests: tests, scripts: scripts }
    end

    # The files read for the types of the app's code alone, by their paths
    # from the root. A file that the Steepfile itself names is none of them.
    #: () -> Set[String]
    def only_read
      return Set.new if @silent.values.none?

      told = widen(written_steepfile, tests: @tests && !@silent[:tests], db: @db, scripts: @scripts && !@silent[:scripts], beside: @beside).first
      read = checked_files
      kept = @only_read
      return kept.last if kept && kept.first == [told, read]

      found = read.to_set - files_of(steep_of(told))
      @only_read = [[told, read], found]
      found
    end

    # The tests, but for the previews of mails, that no target of the
    # Steepfile itself names, whether sigfactory reports on them or not.
    #: () -> Set[String]
    def added_tests
      return Set.new unless @tests

      told = widen(written_steepfile, tests: false, db: @db, scripts: @scripts, beside: @beside).first
      (checked_files.to_set - files_of(steep_of(told))).select { TestHelperSelf.test?(_1) && !_1.include?("/previews/") }.to_set
    end

    # Reads the Steepfile with Steep's `implicitly_returns_nil!` in every
    # target, or as the app wrote it again. The rounds of types from bodies
    # read with the switch on: a call of a method whose signature RBS marks
    # `%a{implicitly-returns-nil}` (`Hash#[]`, `Array#first`, `Module#name`)
    # can return nil, and a type written from the value must say so. The
    # check reads the app's own setting, so what it reports is the app's.
    # @rbs on: bool
    #: (bool) -> void
    def returning_nil(on)
      return if on == !@unmarked.nil?

      if on
        @unmarked = @steepfile
        @steepfile = Steepfile.with_implicit_nil(@steepfile)
      else
        @steepfile = @unmarked || @steepfile
        @unmarked = nil
      end
      @steep = steep_of(@steepfile)
      @service = nil
      reread
    end

    # The checked files of the targets that read a call that can return
    # nil without nil, while the switch is on: a target the Steepfile's
    # text does not show under its name, as one made in a loop, does not
    # get it, and the types of its files cannot be written.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Array[String]
    def without_nil(paths)
      return [] if @unmarked.nil?

      paths.select { |path| (target = @steep.target_for_source_path(Pathname(path))) && !target.implicitly_returns_nil }
    end

    # Of the libraries named, the ones some target reads the signatures of:
    # the Steepfile names it, reading added it, or the target's RBS
    # collection locks it.
    # @rbs names: Array[String]
    #: (Array[String]) -> Array[String]
    def read_libraries(names)
      read = @steep.targets.flat_map do |target|
        lock = target.options.load_collection_lock
        locked = lock.is_a?(RBS::Collection::Config::Lockfile) ? lock.gems.keys : [] #: Array[String]
        target.options.libraries.map { _1.split(":").first } + locked
      end
      names & read
    end

    # Names the classes and modules the signatures declare, so the checker
    # reads a def in a block that Ruby runs on one of them as that one's
    # (Implements). Until then it reads every file as it is.
    # self_of gives the self of the methods of such a block, and
    # instance_of the instance a callback block of a class or a concern
    # runs on.
    # @rbs known: ^(String) -> bool
    # @rbs self_of: ^(String) -> String?
    # @rbs instance_of: ^(String) -> String?
    #: (^(String) -> bool, ^(String) -> String?, ?^(String) -> String?) -> void
    def implementing(known, self_of, instance_of = ->(_) {})
      @known = known
      @self_of = self_of
      @instance_of = instance_of
    end

    # Takes the self given to implementing away from the modules that other
    # objects may hold too: a type is written for every object that runs the
    # method, and what the classes that the texts name answer says nothing of
    # another. A check only looks for what none of the known ones answers, so
    # it is given each self again.
    # @rbs elsewhere: ^(String) -> bool
    #: (^(String) -> bool) -> void
    def held_elsewhere(elsewhere)
      self_of = @self_of
      instance_of = @instance_of
      @self_of = ->(name) { self_of.call(name) unless elsewhere.call(name) }
      @instance_of = ->(name) { instance_of.call(name) unless elsewhere.call(name) }
    end

    # Names the lines where a def or a block that runs before its model's
    # row is written opens, by path, each with the type of that model's
    # record when it may not be saved. The checker then reads self there
    # as that record, so a column the row would hold can be nil.
    # @rbs notes: Hash[String, Hash[Integer, String]]
    #: (Hash[String, Hash[Integer, String]]) -> void
    def unsaved_at(notes)
      @unsaved_at = notes
    end

    # Names the lines of defs that read an instance variable only where it
    # holds a value, by path, each with the variable's name and its type
    # without nil (Guarded). The checker then reads it so in that def.
    # @rbs notes: Hash[String, Hash[Integer, [String, String]]]
    #: (Hash[String, Hash[Integer, [String, String]]]) -> void
    def held_at(notes)
      @held_at = notes
    end

    # Names the lines of defs that every way in reaches only after a
    # library's guard, by path, each with the type of self there: the
    # controller and the guard's interface, whose reader has no nil
    # (Guards). The checker then reads the reader so in that def.
    # @rbs notes: Hash[String, Hash[Integer, String]]
    #: (Hash[String, Hash[Integer, String]]) -> void
    def guarded_at(notes)
      @guarded_at = notes
    end

    # Names the lines of defs that say the type of a local the checker reads
    # wrong, by path, each with the local's name and that type (LocalNotes).
    # Body inference alone reads them: a check says what the checker says of
    # the code as written.
    # @rbs notes: Hash[String, Hash[Integer, [String, String]]]
    #: (Hash[String, Hash[Integer, [String, String]]]) -> void
    def locals_at(notes)
      return if @locals_at == notes

      @locals_at = notes
      @service = nil
      reread
    end

    # The lines of each file whose `Array()` the checker reads as a list of
    # untyped elements (WrappedLists.in_place).
    #: () -> Hash[String, Set[Integer]]
    def lists = @lists_at

    # Names those lines, for the rounds of body inference alone.
    # @rbs lines: Hash[String, Set[Integer]]
    #: (Hash[String, Set[Integer]]) -> void
    def lists_at(lines)
      return if @lists_at == lines

      @lists_at = lines
      @service = nil
      reread
    end

    # The notes of locals_at that the text the checker reads holds. A note on
    # self may take the same line, and the checker then reads neither.
    #: () -> Hash[String, Hash[Integer, [String, String]]]
    def locals_read
      @locals_at.to_h do |path, notes|
        lines = noted_text(path).lines
        [path, notes.select { |line, note| lines[line - 1].to_s.chomp.end_with?(Implements.local(note)) }]
      end
    end

    # Leaves the refusals of a nil out that a test passes where the rounds
    # decided a type without it (LentNils).
    # @rbs decided: Array[Parameters::Decision]
    #: (Array[Parameters::Decision]) -> void
    def lending(decided)
      @decided_types = LentNils.types(decided)
    end

    # Has the checker read each named file as the text given, which says the
    # same as the file does in a form the checker follows, with every line and
    # column kept (OrRaise). It stands until the next call, so all that reads
    # the file again reads that text.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def saying_anew(texts)
      @said_anew = texts
      reread
    end

    # Has the checker read each named file as the text given, in which the
    # methods that a macro of the app makes stand as defs (WrittenOut). It
    # stands until the next call.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def writing_out(texts)
      @written_out = texts
      reread
    end

    # Yields while the checker reads each named file with an expression in
    # front of each of its places (ReaderTests), or a text in place of its
    # own (RangedRand), and gives what the block gave. What it said of the files as they are does not stay with Steep,
    # which reads them again when it is asked next.
    # @rbs places: Hash[String, Array[ReaderTests::Place]]
    # @rbs in_place: Hash[String, String]
    # @rbs &block: () -> T
    #: [T] (Hash[String, Array[ReaderTests::Place]], ?in_place: Hash[String, String]) { () -> T } -> T
    def telling(places, in_place: {}, &block)
      @told_at = places
      @in_place = in_place
      reread
      yield
    ensure
      @told_at = {}
      @in_place = {}
      reread
    end

    # Has the checker read each named signature file as the text given
    # (KeptInMemory). It stands until the next call.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def signing(texts)
      return if @signed == texts

      @signed = texts
      reread
    end

    # Yields while the diagnostics hold the hints about a nil that a written
    # type leaves out (MissedNils), and gives what the block gave.
    # @rbs asked: bool
    # @rbs &block: () -> T
    #: [T] (bool) { () -> T } -> T
    def with_missed_nils(asked, &block)
      @missed_nils = asked
      yield
    ensure
      @missed_nils = false
    end

    # Names the lines of the defs of a view helper that a class includes
    # too, by path, each with the type of self there: the view alone, or a
    # union of the view and those classes (HelperSelf).
    # @rbs notes: Hash[String, Hash[Integer, String]]
    #: (Hash[String, Hash[Integer, String]]) -> void
    def mixed_at(notes)
      @mixed_at = notes
    end

    # Names the lines that open a module which classes with nothing in common
    # hold, by path, each with the type of an instance of it (ModuleSelf).
    # @rbs notes: Hash[String, Hash[Integer, String]]
    #: (Hash[String, Hash[Integer, String]]) -> void
    def modules_at(notes)
      @modules_at = notes
    end

    # Hands the checker the app's templates, each read as a method body of
    # its view at a path of its own (Templates). Until then it reads none.
    # @rbs reads: Array[Templates::Read]
    #: (Array[Templates::Read]) -> void
    def templating(reads)
      @pages = reads
      none = {} #: Hash[String, String]
      @templates = reads.to_h do |read|
        text = Templates.with_locals(read, @view_locals.fetch(read.view.to_s, []), @view_held.fetch(read.path, []), @view_loaded[read.path])
        [read.checked, Templates.with_passed(text, @view_passed.fetch(read.path, none))]
      end
    end

    # Yields while each template is a Ruby file like the others, at the path
    # and the column of the text the checker reads, and gives what the block
    # gave with each diagnostic at the template's own place. What settles a
    # refusal in a Ruby file then settles it in a page, with no word of
    # templates in it.
    # @rbs &block: () -> Array[[Diagnostic, (Call | Read)?]]
    #: () { () -> Array[[Diagnostic, (Call | Read)?]] } -> Array[[Diagnostic, (Call | Read)?]]
    def with_pages_as_files(&block)
      @pages_as_files = true
      @moved.clear
      placed_in_templates(yield)
    ensure
      @pages_as_files = false
    end

    # The texts of the app's templates while they are files, by the path that
    # the checker reads them at. A page that sigfactory made for a default or
    # for a route is no text of the app's.
    #: () -> Hash[String, String]
    def page_texts
      return {} unless @pages_as_files

      @templates.reject { |path, _| path.end_with?(DefaultValues::SUFFIX) || path.start_with?(Templates::ROUTES) }.transform_values(&:text)
    end

    # The text the checker reads for a template, by the path it reads it at.
    # @rbs checked: String
    #: (String) -> String
    def template_text(checked) = @templates.fetch(checked).text

    # Names the instance variables that may hold nil in a view, by the view
    # class, which no code writes while a page renders. The templates then
    # read each through a local (Templates.with_locals). Gives whether that
    # changed what the checker reads. The notes name, for the path of a
    # template, the ones that hold a value wherever it renders (Guarded), and
    # loaded the ones that hold a record of a class that a query loaded.
    # passed gives the types of the locals that the renders hand a partial
    # (PartialLocals).
    # @rbs names: Hash[String, Array[String]]
    # @rbs notes: Hash[String, Hash[Integer, [String, String]]]
    # @rbs loaded: Hash[String, Hash[String, String]]
    # @rbs passed: Hash[String, Hash[String, String]]
    #: (Hash[String, Array[String]], ?Hash[String, Hash[Integer, [String, String]]], ?Hash[String, Hash[String, String]], ?passed: Hash[String, Hash[String, String]]) -> bool
    def view_locals(names, notes = {}, loaded = {}, passed: {})
      held = notes.slice(*@pages.map(&:path)).transform_values { _1.each_value.map(&:first).sort }
      return false if @view_locals == names && @view_held == held && @view_loaded == loaded && @view_passed == passed

      @view_locals = names
      @view_held = held
      @view_loaded = loaded
      @view_passed = passed
      templating(@pages)
      !@pages.empty?
    end

    # Has the checker read the top level of each Rake file with self as
    # RakeFiles::MAIN, whose signature includes the modules Rake extends
    # main with, where on is true. Until then it reads them as they are.
    # @rbs on: bool
    #: (bool) -> void
    def raking(on)
      @raking = on
    end

    # Has the checker read the top level of each file a library runs with
    # self as the class given for its path (LibraryFiles). Until then it
    # reads them as they are.
    # @rbs owners: Hash[String, String]
    #: (Hash[String, String]) -> void
    def running(owners)
      @file_owners = owners
    end

    # The Rake files the checker reads as they are though raking is on,
    # each with the reason.
    #: () -> Hash[String, String]
    def rake_files_unwrapped
      return {} unless @raking

      checked_files.select { RakeFiles.file?(_1) }.filter_map do |path|
        _, reason = RakeFiles.wrap(Inputs.text(File.join(@root, path)))
        [path, reason] if reason
      end.to_h
    end

    # The files a library runs that the checker reads as they are though
    # running names their object, each with the reason.
    #: () -> Hash[String, String]
    def library_files_unwrapped
      @file_owners.filter_map do |path, owner|
        _, reason = LibraryFiles.wrap(Inputs.text(File.join(@root, path)), owner)
        [path, reason] if reason
      end.to_h
    end

    # A file's text, or the one said in its place (saying_anew).
    # @rbs path: String
    #: (String) -> String
    def own_text(path)
      @said_anew.fetch(path) do
        @templates[path]&.text || @written_out[path] || begin
          text = Inputs.text(File.join(@root, path))
          # One object while the file says the same: Trees knows a text by it.
          @read_texts[path] == text ? @read_texts.fetch(path) : @read_texts[path] = text
        end
      end
    end

    # A literal receiver cannot short-circuit to nil. Replace only the
    # ampersand so the checker sees a normal call at the same offsets.
    # @rbs text: String
    #: (String) -> String
    def self.literal_calls(text)
      return text unless text.include?("&.")

      tree = Trees.of(text)
      return text unless tree.success?

      copy = nil #: String?
      Trees.nodes(tree.value).each do |node|
        next unless node.is_a?(Prism::CallNode) && node.safe_navigation?

        receiver = node.receiver
        loop do
          group = receiver
          break unless group.is_a?(Prism::ParenthesesNode) && (body = group.body).is_a?(Prism::StatementsNode) && body.body.one?

          receiver = body.body.first
        end
        case receiver
        when Prism::StringNode, Prism::SymbolNode, Prism::TrueNode, Prism::FalseNode,
             Prism::IntegerNode, Prism::FloatNode, Prism::HashNode, Prism::ArrayNode
          at = node.call_operator_loc or next
          (copy ||= text.b).setbyte(at.start_offset, 32)
        end
      end
      return text unless copy

      copy.force_encoding(text.encoding)
      Trees.of(copy).success? ? copy : text
    end

    # The text with an element in place of each pick from a list written out,
    # and, in the rounds, a method with a type in place of each conversion of
    # a request's value, and an untyped list in place of each `Array()` of
    # lists_at.
    # @rbs text: String
    # @rbs path: String
    #: (String, String) -> String
    def with_picks(text, path)
      lists = @lists_at[path]
      text = WrappedLists.in_place(text, lists) if lists
      picked = PickedValues.written(text, @picks, rounds: !@unmarked.nil?)
      @unmarked ? RequestConversions.written(picked, @conversions) : picked
    end

    # Inspect all original sources for replacements. Only the temporary
    # project receives the refined signatures, including any draft edits.
    #: (Facts, Workspace, Hash[String, String]) { (String) -> String? } -> void
    def constructor_helpers(facts, workspace, texts)
      files = texts.select { |path, text| path.start_with?("test/") && text.include?(".new") }
      candidates = files.transform_values { SetUp.constructors(_1) }.reject { |_, rows| rows.empty? }
      specs = texts.select { |path, text| path.start_with?("spec/") && text.include?("let") && (text.include?("create") || text.include?(".new")) }
                   .transform_values { Specs.factory_lets(_1) }.reject { |_, rows| rows.empty? }
      literals = texts.select { |path, text| path.start_with?("spec/") && text.include?("let") }
                      .transform_values { Specs.literal_lets(_1) }.reject { |_, lines| lines.empty? }
      return if specs.empty? && candidates.empty? && literals.empty?

      sources = workspace.other_texts([])
      all = sources.merge(texts)
      changes = {} #: Hash[String, String]
      unless specs.empty? && literals.empty?
        overridden = Workspace.group_override(all, Redefined.definitions(all), "create")
        memoized = workspace.memoized(all, facts)
        counts = memoized.map { |_, group, name, _, _| [group, name] }.tally
        memoized.each do |path, group, name, line, refused|
          next if refused || counts.fetch([group, name]) != 1 || !name.match?(/\A[a-z_]\w*\z/)

          if (literal = literals.dig(path, line))
            owner = group.delete_prefix("::")
            next if SetUp.helper_stubbed?(sources.values, name, owner, rspec: true, constructor: false)

            signature = File.join(Workspace::SIGNATURES, Signatures.path_of(owner))
            original = changes[signature] || yield(signature)
            next unless original && original.include?("class ::#{owner} < ")

            pattern = /^(  def #{Regexp.escape(name)}: \(\)(?: \?\{ \(\?\) -> untyped \})? -> )untyped$/
            next unless original.scan(pattern).one?

            changes[signature] = original.sub(pattern) { "#{Regexp.last_match(1)}#{literal}" }
            next
          end
          call = specs.dig(path, line) or next
          next if call.name == :create && overridden
          (candidates[path] ||= []) << [group.delete_prefix("::"), name, call]
        end
      end
      if candidates.empty?
        test_results(changes) unless changes.empty?
        return
      end

      rspec = facts.test_libraries.nil? || !!facts.test_libraries&.any? { _1.feature.include?("rspec") }
      call_files(candidates.keys).each do |file|
        calls = file["calls"] or next
        candidates.fetch(file.fetch("path")).each do |owner, name, call|
          memoized_helper = file.fetch("path").start_with?("spec/")
          next unless calls.any? { |row| row["receiver_type"] == "self" && row["method_decls"] == ["::#{owner}##{name}"] && row["return_type"] == "untyped" }
          sites = calls.select do |row|
            row["method_name"] == call.name.to_s && row.dig("start", "line") == call.location.start_line &&
              row.dig("start", "column") == call.location.start_character_column && row.dig("end", "line") == call.location.end_line &&
              row.dig("end", "column") == call.location.end_character_column
          end
          site = sites.first
          type = site&.fetch("return_type", nil)
          next unless sites.one? && site && site["kind"] == "typed" && type.is_a?(String)
          if call.name == :create
            # Steep gives self without its enclosing class. The exact
            # helper declaration and memoized block above identify it.
            next unless site["receiver_type"] == "self"
            next if site.key?("self_type") && site["self_type"] != "::#{owner}"
            next unless site["method_decls"] == ["::FactoryBot::Syntax::Methods#create"]
            next unless type.match?(/\A(?:::[A-Z]\w*)+\z/) && facts.model(type.delete_prefix("::"))
          else
            target = call.receiver&.slice or next
            next unless memoized_helper || SetUp.single_helper_owner?(sources.values, owner)
            next if SetUp.helper_stubbed?(sources.values, name, target, rspec:)
            next unless site["receiver_type"] == "singleton(::#{target})"
            next unless site["method_decls"] == ["::#{target}.new"] || site["method_decls"] == ["::BasicObject.new"]
            next unless type == "::#{target}" || type == "(::#{target} & ::#{target}::_Unsaved)"
            next unless SetUp.ordinary_new?(facts, target)
          end

          path = File.join(Workspace::SIGNATURES, Signatures.path_of(owner))
          original = changes[path] || yield(path)
          next unless original && original.include?("class ::#{owner} < ") && (memoized_helper || original.include?("class ::#{owner} < ::ActiveSupport::TestCase\n"))

          pattern = /^(  (?:private )?def #{Regexp.escape(name)}: .* -> )untyped$/
          next unless original.scan(pattern).one?

          changes[path] = original.sub(pattern) { "#{Regexp.last_match(1)}#{type}" }
        end
      end
      test_results(changes) unless changes.empty?
    end

    # Use the signatures only while checking tests, leaving the files that
    # inference wrote untouched.
    #: (Hash[String, String]) -> void
    def test_results(signatures)
      @test_results = signatures
      reread
    end

    # Apply setup facts only to the check, after signature inference.
    #: (Hash[String, SetUp::Narrowed]) -> void
    def setup_reads(edits)
      @setups = edits
      reread
    end

    # Exclude only the === calls of the inserted case guards. A test
    # declaration can itself make calls on the same opening line.
    #: (String, Array[Hash[String, untyped]]) -> Array[Hash[String, untyped]]
    def original_test_calls(path, calls)
      edit = @setups[path]
      return calls unless edit && !@in_place.key?(path)

      calls.reject { _1["method_name"] == "===" && edit.added?(_1.dig("start", "line"), _1.dig("start", "column")) }
    end

    # The text with sigfactory's own notes. The notes about unsaved records
    # go in first: Implements leaves a line that has a note already.
    # @rbs path: String
    #: (String) -> String
    def noted_text(path)
      if @templates.key?(path)
        text = @in_place.fetch(path) { own_text(path) }
        told = @told_at[path]
        text = ReaderTests.written(text, told) if told
        return text
      end

      text = own_text(path)
      return RakeFiles.wrap(text).first || text if @raking && RakeFiles.file?(path)
      return @signed.fetch(path, text) unless path.end_with?(".rb")

      text = @in_place.fetch(path) { @setups[path]&.text || text }
      text = with_picks(Project.literal_calls(text), path)
      told = @told_at[path]
      text = ReaderTests.written(text, told) if told
      # sigfactory's own notes go in after, so they stay.
      text = Asserted.blank(text) if @plain_inference
      text = GenericTails.rewrite(text).text if @generic_tails
      given = @locals_at[path]
      text = Implements.locals(text, given) if given
      notes = @unsaved_at[path]
      text = Implements.noted(text, notes) if notes
      guarded = @guarded_at[path]
      text = Implements.noted(text, guarded) if guarded
      mixed = @mixed_at[path]
      text = Implements.noted(text, mixed) if mixed
      modules = @modules_at[path]
      text = Implements.instances(text, modules) if modules
      held = @held_at[path]
      text = Implements.held(text, held) if held
      text = Implements.annotate(text, @known, @self_of, @instance_of, path)
      text = SelfNotes.noted(text, @instance_of)
      owner = @file_owners.fetch(path, nil)
      return text unless owner

      LibraryFiles.wrap(text, owner).first || text
    end

    # The text the checker reads for a Ruby file, a path from the root, with
    # the notes of the locals whose elements are in doubt (Widened).
    # @rbs path: String
    #: (String) -> String
    def source(path)
      return @test_results.fetch(path) if @test_results.key?(path)

      text = noted_text(path)
      notes = @widened_at.fetch(path, nil)
      BackReferences.numbered(notes ? Implements.locals(text, notes) : text)
    end

    # The text with test/ and spec/ where check_tests is on, db/ where
    # check_db is on, and the app's other Ruby where check_scripts is on,
    # checked by the target that checks app/. A Steepfile with no such
    # target, with two, or whose text does not show its block under its
    # name gets none, with the reason: a guess could check them with the
    # signatures of another target.
    # @rbs text: String
    #: (String) -> String
    def with_tests(text)
      widened, reason = widen(text, tests: @tests, db: @db, scripts: @scripts, beside: @beside)
      @tests_unread = reason
      widened
    end

    # The Steepfile a rename tool reads: the checker's, with every Ruby
    # file of the app that it does not read checked too, whatever the
    # switches say. A rename must see each call of a name, and a call the
    # checker cannot type only stops the rename there; the check reads the
    # extra files only where a switch turns them on, since their lines are
    # not all true yet.
    #: () -> String
    def steepfile_for_renames = widen(@steepfile, tests: true, db: true, scripts: true).first

    # The text with the given kinds of files checked by the target that
    # checks app/, and why it has none of them, if so. A folder the app
    # does not have, or a file a target checks already, is left out.
    # @rbs text: String
    # @rbs tests: bool
    # @rbs db: bool
    # @rbs scripts: bool
    # @rbs beside: Set[String] -- the scripts to leave out
    #: (String, tests: bool, db: bool, scripts: bool, ?beside: Set[String]) -> [String, String?]
    def widen(text, tests:, db:, scripts:, beside: Set.new)
      steep = steep_of(text)
      loader = Steep::Services::FileLoader.new(base_dir: Pathname(@root))
      checked = steep.targets.to_h do |target|
        [target.name.to_s, [*target.groups, target].flat_map { loader.each_path_in_patterns(_1.source_pattern).to_a }.select { target.possible_source_file?(_1) }.map(&:to_s)]
      end
      app = checked.select { |_, paths| paths.any? { _1.start_with?("app/") } }.keys
      return [text, app.empty? ? "no target of the Steepfile checks app/" : "targets #{app.join(" and ")} each check app/"] if app.size != 1
      return [text, "the Steepfile's text does not show the block of target #{app.first}, which checks app/"] unless Steepfile.shown(text).include?(app.first)

      wanted = [*(%w[test spec] if tests), *("db" if db)] #: Array[String]
      folders = wanted.select { |folder| File.directory?(File.join(@root, folder)) && checked.values.flatten.none? { _1.start_with?("#{folder}/") } }
      read = checked.values.flatten.to_set
      files = scripts ? self.scripts.reject { read.include?(_1) || beside.include?(_1) } : [] #: Array[String]
      tests = folders & %w[test spec]
      return [Steepfile.with_checks(text, app.first, folders + files), nil] if tests.empty? || !@apart

      # What a test helper's require mixes in holds in the test process
      # only, so the tests get a target of their own, a copy of the one
      # that checks app/ that reads those signatures too, and app/ does
      # not see them. Each target loads the signatures on its own.
      target = steep.targets.find { _1.name.to_s == app.first } or return [text, nil]
      copied = Steepfile.with_copy(text, app.first, TESTS_TARGET, ignored: target.source_pattern.patterns, checks: tests, signatures: [TEST_SIGNATURES])
      [Steepfile.with_ignored_signatures(Steepfile.with_checks(copied, app.first, folders - tests + files), app.first, [TEST_SIGNATURES]), nil]
    end

    # Folders at the top that hold no Ruby of the app's own, or Ruby another
    # switch reads: the tests (check_tests), db/ (check_db), the signatures,
    # and what a tool writes or installs.
    NOT_SCRIPTS = %w[test spec db sig vendor node_modules tmp log storage coverage public].freeze #: Array[String]

    # Ruby files Bundler or sigfactory reads, not the app: checking them
    # would ask for their DSL, which no signature of the app declares.
    TOOL_FILES = %w[Gemfile config/sigfactory.rb].freeze #: Array[String]

    # The app's Ruby that none of app/, lib/, the tests, or db/ holds, as
    # paths from the root: config/ (the routes and the initializers), the
    # Rake tasks, the Rakefile, config.ru, a script under bin/ or script/
    # whose first line runs Ruby, and any other Ruby at the top. Each is a
    # path of its own, not a folder, because Steep reads only `.rb` in a
    # folder and a Rake task or a script has no such extension. A path a
    # glob would read as a pattern is left out, since the Steepfile names
    # patterns.
    # @rbs pattern: String
    #: (?String) -> Array[String]
    def scripts(pattern = "**/*")
      Dir.glob(pattern, base: @root).sort.select do |path|
        next false if NOT_SCRIPTS.include?(path.split("/").first) || TOOL_FILES.include?(path) || path.end_with?(".gemspec") || path.match?(/[*?\[\]{}\\]/)

        full = File.join(@root, path)
        next false unless File.file?(full)

        if path.end_with?(".rb", ".rake", ".ru") || File.basename(path) == "Rakefile"
          true
        elsif File.extname(path).empty? && path.start_with?("bin/", "script/")
          File.open(full, "rb") { _1.gets.to_s }.match?(/\A#!.*\bruby\b/)
        else
          false
        end
      end
    end

    # Whether a file that a target checks is Ruby by its name: a Rake file,
    # a rackup file, and a script with no extension count as `.rb` does.
    # @rbs path: String
    #: (String) -> bool
    def self.ruby?(path) = path.end_with?(".rb", ".rake", ".ru") || File.extname(path).empty?

    # The target that checks test/ and spec/ where the test helpers' requires
    # mixed something in, and the signatures of what they mixed in, which
    # only that target reads.
    TESTS_TARGET = "sigfactory_tests" #: String
    TEST_SIGNATURES = "sig/sigfactory/#{Signatures::TESTS_PATH}" #: String

    # The project of the app at root, checked by scarp where its gem and
    # its binary are there, and by Steep anywhere else. refusals is the file
    # that keeps what scarp's project asks Steep (KeptRefusals).
    # @rbs root: String
    # @rbs refusals: String?
    #: (String, ?refusals: String?) -> Project
    def self.open(root, refusals: nil) = ScarpProject.available? ? ScarpProject.new(root, refusals: refusals) : new(root)

    # Whether the checker says only that a signature sigfactory wrote names a
    # deprecated class. The line is not the app's to change, and a class that
    # a library adds to keeps those methods for as long as Ruby has it.
    # @rbs path: String
    # @rbs id: String
    #: (String, String) -> bool
    def self.written_deprecation?(path, id) = id == DEPRECATED_NAME && path.start_with?(Inputs::OUTPUT)

    # Whether Ruby itself comes with the library: as a default gem, or as a
    # file of its standard library. A name that is neither may be misspelled.
    # @rbs library: String
    #: (String) -> bool
    def self.ruby_ships?(library)
      Gem::Specification.default_stubs.any? { _1.name == library } || File.file?(File.join(RbConfig::CONFIG.fetch("rubylibdir"), "#{library}.rb"))
    end

    # Every error and warning of the given files, paths from the root, or of
    # every file the Steepfile names, with the call each argument diagnostic
    # sits on. Code Steep did not check comes as an error whatever the
    # Steepfile says, because Steep reports it as a hint or not at all and a
    # run that hides it looks clean. With untyped, each call Steep could not
    # check because its receiver is untyped comes as a warning too. With
    # every, so do the refusals that stand only on the overload the checker
    # took for an untyped argument, as the checker itself gives them. With
    # hints, so does whatever else the checker says, the Steepfile aside.
    # Without paths, the files that are read for types alone (only_read)
    # say nothing.
    # @rbs paths: Array[String]
    # @rbs untyped: bool
    # @rbs every: bool
    # @rbs hints: bool
    #: (?Array[String], ?untyped: bool, ?every: bool, ?hints: bool) -> Array[[Diagnostic, (Call | Read)?]]
    def diagnostics(paths = [], untyped: false, every: false, hints: false)
      changes = load
      silent = paths.empty? ? only_read : Set.new #: Set[String]
      found = [] #: Array[[Diagnostic, (Call | Read)?]]
      # By the text of the path, as ScarpProject orders them: a Pathname
      # puts a folder's files before the file of the folder's name.
      changes.keys.sort_by(&:to_s).each do |path|
        next unless paths.empty? ? !silent.include?(path.to_s) : paths.include?(path.to_s)

        if path.extname == ".rbs"
          found.concat(signature_diagnostics(path))
        else
          found.concat(source_diagnostics(path, untyped: untyped, every: every, hints: hints))
        end
      end
      in_templates(every ? found : without_procs(found))
    end

    # Where in the files the checker refused a call only because of the
    # overload it took for an untyped argument (OtherOverloads): the line,
    # column, and id of each such diagnostic, by path. A file that Steep gave
    # no typing has no entry. The texts are the files as Steep is to read
    # them (AskedDefs); it reads no other Ruby file, since none of them says
    # a type. ScarpProject asks a Steep project, because scarp's document
    # does not say what the other overloads return.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, Array[[Integer, Integer, String]]]
    def refused_by_choice(texts)
      read = signature_paths.to_h { [_1, source(_1)] }.merge(texts)
      # Steep takes a changed file into the signatures it holds in a third of
      # the time it needs to read all of them. A file that is gone stays
      # there, so then it starts anew.
      sent = (@sent if @service) || {} #: Hash[String, String]
      if sent.any? { |name, _| name.end_with?(".rbs") && !read.key?(name) }
        @service = nil
        sent = {} #: Hash[String, String]
      end
      changed = read.reject { |name, text| sent[name] == text }
      service.update(changes: changed.to_h { |name, text| [Pathname(name), [Steep::Services::ContentChange.string(text)]] }) unless changed.empty?
      @sent = sent.merge(read)
      @checked.clear
      found = {} #: Hash[String, Array[[Integer, Integer, String]]]
      texts.each_key do |name|
        path = Pathname(name)
        target = @steep.target_for_source_path(path) or next
        diagnostics = typecheck(path, target) || []
        file = checked_file(path)
        next unless file.typing

        others = other_overloads(path, target, file, parents_of(file.node)) or next
        found[name] = diagnostics.select { others.explains?(_1) }.map { [*start_of(_1.location), _1.diagnostic_code] }
      end
      found
    end

    # Every signature file of the app that some target reads, sigfactory's
    # own included.
    #: () -> Array[String]
    def signature_paths
      Dir.glob("**/*.rbs", base: @root).select { |file| @steep.targets.any? { _1.possible_signature_file?(Pathname(file)) } }.sort
    end

    # What the signatures say of the overloads of a method, as they stand on
    # disk now.
    #: () -> DeclaredOverloads
    def declared_overloads
      (@overloads ||= DeclaredOverloads.new).read(library_texts.merge(signature_paths.to_h { [_1, Inputs.text(File.join(@root, _1))] }))
    end

    # The library signatures by their paths. Another Steepfile text may name
    # other libraries (reading).
    #: () -> Hash[String, String]
    def library_texts
      steep, texts = @library_texts
      return texts if texts && steep.equal?(@steep)

      Declarations.library_files(@steep.targets.map(&:new_env_loader)).to_h { |path, text| [path.to_s, text] }.tap { @library_texts = [@steep, _1] }
    end

    # Every Ruby file some target of the Steepfile type checks, by its path
    # from the root, found as Steep finds them: by the check patterns.
    #: () -> Array[String]
    def checked_files = files_of(@steep)

    # The same of the project that another text of the Steepfile gives.
    # @rbs steep: untyped
    #: (untyped) -> Array[String]
    def files_of(steep)
      loader = Steep::Services::FileLoader.new(base_dir: Pathname(@root))
      found = steep.targets.flat_map do |target|
        [*target.groups, target].flat_map do |group|
          pattern = group.source_pattern
          # For plain directories, start with relative names instead of
          # making every absolute path relative again. Revisit the files
          # each time, since a check can add or remove sources.
          folders = pattern.patterns
          unless pattern.ext == ".rb" && folders.all? { _1.match?(/\A[\w-]+\z/) && File.directory?(File.join(@root, _1)) }
            next loader.each_path_in_patterns(pattern).to_a
          end

          folders.flat_map do |folder|
            Dir.glob("**/*.rb", base: File.join(@root, folder)).filter_map do |name|
              path = Pathname("#{folder}/#{name}")
              path if File.file?(File.join(@root, path)) && !pattern.ignore?(path)
            end
          end
        end
      end
      found.select { |path| steep.targets.any? { _1.possible_source_file?(path) } }.map(&:to_s).uniq.sort
    end

    # Which files another text of the Steepfile would have the checker read,
    # with what the app's switches add today. A path needs no file there.
    # @rbs text: String
    #: (String) -> ^(String) -> bool
    def checked_under(text)
      targets = steep_of(widen(text, tests: @tests, db: @db, scripts: @scripts, beside: @beside).first).targets
      ->(path) { targets.any? { _1.possible_source_file?(Pathname(path)) } }
    end

    # Whether some target of the Steepfile reads the signature file.
    # @rbs path: String
    #: (String) -> bool
    def reads?(path) = @steep.targets.any? { _1.possible_signature_file?(Pathname(path)) }

    # Whether the checker reads the app's templates, as `templating` hands them.
    #: () -> bool
    def reads_templates? = !@templates.each_key.all? { _1.end_with?(DefaultValues::SUFFIX) }

    # The library signatures (core, the Steepfile's libraries, and the RBS
    # collection) of each target that reads the signature file, or of every
    # target when none does: what a signature written there can name. A
    # signature directory the Steepfile names outside sig/, such as one that
    # holds a dependency's signatures, is read as a library too: what it
    # declares is not the project's own claim, and a skeleton that declared
    # a constant again beside it would make the environment fail.
    # @rbs path: String
    #: (String) -> Array[RBS::EnvironmentLoader]
    def libraries(path)
      readers = @steep.targets.select { _1.possible_signature_file?(Pathname(path)) }
      external = external_signatures
      (readers.empty? ? @steep.targets : readers).map do |target|
        loader = target.new_env_loader
        external.fetch(target.name.to_s).each { loader.add(path: Pathname(@root).join(_1)) }
        loader
      end
    end

    # The default target names one literal directory. A file named sig,
    # a glob or another root still needs the loader's full path handling.
    #: (untyped) -> bool
    def sig_directory?(pattern)
      pattern.patterns == ["sig"] && pattern.ext == ".rbs" && File.directory?(File.join(@root, "sig"))
    end

    # Enumerate files as the target does. Loading a whole prefix would
    # pick up the generated skeleton itself for signature ".".
    #: () -> Hash[String, Array[String]]
    def external_signatures
      loader = Steep::Services::FileLoader.new(base_dir: Pathname(@root))
      @steep.targets.to_h do |target|
        files = [*target.groups, target].flat_map do |group|
          # Every file of this directory is rejected by the prefix below.
          pattern = group.signature_pattern
          sig_directory?(pattern) ? [] : loader.each_path_in_patterns(pattern).to_a
        end
        paths = files.select { target.possible_signature_file?(_1) }.map(&:to_s).reject { _1.start_with?("sig/") }
        [target.name.to_s, paths.uniq.sort]
      end
    end

    #: () -> Array[String]
    def dependency_signatures = external_signatures.values.flatten.uniq.sort

    # What keeps Steep from reading the RBS collection a target uses, nil
    # when nothing does or no target uses one. Without the collection there
    # are no Rails signatures, and every model call is an error.
    #: () -> String?
    def missing_collection
      @steep.targets.each do |target|
        found = target.options.load_collection_lock(force: true)
        case found
        when nil, RBS::Collection::Config::Lockfile then next
        when Pathname then return "#{found.relative_path_from(@root)} is missing"
        when RBS::Collection::Config::CollectionNotAvailable then return "the RBS collection is not installed"
        else return "#{target.options.collection_lock_path.relative_path_from(@root)} does not parse"
        end
      end
      nil
    end

    # Every call, in the given files or in every file the Steepfile checks,
    # to a query method that only Active Record answers, with at least one
    # argument: a call with none names nothing sigfactory checks. Each comes
    # with what Steep knows of its receiver.
    # @rbs paths: Array[String]
    # @rbs roots: bool
    #: (?Array[String], ?roots: bool) -> Array[Query]
    def queries(paths = [], roots: false)
      load.keys.sort.flat_map do |path|
        next [] unless service.source_files.key?(path) && (paths.empty? || paths.include?(path.to_s))

        source_queries(path, roots:)
      end.map { in_template(_1) }
    end

    # The diagnostics with each one in a template at the template's place,
    # or at line 0 and saying so where the handler did not keep the line.
    # The method a template is read as and the code the handler writes for
    # itself are not the app's, so what the checker says of them is left out.
    # @rbs found: Array[[Diagnostic, (Call | Read)?]]
    #: (Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def in_templates(found)
      own = found.select do |diagnostic,|
        template = @templates[diagnostic.path] or next true
        next false if diagnostic.id == UNDECLARED_DEFINITION
        # sigfactory writes the calls of a route, `OrdersController.new.show`,
        # so a controller with no type is said once, at its name.
        next false if diagnostic.id == UNTYPED_CALL && template.checked.start_with?(Templates::ROUTES)

        # The column is one of the text that the checker just read, which a
        # pass may have written something into.
        read = template.with(text: noted_text(template.checked))
        written = Templates.written(read, Inputs.text(File.join(@root, template.path)), diagnostic.line, diagnostic.column, argument: ARGUMENT_DIAGNOSTICS.include?(diagnostic.id))
        @moved << diagnostic if written == :file
        # A call that a pass wrote to ask the checker something stands in no
        # line of the page (HandedNils).
        written != :handler || @asking == true
      end
      @pages_as_files ? own : placed_in_templates(own)
    end

    # Whether what the checker says of a page counts where the page does not
    # write the name.
    # @rbs on: bool
    #: (bool) -> void
    def asking(on)
      @asking = on
    end

    # @rbs found: Array[[Diagnostic, (Call | Read)?]]
    #: (Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def placed_in_templates(found)
      found.map do |diagnostic, call|
        template = @templates[diagnostic.path] or next [diagnostic, call]
        placed = in_template(diagnostic)
        placed = placed.with(line: 0, message: "#{placed.message} #{Templates::MOVED}") if @moved.include?(diagnostic)
        placed = placed.with(message: placed.message.gsub(/\w+/) { template.named.fetch(_1, _1) }) unless template.named.empty?
        [placed, call]
      end
    end

    # A diagnostic or a query in a template at the template's own path and
    # place, so a line never names the text the checker read in its stead.
    #: (Diagnostic) -> Diagnostic
    #: (Query) -> Query
    def in_template(found)
      template = @templates[found.path] or return found
      line, column = Templates.place(template, found.line)
      found.with(path: template.path, line: line, column: column)
    end

    # Every def Steep type checked in the given files, or in every file the
    # Steepfile checks, with the type it gave the body and each return value.
    # Reuses the typing from an earlier check rather than checking again.
    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[Results::Result]
    def results(paths = [])
      checked_sources(paths).flat_map { source_results(_1) }
    end

    # The types Steep printed for the exits of the defs at the given places,
    # by path, line, and name: the body's and each return value's. Results
    # gives untyped for a hash with one untyped value; a caller that reads
    # the values apart (RecordEnds.known) asks here.
    # @rbs places: Set[[String, Integer, String]]
    #: (Set[[String, Integer, String]]) -> Hash[[String, Integer, String], Array[String]]
    def printed_exits(places)
      found = {} #: Hash[[String, Integer, String], Array[String]]
      checked_sources(places.map(&:first).uniq).each do |path|
        typing = checked_file(path).typing or next
        typing.source_index.method_index.each do |method_name, entry|
          entry.definitions.each do |node|
            place = [path.to_s, node.location.line, method_name.method_name.to_s] #: [String, Integer, String]
            next unless places.include?(place)

            body = node.children[node.type == :def ? 2 : 3]
            exits = body ? returns_in(body).map { _1.children.empty? ? "nil" : type_of(_1.children[0], typing) } : [] #: Array[String]
            found[place] = [body ? type_of(body, typing) : "nil", *exits]
          end
        end
      end
      found
    end

    # The returns written in the node, those of a nested def or lambda aside.
    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def returns_in(node)
      return [] if !node.is_a?(::Parser::AST::Node) || LOCAL_SCOPES.include?(node.type) || lambda_block?(node)

      node.type == :return ? [node] : node.children.flat_map { returns_in(_1) }
    end

    # The value of the block of each call with no receiver whose name is
    # among names, in the given files or in every file the Steepfile
    # checks, as a Result at the line the call opens on, with the call's
    # name as name and no owner: the caller says which method the block
    # becomes, as RSpec's let makes a method of its block. Reuses the
    # typing from an earlier check.
    # @rbs paths: Array[String]
    # @rbs names: Array[String]
    #: (Array[String], Array[String]) -> Array[Results::Result]
    def block_results(paths, names)
      checked_sources(paths).flat_map do |path|
        file = checked_file(path)
        typing = file.typing
        root = file.node
        next [] unless typing && root

        parents = parents_of(root)
        found = [] #: Array[Results::Result]
        stack = [root] #: Array[untyped]
        until stack.empty?
          node = stack.pop
          next unless node.is_a?(::Parser::AST::Node)

          stack.concat(node.children.reverse)
          next unless node.type == :block

          call = node.children[0]
          next unless call.type == :send && call.children[0].nil? && names.include?(call.children[1].to_s)

          found << body_result(path.to_s, call.location.line, nil, call.children[1].to_s, false, node.children[2], typing, parents)
        end
        found
      end
    end

    # Every write to an instance variable Steep type checked in the given
    # files, or in every file the Steepfile checks, with the type of the
    # written value. Reuses the typing from an earlier check.
    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[Results::Assignment]
    def assignments(paths = [])
      checked_sources(paths).flat_map { source_assignments(_1) }
    end

    # Every write to a local variable Steep type checked in the given files,
    # or in every file the Steepfile checks, with the type of the written
    # value, untyped where an untyped part made it. Reassigned reads them to
    # say when the checker's type of a local holds past a write in a block
    # or a loop. Reuses the typing from an earlier check.
    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[Reassigned::LocalWrite]
    def local_writes(paths = [])
      sources = checked_sources(paths)
      sources += template_sources.select { paths.empty? || paths.include?(_1.to_s) } if @pages_as_files
      sources.flat_map { source_local_writes(_1) }
    end

    # Every call Steep type checked in the given files, or in every file the
    # Steepfile checks, with the methods it reached and the type of each
    # argument. Reuses the typing from an earlier check.
    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[Parameters::Call]
    def calls(paths = [])
      sources = checked_sources(paths)
      sources += template_sources.select { paths.empty? || paths.include?(_1.to_s) } if @pages_as_files
      Interfaces.unsettled(sources.flat_map { source_calls(_1) })
    end

    # The same of the templates handed over (`templating`), each at the path
    # that the checker reads it by. calls leaves them out, since their
    # methods are none of the app's.
    #: () -> Array[Parameters::Call]
    def template_calls
      Interfaces.unsettled(template_sources.flat_map { source_calls(_1) })
    end

    # The writes of locals in the templates handed over, as local_writes
    # gives them.
    #: () -> Array[Reassigned::LocalWrite]
    def template_local_writes
      template_sources.flat_map { source_local_writes(_1) }
    end

    # The calls with no receiver whose value the checker typed as one that a
    # condition always takes as true, each by its path, line, column, and
    # name. An overload that an untyped argument chose says nothing.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Set[[String, Integer, Integer, String]]
    def true_calls(paths)
      found = checked_sources(paths).flat_map do |path|
        typing = checked_file(path).typing
        next [] unless typing

        typing.method_calls.filter_map do |node, call|
          next unless node.type == :send && node.children[0].nil?

          entry = call_entry(node, call)
          next unless entry["kind"] == "typed" && Results.always_true?(entry["return_type"])
          next if node.children.drop(2).any? { untyped_argument?(_1, typing) }

          [path.to_s, entry.dig("start", "line"), entry.dig("start", "column"), entry["method_name"]]
        end
      end #: Array[[String, Integer, Integer, String]]
      found.to_set
    end

    # Report the original paths instead of the generated Ruby wrappers.
    #: () -> Array[String]
    def unchecked_templates
      unchecked_sources(@templates.keys).map { @templates.fetch(_1).path }
    end

    # Report gaps in the last check without checking again or rebuilding calls.
    #: (Array[String]) -> Array[String]
    def unchecked_sources(paths)
      paths.reject do |path|
        typing = @checked[Pathname(path)]&.typing
        typing && !@failed.key?(path) && typing.errors.none? { _1.diagnostic_code == UNEXPECTED }
      end
    end

    # Every place of the files that gives a value, by path, or nil where the
    # checker lists none, as Steep does.
    # @rbs _paths: Array[String]
    #: (Array[String]) -> Hash[String, Array[ValueCoverage::Place]?]?
    def values(_paths) = nil

    # The files as the calls JSON of a rename tool reads them: each file's
    # path, whether the checker read it, and each call with where it is,
    # the declarations it reached, and the types of its receiver and its
    # value, and the file's diagnostics. A file the checker does not read
    # has the status unread. Unlike calls, it answers for templates too.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Array[Hash[String, untyped]]
    def call_files(paths)
      load unless @loaded
      paths.map do |name|
        path = Pathname(name)
        target = service.source_files.key?(path) && @steep.target_for_source_path(path)
        next { "path" => name, "kind" => "ruby", "status" => "unread" } unless target

        typecheck(path, target) unless @checked.include?(path)
        typing = checked_file(path).typing
        next { "path" => name, "kind" => "ruby", "status" => "error", "diagnostics" => [] } unless typing

        calls = typing.method_calls.map { |node, call| call_entry(node, call) }
                      .sort_by { [_1.dig("start", "line"), _1.dig("start", "column"), _1.dig("end", "line").to_i, _1.dig("end", "column").to_i] }
        diagnostics = typing.errors.map do |error|
          # A diagnostic about a type comment has the location of the RBS.
          line, column = error.location ? start_of(error.location) : [0, 0]
          { "code" => error.diagnostic_code, "start" => { "line" => line, "column" => column },
            "message" => error.header_line }
        end
        { "path" => name, "kind" => "ruby", "status" => "typed", "calls" => original_test_calls(name, calls), "diagnostics" => diagnostics }
      end
    end
    
    # Only the generated signatures can change between rounds. Every
    # source may use a changed type, so check all the sources again.
    # @rbs paths: Array[String]
    #: (Array[String]) -> void
    def reread_signatures(paths)
      return unless @loaded

      # A full load skips absent files. Start with a fresh service so
      # the declaration of a removed file cannot survive that load.
      if paths.any? { !File.file?(File.join(@root, _1)) }
        @service = nil
        reread
        return
      end

      changes = {} #: Hash[Pathname, Array[untyped]]
      paths.each do |file|
        path = Pathname(file)
        next unless reads?(file)

        changes[path] = [Steep::Services::ContentChange.string(source(file))]
      end
      service.update(changes: changes) unless changes.empty?
      @alias_builder = nil
      @checked.clear
    end

    # A project that answers results and assignments, reading the files
    # as this one does: this one.
    #: () -> Project
    def answering_results = self

    # Reads the files again before the next answer, as after sigfactory
    # wrote signatures: results and assignments reuse the last check
    # otherwise.
    #: () -> void
    def reread
      @loaded = false
      @checked.clear
    end

    # Reads the files as the other project does: the same Steepfile's text
    # with the libraries it added, the same notes, and the same templates.
    # What Steep holds of the signatures stays where the Steepfile's text is
    # the one it was read by, for refused_by_choice, which says what changed.
    # @rbs other: Project
    #: (Project) -> self
    def read_as(other)
      held = @service if @sent && @steepfile == other.steepfile_text
      @steepfile = other.steepfile_text
      @steep = steep_of(@steepfile) unless held
      @added_libraries = other.added_libraries
      @known, @self_of, @instance_of = other.implemented
      @unsaved_at = other.unsaved_notes
      @held_at = other.held_notes
      @guarded_at = other.guarded_notes
      @locals_at = other.locals_notes
      @lists_at = other.lists
      @mixed_at = other.mixed_notes
      @modules_at = other.module_notes
      @templates = other.templates
      @written_out = other.texts_written_out
      @picks = other.picked
      @conversions = other.converted
      @signed = other.signed
      @service = held
      reread
      self
    end

    # The Steepfile as the checker reads it, including the switches.
    #: () -> String
    def steepfile_text = @steepfile

    # Body inference in a plain project reads the text without the author's
    # type comments (Asserted): the checker takes each as given, and no run
    # has shown it. A check still reads them, and so does every answer
    # outside the rounds.
    #: (bool) -> void
    def plain_inference(on)
      return if @plain_inference == on

      @plain_inference = on
      @service = nil
      reread
    end

    # The notes that give a local its type in a def, by path and line, for
    # the rounds of body inference alone.
    # @rbs notes: Hash[String, Hash[Integer, [String, String]]]
    #: (Hash[String, Hash[Integer, [String, String]]]) -> void
    def widened_at(notes)
      return if @widened_at == notes

      @widened_at = notes
      @service = nil
      reread
    end

    # The picks from a list written out that the checker reads as an element.
    #: () -> Array[Symbol]
    def picked = @picks

    # Has the checker read a pick from a list written out as one of its
    # elements (PickedValues), for the picks named here: those that no code
    # of the app gives another body. Until then it reads the text as it is.
    # @rbs names: Array[Symbol]
    #: (Array[Symbol]) -> void
    def picks(names)
      return if @picks == names

      @picks = names
      @service = nil
      reread
    end

    # The conversions of a request's value that the rounds give a type.
    #: () -> Set[[Symbol, String]]
    def converted = @conversions

    # The signature texts that the checker reads in place of the files.
    #: () -> Hash[String, String]
    def signed = @signed

    # Has the checker give a conversion of a request's value its type in the
    # rounds (RequestConversions), for the ones named here with their key.
    # @rbs holds: Set[[Symbol, String]]
    #: (Set[[Symbol, String]]) -> void
    def conversions(holds)
      return if @conversions == holds

      @conversions = holds
      @service = nil
      reread
    end

    # Body inference reads the last statement of a listed def as a write to
    # a local (GenericTails), so a generic call there is solved from its
    # block and not from the skeleton's `-> untyped`. A check reads the
    # text as written.
    #: (bool) -> void
    def generic_tails(on)
      return if @generic_tails == on

      @generic_tails = on
      @service = nil
      reread
    end

    # What comes next only reports, and no type is written from it. Steep has
    # no flag for that; ScarpProject turns on the ones that were asked for.
    #: () -> void
    def extended = nil

    # Body inference joins types as SteepJoins says, so a type it reads
    # leaves no untyped arm out. A check joins them as Steep does.
    #: (bool) -> void
    def exact_joins(on)
      return if @exact_joins == on

      @exact_joins = on
      @service = nil
      reread
    end

    # Body inference gives a call by one of these names on a value with no
    # type the type it says, `bool`, `bool?`, `String`, or `Integer`
    # (AnswerTypes). A check knows none.
    #: (Hash[String, String]) -> void
    def untyped_answers(types)
      return if @untyped_answers == types

      @untyped_answers = types
      @service = nil
      reread
    end

    # The calls of raise and fail, by the place of their names, that give
    # their exit no value where the checker reached Kernel's
    # (Workspace#raise_ends). They change what the results say, not what
    # the checker reads.
    #: (Set[[String, Integer, Integer]]) -> void
    def raise_ends(places)
      @raise_ends = places
    end

    # The final reads guarded by a class whose === the app has not replaced.
    #: (Set[[String, Integer, Integer, Symbol]]) -> void
    def checked_reads(places)
      @checked_reads = places
    end

    # Whether a signature declares a class or module of the name.
    # @rbs name: String
    #: (String) -> bool
    def signed?(name) = @known.call(name)

    protected

    #: () -> [^(String) -> bool, ^(String) -> String?, ^(String) -> String?]
    def implemented = [@known, @self_of, @instance_of]

    #: () -> Hash[String, Templates::Read]
    def templates = @templates

    #: () -> Hash[String, String]
    def texts_written_out = @written_out

    #: () -> Hash[String, Hash[Integer, String]]
    def unsaved_notes = @unsaved_at

    #: () -> Hash[String, Hash[Integer, [String, String]]]
    def held_notes = @held_at

    #: () -> Hash[String, Hash[Integer, String]]
    def guarded_notes = @guarded_at

    #: () -> Hash[String, Hash[Integer, [String, String]]]
    def locals_notes = @locals_at

    #: () -> Hash[String, Hash[Integer, String]]
    def mixed_notes = @mixed_at

    #: () -> Hash[String, Hash[Integer, String]]
    def module_notes = @modules_at

    private

    # The Steep project of a Steepfile's text. Untyped here: the signatures
    # sigfactory ships name nothing of Steep's.
    # @rbs text: String
    #: (String) -> untyped
    def steep_of(text)
      path = File.join(@root, "Steepfile")
      project = Steep::Project.new(steepfile_path: Pathname(path))
      Steep::Project::DSL.parse(project, text, filename: path)
      project
    end

    # The Steepfile of the app, without the libraries of Ruby that this rbs
    # does not ship. Which ones it ships changes with its version (4.3.0
    # added weakref), and init writes the Steepfile once, so a bundle that
    # goes back to an older rbs would stop at a line sigfactory wrote.
    #: () -> String
    def written_steepfile
      Steepfile.without_libraries(Inputs.text(File.join(@root, "Steepfile")), @unshipped_libraries)
    end

    # The libraries the targets name that neither rbs, a gem of the bundle,
    # a collection, nor a folder the Steepfile names has signatures for.
    #: () -> Array[String]
    def undeclared_libraries
      targets = steep_of(Inputs.text(File.join(@root, "Steepfile"))).targets
      targets.flat_map { |target| undeclared_in(target.options) }.uniq.sort
    end

    # @rbs options: untyped
    #: (untyped) -> Array[String]
    def undeclared_in(options)
      paths = options.paths
      repository = RBS::Repository.new(no_stdlib: paths.customized_stdlib?)
      [paths.stdlib_root, *paths.repo_paths].compact.each { repository.add(Pathname(@root).join(_1)) }
      loader = RBS::EnvironmentLoader.new(core_root: nil, repository: repository)
      locked = options.collection_config_path && options.collection_lock ? options.collection_lock.gems.keys : [] #: Array[String]
      options.libraries.filter_map do |library|
        name, version = library.split(":", 2)
        name unless locked.include?(name) || loader.has_library?(library: name.to_s, version: version)
      end
    end

    # Built on first use: it reads every signature of the Steepfile's
    # libraries, which a project that only answers about the Steepfile, or
    # one scarp checks, never needs.
    #: () -> untyped
    def service
      @service ||= Steep::Services::TypeCheckService.new(project: @steep)
    rescue RBS::DuplicatedDeclarationError => e
      raise LibraryConflict, conflict(e)
    end

    public

    # A name alone does not say that nil takes the declared arguments or
    # gives the declared result. Widening an incompatible interface could
    # select a different overload at a call of the method.
    # Use the resolved type at the argument itself. Imports and compact
    # class declarations can give the same spelling different meanings.
    #: (Array[String], Array[String]) -> Hash[[String, Integer, Integer], String]
    def nil_interfaces(names, paths)
      return {} if names.empty?

      files = paths.to_h { |path| [path, Pathname(@root).join(path)] }
      found = nil #: Hash[[String, Integer, Integer], String]?
      libraries(paths.first || "sig/x.rbs").each do |loader|
        files.each_value { loader.add(path: _1) }
        signatures = Steep::Services::SignatureService.load_from(loader, implicitly_returns_nil: false)
        check = signatures.current_subtyping or return {}
        sources = files.transform_values { signatures.latest_source(_1) }
        return {} if sources.value?(nil)

        fitting = names.select do |name|
          type = RBS::Parser.parse_type("::#{name}", require_eof: true)
          type && fits_parameter?("nil", type, check, true)
        end.to_set
        here = {} #: Hash[[String, Integer, Integer], String]
        HandLines.claims(sources).each do |entry|
          next unless entry.kind == "argument" && entry.type.start_with?("::")

          type = RBS::Parser.parse_type(entry.type, require_eof: true)
          seen = Set.new #: Set[RBS::TypeName]
          loop do
            current = type
            break unless current.is_a?(RBS::Types::Alias) && current.args.empty? && seen.add?(current.name)

            env = signatures.latest_builder.env
            decl = env.type_alias_decls[env.normalize_type_name(current.name)]&.decl
            break unless decl && decl.type_params.empty?

            type = decl.type
          end
          next unless type.is_a?(RBS::Types::Interface) && type.args.empty?

          name = type.name.to_s.delete_prefix("::")
          here[[entry.path, entry.line, entry.column]] = name if fitting.include?(name)
        end
        found = found ? found.select { |key, value| here[key] == value } : here
      end
      found || {}
    rescue RBS::BaseError
      {}
    end

    # What keeps the libraries' signatures from loading together, as a
    # sentence, or nil. It loads them as Steep does, which takes seconds, so
    # it is asked only once a checker has failed.
    #: () -> String?
    def library_conflict
      @steep.targets.each do |target|
        RBS::Environment.from_loader(target.new_env_loader)
      rescue RBS::DuplicatedDeclarationError => e
        return conflict(e)
      end
      nil
    end

    # Whether what a call returns may hang on the untyped part of an
    # argument, as `pick([x])` does where one overload of pick takes a list
    # of integers and another a list of strings. The checker takes the first
    # overload that the arguments fit, and an untyped part fits anything.
    # The choice is sure where that overload takes the arguments whatever
    # the part is (read as top there), or where every overload they fit
    # returns one type. block is nil where nobody knows whether the call
    # passes one.
    # @rbs call: Parameters::Call
    # @rbs block: bool?
    #: (Parameters::Call, bool?) -> bool
    def choice_by_elements?(call, block)
      load unless @loaded
      subtyping = service.signature_services.values.first&.current_subtyping or return true
      # scarp gives no type of a literal beside a block it could not type.
      call = call.with(arguments: call.arguments.map { |node, type| [node, type == "untyped" ? Interfaces::LITERALS.fetch(node, type) : type] })
      call.reached.any? do |name|
        types = method_types_named(name) or next true
        next false if types.size < 2

        overloads = overload_values(types)
        shapes = (block.nil? ? [true, false] : [block]).map do |given|
          Overloads::Call.new(positionals: call.arguments.size, splat: !call.spread.nil?, keywords: call.keywords.keys, keyword_splat: !call.spread.nil?, block: given, loose: 0)
        end
        shapes.any? do |shape|
          fitting = types.each_index.select { |i| Overloads.reachable?(overloads.fetch(i), shape) && takes?(types.fetch(i), call, subtyping, sure: false) }
          first = fitting.first or next false
          next false if fitting.map { overloads.fetch(_1).returns }.uniq.size < 2

          !takes?(types.fetch(first), call, subtyping, sure: true, passes_block: shape.block)
        end
      end
    end

    # Those of the names that a signature declares as a class or a module
    # with no type parameter, so the name alone is a type.
    # @rbs names: Array[String]
    #: (Array[String]) -> Set[String]
    def plain_classes(names)
      load unless @loaded
      builder = alias_builder or return Set.new
      names.select do |name|
        next false unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)

        type_name = ::RBS::TypeName.parse("::#{name}")
        builder.env.class_decls.key?(type_name) && builder.build_instance(type_name).type_params.empty?
      rescue StandardError
        false
      end.to_set
    end

    # For each group of method names, the classes whose objects have all of
    # them by the signatures the checker reads, the project's own before
    # those of libraries. A class below another of the list is left out.
    # @rbs groups: Array[Array[String]]
    #: (Array[Array[String]]) -> Hash[Array[String], Array[String]]
    def classes_answering(groups)
      load unless @loaded
      builder = alias_builder or return {}
      names = groups.flatten.to_set(&:to_sym)
      holders = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[Symbol, Set[untyped]]
      builder.env.class_decls.each do |type_name, entry|
        entry.each_decl { |decl| Project.instance_names(decl).each { holders[_1] << type_name if names.include?(_1) } }
      end
      lines = builder.env.class_decls.filter_map do |type_name, entry|
        # RBS::Unnamed holds what Ruby gives no name to, such as ENV's class.
        next if !entry.is_a?(::RBS::Environment::ClassEntry) || type_name.to_s.start_with?("::RBS::Unnamed::")

        own = entry.each_decl.any? { |decl| decl.location&.buffer&.name.to_s.start_with?("sig/") }
        [type_name, own, builder.ancestor_builder.instance_ancestors(type_name).ancestors.map(&:name).to_set]
      rescue StandardError
        # A library's class that names one no signature declares.
        nil
      end
      # What every object answers, Active Support's blank? included, tells
      # no class from another.
      common = lines.find { |type_name, _, _| type_name.to_s == "::Object" }&.last || Set.new
      groups.to_h do |group|
        telling = group.reject { |name| holders.fetch(name.to_sym, Set.new).intersect?(common) }
        next [group, []] if telling.empty?

        fitting = lines.select { |_, _, above| telling.all? { |name| holders.fetch(name.to_sym, Set.new).intersect?(above) } }
        all = fitting.to_set(&:first)
        tops = fitting.reject { |type_name, _, above| above.any? { _1 != type_name && all.include?(_1) } }
        own, library = tops.partition { _1[1] }
        [group, [*own, *library].map { _1.first.to_s.delete_prefix("::") }]
      end
    end

    # The public instance methods a declaration of a class or module names.
    # @rbs decl: untyped
    #: (untyped) -> Array[Symbol]
    def self.instance_names(decl)
      return [] unless decl.respond_to?(:members)

      open = true
      decl.members.flat_map do |member|
        case member
        when ::RBS::AST::Members::Public then open = true
        when ::RBS::AST::Members::Private then open = false
        end
        next [] unless open && member.respond_to?(:kind) && member.kind != :singleton

        case member
        when ::RBS::AST::Members::MethodDefinition then [*(member.name unless member.visibility == :private)]
        when ::RBS::AST::Members::AttrReader then [member.name]
        when ::RBS::AST::Members::AttrWriter then [:"#{member.name}="]
        when ::RBS::AST::Members::AttrAccessor then [member.name, :"#{member.name}="]
        when ::RBS::AST::Members::Alias then [member.new_name]
        else [] #: Array[Symbol]
        end
      end
    end

    private

    # @rbs error: RBS::DuplicatedDeclarationError
    #: (RBS::DuplicatedDeclarationError) -> String
    def conflict(error)
      places = error.decls.filter_map(&:location)
      owners = places.map { owner_of(_1.buffer.name.to_s) }.uniq
      gems = owners.filter_map { _1.delete_prefix("the gem ") if _1.start_with?("the gem ") }
      fix = gems.empty? ? "" : "; to leave #{gems.last}'s out, list it under gems: in rbs_collection.yaml with ignore: true and run rbs collection install"
      at = places.map { "#{_1.buffer.name}:#{_1.start_line}" }.join(", ")
      "#{owners.join(" and ")} both declare #{error.name} (#{at}), so the signatures cannot load#{fix}"
    end

    # Who wrote the signature file at a path: Ruby's own signatures, a gem
    # through the RBS collection or its own sig/, or the app.
    # @rbs path: String
    #: (String) -> String
    def owner_of(path)
      collected = path[%r{/\.gem_rbs_collection/([^/]+)/}, 1]
      return "the gem #{collected}" if collected

      spec = Gem::Specification.each.find { path.start_with?("#{_1.full_gem_path}/") }
      return "the app's signatures" unless spec
      return "Ruby's own signatures" if spec.name == "rbs"

      "the gem #{spec.name}"
    end

    # @rbs path: Pathname
    # @rbs roots: bool
    #: (Pathname, roots: bool) -> Array[Query]
    def source_queries(path, roots:)
      target = @steep.target_for_source_path(path) or return []
      typecheck(path, target)
      file = checked_file(path)
      typing = file.typing
      root = file.node
      return [] unless typing && root

      parents = parents_of(root)
      # Self, the method, and the instance variables declared are the same
      # everywhere in one body, and each question checks the whole file
      # again, so a body is asked once.
      contexts = {} #: Hash[untyped, untyped]
      contexts.compare_by_identity
      context = lambda do |node|
        body = body_around(node, parents)
        contexts.fetch(body) { contexts[body] = context_at(path, target, file.content, node) }
      end #: ^(untyped) -> untyped
      calls = [root, *parents.keys].select { roots ? %i[send csend].include?(_1.type) : query?(_1) }.sort_by do |call|
        location = call.location.selector || call.location.expression
        [location.line, location.column]
      end
      calls.filter_map { query_of(path, _1, typing, parents, context) }
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def query?(node)
      %i[send csend].include?(node.type) && Registry::QUERIES.include?(node.children[1].to_s) && node.children.size > 2
    end

    # Steep keeps the typing of a call with a block on the block node, not on
    # its send child.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> untyped
    def call_holder(node, parents)
      parent = parents[node]
      parent && %i[block numblock itblock].include?(parent.type) && parent.children[0].equal?(node) ? parent : node
    end

    # @rbs path: Pathname
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs context: ^(untyped) -> untyped
    #: (Pathname, untyped, untyped, Hash[untyped, untyped], ^(untyped) -> untyped) -> Query?
    def query_of(path, node, typing, parents, context)
      receiver = typing.call_of(node: call_holder(node, parents)).receiver_type.to_s
      receiver = context.call(node)&.self_type&.to_s || receiver if receiver == "self"
      subject = node.children[0]
      selector = node.location.selector || node.location.expression
      Query.new(
        path: path.to_s, line: selector.line, column: selector.column, method: node.children[1].to_s,
        receiver: receiver, text: subject ? one_line(subject) : "self",
        origin: receiver == "untyped" ? origin_of(subject, typing, parents, context) : nil
      )
    rescue Steep::Typing::UnknownNodeError
      nil
    end

    # Where an untyped receiver's type is lost. A call on an untyped
    # receiver is untyped too, so a chain of them is followed back to where
    # it starts.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs context: ^(untyped) -> untyped
    #: (untyped, untyped, Hash[untyped, untyped], ^(untyped) -> untyped) -> Origin
    def origin_of(node, typing, parents, context)
      return Origin.new(kind: "self", name: "self", owner: nil, declared: nil, calls: []) unless node

      while (inner = receiver_node(node)) && untyped?(inner, typing)
        node = inner
      end
      case node.type
      when :ivar then instance_variable_origin(node, parents, context)
      when :lvar then block_origin(node, parents, typing) || local_origin(node, parents, context)
      when :send, :csend, :block, :numblock
        call = %i[block numblock].include?(node.type) ? node.children[0] : node
        Origin.new(kind: "call", name: call.children[1].to_s, owner: called_method(call, typing), declared: nil, calls: [])
      when :const then Origin.new(kind: "constant", name: one_line(node), owner: nil, declared: nil, calls: [])
      when :self then Origin.new(kind: "self", name: "self", owner: nil, declared: nil, calls: [])
      else Origin.new(kind: "expression", name: one_line(node), owner: nil, declared: nil, calls: [])
      end
    end

    # An instance variable has no declared type when Steep's environment
    # there holds none for it: what Steep itself reads it from.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs context: ^(untyped) -> untyped
    #: (untyped, Hash[untyped, untyped], ^(untyped) -> untyped) -> Origin
    def instance_variable_origin(node, parents, context)
      name = node.children[0]
      found = context.call(node)
      declared = found && !found.type_env[name] ? [] : nil #: Array[String]?
      Origin.new(kind: "instance_variable", name: name.to_s, owner: found&.self_type&.to_s, declared: declared,
                 calls: instance_variable_calls(node, parents))
    end

    # A local variable is a parameter of its method when the method's
    # parameters name it, no block between them names it, and nothing in
    # the method assigns it: its value is then the one the method was
    # called with, of the type the method's signature gives it.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs context: ^(untyped) -> untyped
    #: (untyped, Hash[untyped, untyped], ^(untyped) -> untyped) -> Origin
    def local_origin(node, parents, context)
      name = node.children[0]
      calls = local_calls(node, parents)
      return Origin.new(kind: "local_variable", name: name.to_s, owner: nil, declared: nil, calls: calls) unless parameter?(node, parents)

      found = context.call(node)
      method = found&.method_context
      owner = method && method_name(found.self_type, method.name)
      declared =
        if method.nil? then nil
        elsif method.method then method.method.defs.filter_map { _1.member.location&.buffer&.name&.to_s }
        elsif method.method_type.nil? then []
        end #: Array[String]?
      Origin.new(kind: "parameter", name: name.to_s, owner: owner, declared: declared, calls: calls)
    end

    # A parameter of a block holds what the method the block is passed to
    # yields, so its type is lost there: on the receiver, when the call's
    # receiver is untyped and the checker knows no method, or in the
    # method's own signature, which gives the block untyped. nil for any
    # other local, and for a block parameter that the block assigns.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs typing: untyped
    #: (untyped, Hash[untyped, untyped], untyped) -> Origin?
    def block_origin(node, parents, typing)
      block = binding_block(node, parents) or return
      call = block.children[0]
      calls = local_calls(node, parents)
      name = node.children[0].to_s
      if (receiver = receiver_node(call)) && untyped?(receiver, typing)
        return Origin.new(kind: "untyped_receiver_block_parameter", name: name, owner: call.children[1].to_s, declared: nil, calls: calls)
      end

      # Steep keeps the call of a send with a block on the block node.
      owner = called_method(block, typing) || called_method(call, typing) or return

      Origin.new(kind: "block_parameter", name: name, owner: owner, declared: nil, calls: calls)
    end

    # The block whose parameters bind a local variable, when that is where
    # its value comes from: the block does not assign it.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> untyped
    def binding_block(node, parents)
      name = node.children[0]
      child = node
      scope = parents[node]
      until scope.nil? || LOCAL_SCOPES.include?(scope.type)
        if scope.type == :block && !scope.children[0].equal?(child) && parameter_names(scope.children[1]).include?(name)
          return assigns?(scope.children[2], name) ? nil : scope
        end
        child = scope
        scope = parents[scope]
      end
      nil
    end

    # What the code around a local variable calls on it, within the method

    # or the class or module body it lives in; a block shares the variables
    # of the scope around it. A variable bound there more than once, as a
    # reassigned parameter is, can hold two values, so it gets none.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> Array[String]
    def local_calls(node, parents)
      name = node.children[0]
      scope = node
      while (outer = parents[scope])
        scope = outer
        break if LOCAL_SCOPES.include?(scope.type)
      end
      nodes = within(scope)
      bound = nodes.count { BINDINGS.include?(_1.type) && _1.children[0] == name }
      bound > 1 ? [] : calls_on(nodes, :lvar, name)
    end

    # What the instance methods of a class or module, in this file, call on
    # one of its instance variables. One that two places assign can hold
    # two values, so it gets none, and so does one read outside an instance
    # method, which may be the class's own.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> Array[String]
    def instance_variable_calls(node, parents)
      name = node.children[0]
      method = parents[node]
      method = parents[method] until method.nil? || LOCAL_SCOPES.include?(method.type) || instance_method?(method)
      owner = method && instance_method?(method) ? parents[method] : nil #: untyped
      owner = parents[owner] until owner.nil? || LOCAL_SCOPES.include?(owner.type)
      return [] unless owner && %i[class module].include?(owner.type)

      nodes = within(owner).select { instance_method?(_1) }.flat_map { within(_1) }
      nodes.count { _1.type == :ivasgn && _1.children[0] == name } > 1 ? [] : calls_on(nodes, :ivar, name)
    end

    # Whether the node runs as an instance method: a def, or the block of
    # a test, setup, or teardown in a class body, which Rails runs on the
    # test, where setup is the usual place to assign what a test reads.
    # @rbs node: untyped
    #: (untyped) -> bool
    def instance_method?(node)
      return true if node.type == :def
      return false unless node.type == :block

      call = node.children[0]
      call.type == :send && call.children[0].nil? && Signatures::TEST_BLOCKS.key?(call.children[1].to_s)
    end

    # Every node of a scope, in the order written. A method, class, or
    # module inside it is listed and not entered: it has a scope of its own.
    # @rbs scope: untyped
    #: (untyped) -> Array[untyped]
    def within(scope)
      scope.children.flat_map do |child|
        next [] unless child.is_a?(::Parser::AST::Node)

        LOCAL_SCOPES.include?(child.type) ? [child] : [child, *within(child)]
      end
    end

    # The names of the methods called on the variable, each once.
    # @rbs nodes: Array[untyped]
    # @rbs type: Symbol
    # @rbs name: Symbol
    #: (Array[untyped], Symbol, Symbol) -> Array[String]
    def calls_on(nodes, type, name)
      found = nodes.filter_map do |node|
        next unless %i[send csend].include?(node.type)

        receiver = node.children[0]
        node.children[1].to_s if receiver.is_a?(::Parser::AST::Node) && receiver.type == type && receiver.children[0] == name
      end
      found.uniq
    end

    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> bool
    def parameter?(node, parents)
      name = node.children[0]
      child = node
      scope = parents[node]
      until scope.nil?
        case scope.type
        when :block
          # A block's parameters cover its body, not the call it is passed to.
          return false if !scope.children[0].equal?(child) && parameter_names(scope.children[1]).include?(name)
        when :numblock
          return false if !scope.children[0].equal?(child) && name.to_s.match?(/\A_[1-9]\z/)
        when :def, :defs
          arguments = scope.type == :def ? scope.children[1] : scope.children[2]
          return parameter_names(arguments).include?(name) && !assigns?(scope, name)
        when :class, :module, :sclass
          return false
        end
        child = scope
        scope = parents[scope]
      end
      false
    end

    # @rbs node: untyped
    #: (untyped) -> Array[Symbol]
    def parameter_names(node)
      return [] unless node.is_a?(::Parser::AST::Node)

      own = PARAMETERS.include?(node.type) && node.children[0].is_a?(Symbol) ? [node.children[0]] : [] #: Array[Symbol]
      own + node.children.flat_map { parameter_names(_1) }
    end

    # @rbs node: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def assigns?(node, name)
      return false unless node.is_a?(::Parser::AST::Node)
      return true if node.type == :lvasgn && node.children[0] == name

      node.children.any? { assigns?(_1, name) }
    end

    # The method Steep called, as it spells it, when it found one and the
    # arguments fit; nil otherwise.
    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> String?
    def called_method(node, typing)
      call = typing.call_of(node: node)
      return nil unless call.is_a?(Steep::TypeInference::MethodCall::Typed)

      names = call.method_decls.map { _1.method_name.to_s }.uniq
      names.size == 1 ? names.first : nil
    rescue Steep::Typing::UnknownNodeError
      nil
    end

    # @rbs self_type: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> String?
    def method_name(self_type, name)
      case self_type
      when Steep::AST::Types::Name::Singleton then "#{self_type.name}.#{name}"
      when Steep::AST::Types::Name::Instance then "#{self_type.name}##{name}"
      end
    end

    # The receiver a call or a block's call is sent to, nil for anything
    # else and for a call to self.
    # @rbs node: untyped
    #: (untyped) -> untyped
    def receiver_node(node)
      case node.type
      when :send, :csend then node.children[0]
      when :block, :numblock then receiver_node(node.children[0])
      end
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def untyped?(node, typing)
      typing.type_of(node: node).to_s == "untyped"
    rescue Steep::Typing::UnknownNodeError
      false
    end

    # A compound assignment keeps the value on its parent. A target in
    # a parallel assignment has no value of its own in the syntax tree.
    #: (untyped, untyped) -> untyped
    def written_value(node, parent)
      return node if node.type == :op_asgn
      return node.children[1] if node.children[1]
      return unless parent && %i[or_asgn and_asgn].include?(parent.type)

      parent.children[1]
    end

    # Follow only inputs the checker marked untyped. The two checkers
    # store their evidence in different places: on the expression or on
    # the call that reads it. A missing answer proves nothing.
    # @rbs node: untyped
    # @rbs &unknown: (untyped, untyped, Integer?) -> bool
    #: (untyped) { (untyped, untyped, Integer?) -> bool } -> String?
    def unknown_write_input(node, &unknown)
      return unless node.is_a?(::Parser::AST::Node)

      loop do
        case node.type
        when :begin, :kwbegin
          node = node.children.last or return
        when :block, :numblock
          node = node.children.first
        when :send, :csend
          receiver, _, *arguments = node.children
          if receiver && unknown.call(receiver, node, nil)
            node = receiver
            next
          end
          index = arguments.each_index.find { unknown.call(arguments[_1], node, _1) }
          return one_line(node) unless index

          node = arguments[index]
        when :if, :and, :or
          parts = node.type == :if ? node.children.drop(1) : node.children
          part = parts.find { _1 && unknown.call(_1, nil, nil) }
          return one_line(node) unless part

          node = part
        else
          return one_line(node)
        end
      end
    end

    # Follow only positions that can supply the result. A condition or an
    # earlier statement can be untyped without making the result untyped.
    # Both checkers report the type of a call and of its receiver.
    # @rbs node: untyped
    # @rbs evidence: ^(untyped) -> [bool, bool]
    #: (untyped, ^(untyped) -> [bool, bool]) -> String?
    def unknown_input(node, evidence)
      return nil unless node.is_a?(::Parser::AST::Node)

      case node.type
      when :begin, :kwbegin, :when, :in_pattern, :resbody, :ivasgn, :lvasgn
        unknown_input(node.children.last, evidence)
      when :ensure
        unknown_input(node.children.first, evidence)
      when :if, :case, :case_match
        node.children.drop(1).each do |arm|
          input = unknown_input(arm, evidence)
          return input if input
        end
        nil
      when :and, :or, :rescue
        node.children.each do |part|
          input = unknown_input(part, evidence)
          return input if input
        end
        nil
      when :send, :csend, :block, :numblock, :itblock
        call = %i[send csend].include?(node.type) ? node : node.children.first
        return nil unless %i[send csend].include?(call.type)

        result, receiver = evidence.call(node)
        return nil unless result

        source = call.children.first
        if source && receiver
          unknown_input(source, evidence) || "receiver `#{one_line(source)}` on line #{source.location.line}"
        else
          # A method that gives back its block's value, as transaction and
          # tap's kin do, is untyped when the block's value is, so the
          # input that made the block's value untyped is the one to name.
          # Naming the call would blame a library method that has a type.
          block_input = node.type == :send || node.type == :csend ? nil : unknown_input(node.children.last, evidence)
          block_input || "result of `#{PickedValues::ELEMENTS.key(call.children[1].to_s) || RequestConversions.named(call.children[1].to_s) || call.children[1]}` on line #{call.location.line}"
        end
      end
    end

    # The source of the expression a method body ends with, on one line, or
    # nil when the body is empty.
    # @rbs node: untyped
    #: (untyped) -> String?
    def body_text_of(node)
      return nil unless node.is_a?(::Parser::AST::Node)

      whole = node
      node = node.children.last while node.is_a?(::Parser::AST::Node) && node.type == :begin && !node.children.empty?
      # Only a whole memo expression may justify a result in Results.
      return one_line(whole) if node&.type == :or_asgn && !whole.equal?(node)

      node.is_a?(::Parser::AST::Node) && node.location&.expression ? one_line(node) : nil
    end

    # Whether the value the body ends with, or a value it returns, is a
    # hash the code builds with its keys written out (built_hash?).
    # @rbs node: untyped
    #: (untyped) -> bool
    def ends_built?(node)
      return false unless node.is_a?(::Parser::AST::Node)

      built_hash?(node) || returned_values(node).any? { built_hash?(_1) }
    end

    # The values of the returns of a body, not of a def or lambda inside it.
    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def returned_values(node)
      return [] unless node.is_a?(::Parser::AST::Node)
      return [] if LOCAL_SCOPES.include?(node.type) || lambda_block?(node)
      return [node.children[0]] if node.type == :return

      node.children.flat_map { returned_values(_1) }
    end

    # Whether a value is a hash literal, a merge or merge! onto a value, or
    # a value that ends with one of those (the last expression of a begin,
    # either branch of an if, the value of ||=). The checker widens the
    # keys of such a hash to Symbol, and Results then leaves it untyped.
    # @rbs node: untyped
    #: (untyped) -> bool
    def built_hash?(node)
      return false unless node.is_a?(::Parser::AST::Node)

      case node.type
      when :hash then true
      when :send, :csend then %i[merge merge!].include?(node.children[1])
      when :begin, :kwbegin then built_hash?(node.children.last)
      when :if then built_hash?(node.children[1]) || built_hash?(node.children[2])
      when :or_asgn, :and_asgn then built_hash?(node.children[1])
      else false
      end
    end

    # The source of a node on one line: a chain broken over lines joins up
    # again at its dots.
    # @rbs node: untyped
    #: (untyped) -> String
    def one_line(node) = RequestConversions.unwritten(PickedValues.unwritten(WrappedLists.unwritten(node.location.expression.source))).gsub(/\s*\n\s*(?=[.&])/, "").gsub(/\s*\n\s*/, " ")

    #: () -> Hash[Pathname, Array[untyped]]
    def load
      changes = {} #: Hash[Pathname, Array[untyped]]
      # A check pattern can name a script without a Ruby extension.
      # Let Steep find those files so its ignores still apply.
      (Dir.glob("**/*.{rb,rbs}", base: @root) | checked_files).each do |file|
        path = Pathname(file)
        next unless @steep.targets.any? { _1.possible_source_file?(path) || _1.possible_signature_file?(path) }

        changes[path] = [Steep::Services::ContentChange.string(source(file))]
      end
      @templates.each_key do |file|
        path = Pathname(file)
        next unless @steep.targets.any? { _1.possible_source_file?(path) }

        changes[path] = [Steep::Services::ContentChange.string(source(file))]
      end
      service.update(changes: changes)
      @loaded = true
      @alias_builder = nil
      @checked.clear
      changes
    end

    # Loads the project once and checks each selected Ruby file that has not
    # been checked since the last load, so results and assignments share one
    # pass with diagnostics or with each other.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Array[Pathname]
    def checked_sources(paths)
      load unless @loaded
      service.source_files.keys.sort.select do |path|
        next false unless paths.empty? || paths.include?(path.to_s)
        # A template's method is no method of the app.
        next false if @templates.key?(path.to_s)

        unless @checked.include?(path)
          target = @steep.target_for_source_path(path) or next false
          typecheck(path, target)
        end
        true
      end
    end

    # The templates that the checker read, each checked once a load.
    #: () -> Array[Pathname]
    def template_sources
      load unless @loaded
      @templates.keys.filter_map do |name|
        path = Pathname(name)
        target = @steep.target_for_source_path(path)
        next unless target && service.source_files.key?(path)

        typecheck(path, target) unless @checked.include?(path)
        path unless @failed.key?(name)
      end
    end

    # @rbs path: Pathname
    #: (Pathname) -> Array[Results::Result]
    def source_results(path)
      file = checked_file(path)
      typing = file.typing
      root = file.node
      return [] unless typing && root

      parents = parents_of(root)
      entries = [] #: Array[[Integer, Results::Result]]
      typing.source_index.method_index.each do |method_name, entry|
        entry.definitions.each do |node|
          body_node = node.type == :def ? node.children[2] : node.children[3]
          singleton = method_name.is_a?(Steep::SingletonMethodName) || node.type == :defs || in_sclass?(node, parents)
          entries << [
            node.location.expression.begin_pos,
            body_result(path.to_s, node.location.line, method_name.type_name.to_s, method_name.method_name.to_s, singleton, body_node, typing, parents)
          ]
        end
      end
      entries.sort_by(&:first).map(&:last)
    end

    # What the checker gave a body: the value it ends with, untyped where
    # part of it is unknown, with the input that made it so, and the values
    # it returns.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs owner: String?
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs body_node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (String, Integer, String?, String, bool, untyped, untyped, Hash[untyped, untyped]) -> Results::Result
    def body_result(path, line, owner, name, singleton, body_node, typing, parents)
      body = body_node ? body_type(body_node, typing, parents) : "nil"
      body = "untyped" if partial_result?(body_node, parents, ->(n, bottom) { bottom ? type_of(n, typing) == "bot" && !raising?(n, typing) : partial_call?(n, typing) || held_write?(n, typing) }, ->(n) { untyped_value?(n, typing) })
      input = if body == "untyped"
                unknown_input(body_node, ->(part) {
                  call = %i[send csend].include?(part.type) ? part : part.children.first
                  [untyped_value?(part, typing), !!call.children.first && untyped_value?(call.children.first, typing)]
                })
              end
      Results::Result.new(
        path: path, line: line, owner: owner, name: name, singleton: singleton, body: body,
        body_text: body_text_of(body_node), input: input,
        returns: return_types_of(body_node, typing, parents),
        built: ends_built?(body_node)
      )
    end

    # Whether a node is a `||=` or a `&&=` whose local may hold a list
    # (Reassigned.single?).
    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def held_write?(node, typing)
      return false unless %i[or_asgn and_asgn].include?(node.type)

      !Reassigned.single?(type_of(node.children.first, typing).to_s)
    end

    # The methods whose bot says the call never returns: Kernel#raise and
    # its alias fail raise in every case, so nothing after one runs and it
    # gives no value. So does a method of a library whose body, which a
    # shipped contract holds, ends in raise (Raises::LIBRARY). Other bot
    # calls, such as loop, can end and give one.
    RAISING = (%w[::Kernel#raise ::Kernel#fail] + Raises::LIBRARY.map { "::#{_1}" }).freeze #: Array[String]

    # The kinds of call Steep's typing records, as Parameters names them.
    CALL_KINDS = {
      "Steep::TypeInference::MethodCall::Typed" => "typed",
      "Steep::TypeInference::MethodCall::Untyped" => "untyped",
      "Steep::TypeInference::MethodCall::NoMethodError" => "no_method",
      "Steep::TypeInference::MethodCall::Error" => "error"
    }.freeze #: Hash[String, String]

    # One call as the calls JSON writes it. Steep keeps a call with a
    # block on the block node, and its place spans the block.
    # @rbs node: untyped
    # @rbs call: untyped
    #: (untyped, untyped) -> Hash[String, untyped]
    def call_entry(node, call)
      kind = call.class.name.to_s == "Steep::TypeInference::MethodCall::Special" ? "typed" : CALL_KINDS.fetch(call.class.name.to_s, "unknown")
      range = node.location.expression
      entry = {
        "method_name" => call.method_name.to_s, "node" => node.type.to_s,
        "start" => { "line" => range.line, "column" => range.column }, "end" => { "line" => range.last_line, "column" => range.last_column },
        "kind" => kind, "receiver_type" => call.receiver_type.to_s, "return_type" => call.return_type.to_s
      } #: Hash[String, untyped]
      entry["method_decls"] = call.method_decls.map { _1.method_name.to_s }.uniq if kind == "typed"
      entry
    end

    # @rbs path: Pathname
    #: (Pathname) -> Array[Parameters::Call]
    def source_calls(path)
      file = checked_file(path)
      typing = file.typing
      root = file.node
      return [] unless typing && root

      parents = parents_of(root)
      calls = [root, *parents.keys].select { %i[send csend].include?(_1.type) }
                           .sort_by { [_1.location.expression.begin_pos, _1.location.expression.end_pos] }
                           .map { call_site(path.to_s, _1, typing, parents) }
      choices = Set.new #: Set[[Integer, String]]
      [root, *parents.keys].each do |node|
        next unless %i[send csend].include?(node.type)
        next unless node.children.drop(2).any? { untyped_argument?(_1, typing) }
        # The checker records a call with a block on the block.
        holder = call_holder(node, parents)
        next unless overload_by_untyped?(node, typing, block: !holder.equal?(node), holder: holder)

        choices << [node.location.line, node.children[1].to_s]
      end
      hold_loop_arguments(calls, root, parents, choices)
    end

    # A loop can lose the value of break before a private call sees it.
    # An overload selected by an unknown input is also unsafe when
    # the result goes into another call, including through a local.
    # On a shared line, pool risks for the same selector and slot.
    # @rbs calls: Array[Parameters::Call]
    # @rbs root: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Array[Parameters::Call], untyped, Hash[untyped, untyped], Set[[Integer, String]]) -> Array[Parameters::Call]
    def hold_loop_arguments(calls, root, parents, choices)
      nodes = [root, *parents.keys]
      # The contextual type of **{key: x} can already contain the
      # selected overload's literal even when x is unknown. Only trust
      # a closed packet whose entries are independently literal.
      nodes.each do |part|
        next unless part.type == :kwsplat

        next if literal_keyword_packet?(part.children.first)

        args = parents[part]
        next unless args&.type == :kwargs

        send_node = parents[args]
        next unless send_node && %i[send csend].include?(send_node.type)

        choices << [send_node.location.line, send_node.children[1].to_s]
      end
      return calls if choices.empty? && nodes.none? { %i[while until while_post until_post for break].include?(_1.type) }

      held = Set.new #: Set[[Integer, String, Integer | String]]
      nodes.each do |node|
        next unless %i[send csend].include?(node.type)
        node.children.drop(2).each_with_index do |arg, index|
          next unless arg

          line = node.location.line
          name = node.children[1].to_s
          if arg.type == :kwargs
            # A key takes its own value alone. What a hash splat holds may
            # stand under any key.
            arg.children.each do |pair|
              own = pair.type == :pair && %i[sym str].include?(pair.children.first.type) ? pair.children.first.children.first.to_s : -1 #: Integer | String
              held << [line, name, own] if loop_source?(own == -1 ? pair : pair.children.last, parents, choices)
            end
          elsif loop_source?(arg, parents, choices)
            held << [line, name, index]
          end
        end
      end
      calls.map do |call|
        args = call.arguments.each_with_index.map do |pair, index|
          held.include?([call.line, call.name, index]) ? [pair.first, "untyped"] : pair
        end #: Array[[String, String]]
        whole = held.include?([call.line, call.name, -1])
        keys = call.keywords.to_h { |key, type| [key, whole || held.include?([call.line, call.name, key]) ? "untyped" : type] }
        call.with(arguments: args, keywords: keys)
      end
    end

    # The call as Parameters reads it. Steep records a call with a block on
    # the block, and a call it could not read as unknown.
    # @rbs path: String
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (String, untyped, untyped, Hash[untyped, untyped]) -> Parameters::Call
    def call_site(path, node, typing, parents)
      holder = call_holder(node, parents)
      call = begin
        typing.call_of(node: holder)
      rescue Steep::Typing::UnknownNodeError
        nil
      end
      kind = CALL_KINDS.fetch(call.class.name.to_s, "unknown")
      # Such a call reached its method, so what may stand in the method's
      # place counts for it as for a call the checker took.
      kind = "typed" if kind == "error" && nil_refused?(holder, call, typing)
      reached = kind == "typed" ? Parameters.answered(call.method_decls.map { _1.method_name.to_s }.uniq.sort, node.children[1].to_s, call.receiver_type.to_s) : [] #: Array[String]
      receiver = node.children[0]
      arguments = [] #: Array[[String, String]]
      keywords = {} #: Hash[String, String]
      spread = nil #: String?
      node.children.drop(2).each do |argument|
        case argument.type
        when :kwargs
          argument.children.each do |pair|
            if pair.type == :pair && pair.children[0].type == :sym
              value = pair.children[1]
              keywords[pair.children[0].children[0].to_s] = read_from_lossy_hash?(value, typing, parents) ? "untyped" : type_of(value, typing)
            else
              spread ||= "a keyword splat"
            end
          end
        when :block_pass then nil
        when :splat then spread ||= "a splat"
        when :forwarded_args, :forwarded_restarg, :forwarded_kwrestarg then spread ||= "forwarded arguments"
        else
          type = read_from_lossy_hash?(argument, typing, parents) ? "untyped" : type_of(argument, typing)
          arguments << [argument.type.to_s, type]
        end
      end
      Parameters::Call.new(
        path: path, line: node.location.line, name: node.children[1].to_s, kind: kind,
        receiver: receiver&.type&.to_s, receiver_type: receiver && call.respond_to?(:receiver_type) ? call.receiver_type.to_s : nil,
        reached: reached, arguments: arguments, keywords: keywords, spread: spread, placed: nil,
        gives: %w[typed untyped].include?(kind) && !overload_by_untyped?(holder, typing) && call.respond_to?(:return_type) ? call.return_type.to_s : nil,
        beside: nil
      )
    end

    # Whether a def sits directly inside a `class << self` scope. Steep's
    # source index records those defs as InstanceMethodName, so the scope
    # settles singleton.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> bool
    def in_sclass?(node, parents)
      parent = parents[node]
      until parent.nil?
        return parent.type == :sclass if LOCAL_SCOPES.include?(parent.type)

        parent = parents[parent]
      end
      false
    end

    # The type of each return value that returns from the def whose body is
    # node, in source order. A plain block returns from the enclosing def; a
    # lambda or a nested def returns from itself.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> Array[String]
    def return_types_of(node, typing, parents)
      return [] unless node.is_a?(::Parser::AST::Node)

      found = [] #: Array[String]
      collect_returns(node, typing, found, parents)
      found
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs found: Array[String]
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Array[String], Hash[untyped, untyped]) -> void
    def collect_returns(node, typing, found, parents)
      return unless node.is_a?(::Parser::AST::Node)
      return if LOCAL_SCOPES.include?(node.type) || lambda_block?(node)

      if node.type == :return
        found << return_value_type(node, typing, parents)
        return
      end

      node.children.each { collect_returns(_1, typing, found, parents) }
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def lambda_block?(node)
      return false unless %i[block numblock itblock].include?(node.type)

      call = node.children[0]
      call.is_a?(::Parser::AST::Node) && (call.type == :lambda || (call.type == :send && call.children[0].nil? && call.children[1] == :lambda))
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> String
    def return_value_type(node, typing, parents)
      case node.children.size
      when 0 then "nil"
      when 1 then value_type(node.children[0], typing, parents)
      else
        # `return a, b` returns one array: untyped when any of its values is.
        values = node.children.map { value_type(_1, typing, parents) }
        values.include?("untyped") ? "untyped" : "[#{values.join(", ")}]"
      end
    end

    # @rbs path: Pathname
    #: (Pathname) -> Array[Results::Assignment]
    def source_assignments(path)
      file = checked_file(path)
      typing = file.typing
      root = file.node
      return [] unless typing && root

      const_owners = {} #: Hash[untyped, String]
      const_owners.compare_by_identity
      typing.source_index.constant_index.each do |name, entry|
        entry.definitions.each { const_owners[_1] = name.to_s }
      end

      def_owners = {} #: Hash[untyped, String]
      def_owners.compare_by_identity
      typing.source_index.method_index.each do |method_name, entry|
        entry.definitions.each { def_owners[_1] = method_name.type_name.to_s }
      end

      found = [] #: Array[Results::Assignment]
      collect_assignments(path.to_s, root, typing, parents_of(root), const_owners, def_owners, nil, nil, false, found)
      found
    end

    # @rbs path: String
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs const_owners: Hash[untyped, String]
    # @rbs def_owners: Hash[untyped, String]
    # @rbs owner: String?
    # @rbs within: String?
    # @rbs singleton: bool
    # @rbs found: Array[Results::Assignment]
    #: (String, untyped, untyped, Hash[untyped, untyped], Hash[untyped, String], Hash[untyped, String], String?, String?, bool, Array[Results::Assignment]) -> void
    def collect_assignments(path, node, typing, parents, const_owners, def_owners, owner, within, singleton, found)
      return unless node.is_a?(::Parser::AST::Node)

      case node.type
      when :class
        collect_assignments(path, node.children[2], typing, parents, const_owners, def_owners, const_owners[node.children[0]], nil, false, found)
      when :module
        collect_assignments(path, node.children[1], typing, parents, const_owners, def_owners, const_owners[node.children[0]], nil, false, found)
      when :sclass
        sclass_owner = node.children[0].is_a?(::Parser::AST::Node) && node.children[0].type == :self ? owner : nil
        collect_assignments(path, node.children[1], typing, parents, const_owners, def_owners, sclass_owner, nil, true, found)
      when :def
        method_owner = def_owners[node] || owner
        name = node.children[0].to_s
        collect_assignments(path, node.children[1], typing, parents, const_owners, def_owners, method_owner, name, singleton, found)
        collect_assignments(path, node.children[2], typing, parents, const_owners, def_owners, method_owner, name, singleton, found)
      when :defs
        receiver = node.children[0]
        method_owner = def_owners[node] || (receiver.is_a?(::Parser::AST::Node) && receiver.type == :self ? owner : nil)
        name = node.children[1].to_s
        collect_assignments(path, node.children[2], typing, parents, const_owners, def_owners, method_owner, name, true, found)
        collect_assignments(path, node.children[3], typing, parents, const_owners, def_owners, method_owner, name, true, found)
      when :op_asgn
        lhs = node.children[0]
        if lhs.is_a?(::Parser::AST::Node) && lhs.type == :ivasgn
          # Steep attaches the written type of `@x += v` to the op_asgn node,
          # not to its lhs ivasgn node.
          record_assignment(path, node, lhs.children[0].to_s, typing, parents, owner, within, singleton, found)
          collect_assignments(path, node.children[2], typing, parents, const_owners, def_owners, owner, within, singleton, found)
        else
          node.children.each { collect_assignments(path, _1, typing, parents, const_owners, def_owners, owner, within, singleton, found) }
        end
      when :or_asgn, :and_asgn
        lhs = node.children[0]
        if lhs.is_a?(::Parser::AST::Node) && lhs.type == :ivasgn
          record_assignment(path, lhs, lhs.children[0].to_s, typing, parents, owner, within, singleton, found, built: built_hash?(node.children[1]))
          collect_assignments(path, node.children[1], typing, parents, const_owners, def_owners, owner, within, singleton, found)
        else
          node.children.each { collect_assignments(path, _1, typing, parents, const_owners, def_owners, owner, within, singleton, found) }
        end
      when :ivasgn
        record_assignment(path, node, node.children[0].to_s, typing, parents, owner, within, singleton, found)
        collect_assignments(path, node.children[1], typing, parents, const_owners, def_owners, owner, within, singleton, found)
      else
        node.children.each { collect_assignments(path, _1, typing, parents, const_owners, def_owners, owner, within, singleton, found) }
      end
    end

    # @rbs path: String
    # @rbs node: untyped
    # @rbs name: String
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs owner: String?
    # @rbs within: String?
    # @rbs singleton: bool
    # @rbs found: Array[Results::Assignment]
    # @rbs built: bool
    #: (String, untyped, String, untyped, Hash[untyped, untyped], String?, String?, bool, Array[Results::Assignment], ?built: bool) -> void
    def record_assignment(path, node, name, typing, parents, owner, within, singleton, found, built: built_hash?(node.children[1]))
      value = node.type == :ivasgn ? written_value(node, parents[node]) : node.children[1]
      type = overload_by_untyped?(node, typing) || untyped_part?(value, typing, parents) ? "untyped" : typing.type_of(node: node).to_s
      type = "untyped" if node.type == :ivasgn && loop_source?(value, parents)
      if node.type == :ivasgn && !node.children[1] && value
        type = "untyped" if overload_by_untyped?(value, typing) || partial_exit?(value, ->(n) { partial_call?(n, typing) })
      end
      # Outside a def, self is the class or module itself.
      input = nil #: String?
      if type == "untyped"
        rhs = written_value(node, parents[node])
        input = unknown_write_input(rhs) { |part, _, _| untyped?(part, typing) }
      end
      found << Results::Assignment.new(path: path, line: node.location.line, owner: owner, name: name, type: type, within: within, singleton: within.nil? || singleton, built: built, input: input)
    rescue Steep::Typing::UnknownNodeError
      nil
    end

    # @rbs path: Pathname
    #: (Pathname) -> Array[Reassigned::LocalWrite]
    def source_local_writes(path)
      file = checked_file(path)
      typing = file.typing
      root = file.node
      return [] unless typing && root

      parents = parents_of(root)
      found = [] #: Array[Reassigned::LocalWrite]
      queue = [root] #: Array[untyped]
      while (node = queue.pop)
        next unless node.is_a?(::Parser::AST::Node)

        queue.concat(node.children.grep(::Parser::AST::Node))
        # Steep attaches the written type of `x += v` to the op_asgn node,
        # as with an instance variable. A target of a multiple assignment
        # gives no entry, and the local stays as Reassigned left it. Nor does
        # `x ||= v` where Steep types it as `x = v` (SteepJoins).
        name, value = case node.type
                      when :lvasgn then [node.children[0], node.children[1]]
                      when :op_asgn
                        target = node.children[0]
                        [target.children[0], node.children[2]] if target.is_a?(::Parser::AST::Node) && target.type == :lvasgn
                      when :or_asgn, :and_asgn
                        target = node.children[0]
                        [target.children[0], node.children[1]] if @exact_joins && target.type == :lvasgn
                      end
        next unless name && value

        begin
          given = typing.type_of(node: %i[or_asgn and_asgn].include?(node.type) ? node.children[0] : node).to_s
          type = overload_by_untyped?(node, typing) || untyped_part?(value, typing, parents) ? "untyped" : given
        rescue Steep::Typing::UnknownNodeError
          next
        end
        place = node.location.expression
        found << Reassigned::LocalWrite.new(path: path.to_s, line: place.line, column: place.column, name: name.to_s, type: type, loose: type != given)
      end
      found
    end

    # @rbs path: Pathname
    #: (Pathname) -> Array[[Diagnostic, (Call | Read)?]]
    def signature_diagnostics(path)
      found = [] #: Array[[Diagnostic, (Call | Read)?]]
      @steep.targets.each do |target|
        next unless target.possible_signature_file?(path)

        service.validate_signature(path: path, target: target)
        diagnostics = service.signature_validation_diagnostics.fetch(target.name)[path] or next
        diagnostics.each do |diagnostic|
          next if Project.written_deprecation?(path.to_s, diagnostic.diagnostic_code)

          location = diagnostic.location
          found << [build(path, location.start_line, location.start_column, "error", diagnostic), nil]
        end
      end
      found
    end

    # @rbs path: Pathname
    # @rbs untyped: bool
    # @rbs every: bool
    # @rbs hints: bool
    #: (Pathname, untyped: bool, every: bool, ?hints: bool) -> Array[[Diagnostic, (Call | Read)?]]
    def source_diagnostics(path, untyped:, every:, hints: false)
      target = @steep.target_for_source_path(path) or return []
      diagnostics = typecheck(path, target) || []
      file = checked_file(path)
      typing = file.typing
      return [[not_checked_file(path, diagnostics), nil]] unless typing
    
      parents = parents_of(file.node)
      formatter = Steep::Diagnostic::LSPFormatter.new(target.code_diagnostics_config)
      others = other_overloads(path, target, file, parents) unless every
      found = diagnostics.filter_map do |diagnostic|
        line, column = start_of(diagnostic.location)
        next [not_checked(path, line, column, "Steep stopped on this code, so it is not checked: #{diagnostic.header_line}"), nil] if diagnostic.diagnostic_code == UNEXPECTED
    
        severity = SEVERITIES[formatter.severity_for(diagnostic)] || ("hint" if hints || missed_nil?(diagnostic.diagnostic_code, diagnostic.header_line)) or next
        next if others&.explains?(diagnostic)

        self_type = ->(node) { context_at(path, target, file.content, node)&.self_type&.to_s } #: ^(untyped) -> String?
        row = build(path, line, column, severity, diagnostic)
        if row.id == NO_METHOD
          row = row.with(nil_read: NilReads.key(diagnostic.node, diagnostic.type.to_s, parents))
        end
        [row, call_of(diagnostic, typing, parents, self_type) || read_of(diagnostic, typing)]
      end
      found.concat(untyped_calls(path, typing).map { [_1, nil] }) if untyped
      Project.by_place(found)
    end

    # @rbs code: String
    # @rbs message: String
    #: (String, String) -> bool
    def missed_nil?(code, message) = @missed_nils && MissedNils.hint?(code, message)

    # The rows of one file by line and column, so both checkers print the
    # same order; two at one place stay as the checker gave them.
    # @rbs found: Array[[Diagnostic, (Call | Read)?]]
    #: (Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def self.by_place(found) = found.each_with_index.sort_by { |(row, _), index| [row.line, row.column, index] }.map(&:first)
    
    # The diagnostics without the refusals of a Proc in the place of a block
    # (PassedBlocks), and of a nil that a test may pass (LentNils).
    # @rbs found: Array[[Diagnostic, (Call | Read)?]]
    #: (Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_procs(found)
      rows = found.map(&:first).select { _1.path.end_with?(".rb") }.group_by(&:path)
      gone = rows.flat_map do |path, some|
        PassedBlocks.procs(some) { source(path) } + LentNils.lent(some, @decided_types, -> { reached_at(path) }) { source(path) }
      end.to_set
      gone.empty? ? found : found.reject { |row, _| gone.include?(row) }
    end

    # The methods that the calls of a file reach, refused ones too, by the
    # line and the column where a call starts and its name (LentNils). The
    # name is "" for a call whose method the checker does not know.
    # @rbs path: String
    #: (String) -> Hash[[Integer, Integer, String], Array[String]]
    def reached_at(path)
      typing = checked_file(Pathname(path)).typing or return {}
      found = {} #: Hash[[Integer, Integer, String], Array[String]]
      typing.method_calls.each do |node, call|
        range = node.location&.expression or next
        names = call.respond_to?(:method_decls) ? call.method_decls.map { _1.method_name.to_s } : [] #: Array[String]
        (found[[range.line, range.column, call.method_name.to_s]] ||= []).concat(names.empty? ? [""] : names)
      end
      found
    end

    # @rbs path: Pathname
    # @rbs target: untyped
    # @rbs file: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (Pathname, untyped, untyped, Hash[untyped, untyped]) -> OtherOverloads?
    def other_overloads(path, target, file, parents)
      subtyping = service.signature_services.fetch(target.name).current_subtyping or return nil
      contexts = {} #: Hash[untyped, untyped]
      contexts.compare_by_identity
      OtherOverloads.new(file.typing, parents, subtyping, ->(node) { contexts[node] ||= context_at(path, target, file.content, node) })
    end

    # A file Steep has no typing for: it did not parse, or Steep raised on it
    # and checked none of it.
    # @rbs path: Pathname
    # @rbs diagnostics: Array[untyped]
    #: (Pathname, Array[untyped]) -> Diagnostic
    def not_checked_file(path, diagnostics)
      syntax = diagnostics.find { _1.diagnostic_code == SYNTAX }
      if syntax
        line, column = start_of(syntax.location)
        return not_checked(path, line, column, "Steep cannot parse this file, so none of it is checked: #{syntax.header_line}")
      end

      not_checked(path, 1, 0, "Steep stopped on this file, so none of it is checked")
    end

    # Checks the file, and keeps what Steep raised on it, if anything, and
    # what it typed: Steep itself keeps no typing of a file.
    # @rbs path: Pathname
    # @rbs target: untyped
    #: (Pathname, untyped) -> untyped
    def typecheck(path, target)
      errors = [] #: Array[Exception]
      file = SteepJoins.exact(@exact_joins, @untyped_answers) { SteepErrors.collect(errors) { service.typecheck_source(path: path, target: target) } }
      @checked[path] = file || service.source_files.fetch(path)
      if errors.empty?
        @failed.delete(path.to_s)
      else
        @failed[path.to_s] = Project.raised(errors.fetch(0))
      end
      file&.diagnostics
    end

    # The file as the last check read it, with its typing, or with its text
    # alone where none has.
    # @rbs path: Pathname
    #: (Pathname) -> untyped
    def checked_file(path) = @checked[path] || service.source_files.fetch(path)

    # What Steep raised and the method it raised in, as a clause.
    # @rbs error: Exception
    #: (Exception) -> String
    def self.raised(error)
      # A block's label says so in front of its method's name.
      where = error.backtrace_locations&.first&.label&.sub(/\A(?:block (?:\(\d+ levels\) )?in )+/, "")
      where ? "Steep raised #{error.class} in #{where}" : "Steep raised #{error.class}"
    end
    
    # @rbs path: Pathname
    # @rbs line: Integer
    # @rbs column: Integer
    # @rbs message: String
    #: (Pathname, Integer, Integer, String) -> Diagnostic
    def not_checked(path, line, column, message)
      Diagnostic.new(
        path: path.to_s, line: line, column: column, severity: "error", id: NOT_CHECKED, message: message,
        model: nil, kind: "not_checked", name: nil, suggestion: nil, nil_read: nil
      )
    end
    
    # Each call whose receiver Steep types as untyped, so it checks neither
    # the method nor its arguments. The message names the method, so the
    # shelf counts the calls of each method apart.
    # @rbs path: Pathname
    # @rbs typing: untyped
    #: (Pathname, untyped) -> Array[Diagnostic]
    def untyped_calls(path, typing)
      calls = typing.method_calls.each_value.grep(Steep::TypeInference::MethodCall::Untyped)
      # Parser nodes are equal by shape, so two calls written the same way are
      # two calls only by identity.
      calls = calls.uniq { _1.node.__id__ }
      calls.map do |call|
        node = %i[block numblock itblock].include?(call.node.type) ? call.node.children[0] : call.node
        at = node.location.respond_to?(:selector) && node.location.selector || node.location.expression
        Diagnostic.new(
          path: path.to_s, line: at.line, column: at.column, severity: "warning", id: UNTYPED_CALL,
          message: "Steep cannot check the call to `#{call.method_name}`: its receiver is untyped",
          model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil
        )
      end.sort_by { [_1.line, _1.column] }
    end

    # @rbs location: untyped
    #: (untyped) -> [Integer, Integer]
    def start_of(location)
      location.is_a?(RBS::Location) ? [location.start_line, location.start_column] : [location.first_line, location.column]
    end

    # @rbs path: Pathname
    # @rbs line: Integer
    # @rbs column: Integer
    # @rbs severity: String
    # @rbs diagnostic: untyped
    #: (Pathname, Integer, Integer, String, untyped) -> Diagnostic
    def build(path, line, column, severity, diagnostic)
      Diagnostic.new(
        path: path.to_s, line: line, column: column, severity: severity,
        id: diagnostic.diagnostic_code, message: diagnostic.header_line,
        model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil
      )
    end

    # The read a refused call sits on, when its receiver is a call with no
    # argument, which a reader is: in `title.strip`, the read of title.
    # @rbs diagnostic: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> Read?
    def read_of(diagnostic, typing)
      return nil unless diagnostic.diagnostic_code == NO_METHOD

      node = diagnostic.node
      return nil unless %i[send csend].include?(node.type)

      reader = node.children[0]
      return nil unless reader && reader.type == :send && reader.children.size == 2

      on = reader.children[0]
      receiver = on.nil? || on.type == :self ? nil : typing.type_of(node: on).to_s
      Read.new(reader: reader.children[1].to_s, receiver: receiver, value: diagnostic.type.to_s, method: diagnostic.method.to_s)
    rescue Steep::Typing::UnknownNodeError
      nil
    end

    # The registry call an argument diagnostic is about: the call itself,
    # or the call whose argument, keyword, or value the diagnostic names.
    # @rbs diagnostic: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs self_type: ^(untyped) -> String?
    #: (untyped, untyped, Hash[untyped, untyped], ^(untyped) -> String?) -> Call?
    def call_of(diagnostic, typing, parents, self_type)
      return nil unless ARGUMENT_DIAGNOSTICS.include?(diagnostic.diagnostic_code)

      node = diagnostic.node
      until node.nil? || call?(node)
        parent = parents[node]
        return nil unless parent && (ARGUMENT_PARTS.include?(parent.type) || call?(parent))
        return nil if call?(parent) && parent.children[0].equal?(node)

        node = parent
      end
      node && call(node, typing, parents, self_type)
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def call?(node)
      %i[send csend].include?(node.type) && (Registry::BY_NAME.key?(node.children[1].to_s) || node.children[1] == :present)
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs self_type: ^(untyped) -> String?
    #: (untyped, untyped, Hash[untyped, untyped], ^(untyped) -> String?) -> Call?
    def call(node, typing, parents, self_type)
      receiver = typing.call_of(node: call_holder(node, parents)).receiver_type.to_s
      # A call with no receiver reports its receiver as `self`. What self is
      # there, such as the relation a scoped association's lambda runs on,
      # is known only to the context Steep built at that place.
      receiver = self_type.call(node) || receiver if receiver == "self"
      arguments = node.children.drop(2).flat_map { arguments_of(_1, typing, parents) }
      Call.new(method: node.children[1].to_s, receiver: receiver, arguments: arguments)
    rescue Steep::Typing::UnknownNodeError
      nil
    end

    # What Steep knows at a node: the type of self, the types of the
    # variables, and the method around it. Steep keeps the context of one
    # place only, the cursor it is given, so the file is checked again with
    # the cursor on the node.
    # @rbs path: Pathname
    # @rbs target: untyped
    # @rbs content: String
    # @rbs node: untyped
    #: (Pathname, untyped, String, untyped) -> untyped
    def context_at(path, target, content, node)
      signatures = service.signature_services.fetch(target.name)
      subtyping = signatures.current_subtyping or return nil
      source = Steep::Source.parse(content, path: path, factory: subtyping.factory)
      typing = SteepJoins.exact(@exact_joins, @untyped_answers) do
        Steep::Services::TypeCheckService.type_check(
          source: source, subtyping: subtyping, constant_resolver: signatures.latest_constant_resolver,
          cursor: node.location.expression.begin_pos
        )
      end
      typing.cursor_context.context
    end

    # The body a node is evaluated in: the block, lambda, method, class, or
    # module around it, nil at the top. The call a block is passed to and a
    # superclass belong to the body outside.
    # @rbs node: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> untyped
    def body_around(node, parents)
      child = node
      while (scope = parents[child])
        inside = case scope.type
                 when :block, :numblock, :itblock, :sclass then !scope.children[0].equal?(child)
                 when :class then scope.children[2].equal?(child)
                 when :def, :defs, :module then true
                 end
        return scope if inside

        child = scope
      end
      nil
    end

    # The symbols and the symbol keys an Array or a Hash literal holds, or a
    # symbol itself, as arguments with no type: a diagnostic asks only for
    # their names and places.
    # @rbs node: untyped
    #: (untyped) -> Array[Argument]
    def self.named_in(node)
      expression = node.location.expression
      at = [expression.line, expression.column] #: [Integer, Integer]
      case node.type
      when :sym
        [Argument.new(keyword: nil, symbol: node.children[0].to_s, type: "::Symbol", at: at, value_at: at, inside: [])]
      when :array
        node.children.flat_map { named_in(_1) }
      when :hash
        node.children.filter_map do |pair|
          next unless pair.type == :pair && pair.children[0].type == :sym

          key = named_in(pair.children[0]).fetch(0)
          key.with(keyword: key.symbol, symbol: nil, type: "untyped", inside: named_in(pair.children[1]))
        end
      else
        [] #: Array[Argument]
      end
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> Array[Argument]
    def arguments_of(node, typing, parents)
      case node.type
      when :sym
        [Argument.new(keyword: nil, symbol: node.children[0].to_s, type: "::Symbol", at: place(node), value_at: place(node), inside: [])]
      when :kwargs, :hash
        node.children.filter_map do |pair|
          next unless pair.type == :pair && pair.children[0].type == :sym

          key, value = pair.children
          Argument.new(keyword: key.children[0].to_s, symbol: nil, type: argument_type(value, typing, parents), at: place(key), value_at: place(value), inside: Project.named_in(value))
        end
      else
        [Argument.new(keyword: nil, symbol: nil, type: argument_type(node, typing, parents), at: place(node), value_at: place(node), inside: Project.named_in(node))]
      end
    end

    # @rbs value: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> String
    def argument_type(value, typing, parents)
      return "untyped" if overload_by_untyped?(value, typing)

      if value.type == :lvar
        scope = parents[value]
        scope = parents[scope] while scope && !LOCAL_SCOPES.include?(scope.type) && parents[scope]
        name = value.children[0]
        return "untyped" if scope && OtherOverloads.writes_in(scope, name).any? { overload_by_untyped?(_1.children[1], typing) }
      end
      type_of(value, typing)
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> String
    def type_of(node, typing)
      typing.type_of(node: node).to_s
    rescue Steep::Typing::UnknownNodeError
      "untyped"
    end

    # Whether the checker reached only Kernel#raise or fail with the call
    # (RAISING), which never returns.
    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def raising?(node, typing)
      return false unless %i[send csend].include?(node.type)

      call = typing.call_of(node: node)
      decls = call.respond_to?(:method_decls) ? call.method_decls.map { _1.method_name.to_s }.uniq : [] #: Array[String]
      !decls.empty? && decls.all? { RAISING.include?(_1) }
    rescue Steep::Typing::UnknownNodeError
      false
    end

    # Whether the call is one of raise_ends, by the place of its name.
    # @rbs node: untyped
    #: (untyped) -> bool
    def raise_ends?(node)
      at = node.location.selector or return false
      @raise_ends.include?([at.source_buffer.name, at.line, at.column])
    end

    # Start at each exit and follow only local reads supplying its value.
    # Pool writes across branches and shadowing. Rebinding can cost precision,
    # but a later write must not clear a risk on another path.
    # @rbs body: untyped
    # @rbs check: ^(untyped, bool) -> bool
    # @rbs parents: Hash[untyped, untyped]
    # @rbs untyped: ^(untyped) -> bool -- whether the checker typed a call untyped
    #: (untyped, Hash[untyped, untyped], ^(untyped, bool) -> bool, ?^(untyped) -> bool) -> bool
    def partial_result?(body, parents, check, untyped = ->(_) { false })
      return false unless body

      writes = {} #: Hash[Symbol, Array[untyped]]
      pending = [body] #: Array[untyped]
      has_loop = false
      stack = [[body, true]] #: Array[[untyped, bool]]
      until stack.empty?
        node, outer = stack.pop
        next unless node.is_a?(::Parser::AST::Node)
        next if LOCAL_SCOPES.include?(node.type)

        has_loop = true if %i[while until while_post until_post for break].include?(node.type)
        # A call typed bot can hide the rest of a sequence (for example
        # loop can finish on StopIteration). A later expression may run.
        if outer && %i[send csend block numblock itblock].include?(node.type) && check.call(node, true)
          return true
        end
        pending << node if outer && node.type == :return
        if %i[or_asgn and_asgn].include?(node.type) && %i[lvasgn ivasgn gvasgn].include?(node.children.first.type)
          (writes[node.children.first.children.first] ||= []) << node
        elsif node.type == :lvasgn && node.children[1]
          (writes[node.children.first] ||= []) << node
        end
        # Captured writes can escape a lambda. Its returns cannot.
        outer = false if lambda_block?(node)
        node.children.each { |child| stack << [child, !!outer] }
      end
      # Even a typed call can carry a missing break value through its
      # receiver or an argument. Follow only dependencies of exits.
      return true if has_loop && pending.any? { loop_source?(_1, parents) }

      # At a final direct read, a preceding unconditional assignment
      # replaces older values. Keep every nested or later write. Restrict
      # this to literal replacements so the RHS cannot need the old value.
      if body.type == :begin && body.children.last&.type == :lvar
        name = body.children.last.children.first
        replacement = body.children.reverse.find do |stmt|
          stmt.type == :lvasgn && stmt.children.first == name &&
            %i[int str sym nil true false].include?(stmt.children[1]&.type)
        end
        if replacement && pending.one?
          earlier = body.children.take_while { !_1.equal?(replacement) }
          known = writes[name] || []
          if known.all? { |w| w.equal?(replacement) || earlier.any? { _1.equal?(w) } }
            writes[name] = [replacement]
          end
        end
      end
      # Every member a call the checker typed untyped joins to an untyped
      # element, so such a literal leaves nothing out, as `[val[0]]`. Any
      # join around it drops it again: `c ? [u] : [1]` is
      # `::Array[::Integer]`. So only a literal that is the one exit itself,
      # through statements alone, or the one write of a local read once,
      # there, is open.
      opened = open_literals(body, pending, untyped)
      open = ->(node) { opened.any? { _1.equal?(node) } }
      follow = ->(part) {
        # A local's `||=` gives what an earlier write gave, too.
        kept = part.children.first.children.first if %i[or_asgn and_asgn].include?(part.type)
        pending.concat(writes.delete(kept || part.children.first) || []) if kept || %i[ivar gvar].include?(part.type) || (part.type == :lvar && !tested_local?(part, parents))
        check.call(part, false)
      }
      until pending.empty?
        return true if partial_exit?(pending.pop, follow, false, open)
      end
      false
    end

    # The tests of a class that a checker narrows a value by.
    CLASS_TESTS = %i[is_a? kind_of? instance_of?].freeze #: Array[Symbol]

    # Whether the read stands where a test of the class has just answered yes
    # of the very local, as in `text.is_a?(String) ? text : ""` or after
    # `return "" unless text.is_a?(String)`. The checker's type is then what
    # the test says, whatever a write gave before, as it is for a parameter.
    # A write between the two ends that, and so may a block, which can run
    # at any time.
    # @rbs read: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped]) -> bool
    def tested_local?(read, parents)
      name = read.children.first
      at = read.location.expression
      if @checked_reads.include?([at.source_buffer.name, at.line, at.column, name])
        previous = parents[read]&.children&.fetch(-2, nil)
        if previous&.type == :if && previous.children[1].nil?
          reject = previous.children[2]
          return true if reject&.type == :send && raise_ends?(reject) && !written_in_block?(read, name, parents)
        end
      end
      node = read
      while (parent = parents[node]) && !LOCAL_SCOPES.include?(parent.type) && !%i[block numblock itblock].include?(parent.type)
        from = case parent.type
               when :if then parent if tests_class?(parent.children[0], name, parent.children[1].equal?(node)) && !parent.children[0].equal?(node)
               when :when then parents[parent] if class_arm?(parent, node, parents[parent], name)
               when :begin, :kwbegin then parent.children.take_while { !_1.equal?(node) }.reverse.find { leaves_unless?(_1, name) }
               end #: untyped
        if from
          after = from.equal?(parent) || parent.type == :when ? [from] : parent.children.drop_while { !_1.equal?(from) }.take_while { !_1.equal?(node) } + [node]
          return after.none? { |each| [each, *within(each)].any? { writes_name?(_1, name) } } && !written_in_block?(read, name, parents)
        end
        node = parent
      end
      false
    end

    # Whether the condition says that the local is of a class, where it
    # answers yes, or no for holds false.
    # @rbs condition: untyped
    # @rbs name: Symbol
    # @rbs holds: bool
    #: (untyped, Symbol, bool) -> bool
    def tests_class?(condition, name, holds)
      return false unless condition.is_a?(::Parser::AST::Node)

      parts = condition.children
      case condition.type
      when :begin then parts.one? && tests_class?(parts.first, name, holds)
      when :and then holds && parts.any? { tests_class?(_1, name, true) }
      when :or then !holds && parts.any? { tests_class?(_1, name, false) }
      when :send
        return tests_class?(parts[0], name, !holds) if parts[1] == :! && parts.size == 2

        holds && parts.size == 3 && CLASS_TESTS.include?(parts[1]) && local_read?(parts[0], name) && parts[2].is_a?(::Parser::AST::Node) && parts[2].type == :const
      else false
      end
    end

    # @rbs arm: untyped
    # @rbs node: untyped
    # @rbs around: untyped
    # @rbs name: Symbol
    #: (untyped, untyped, untyped, Symbol) -> bool
    def class_arm?(arm, node, around, name)
      arm.children.last.equal?(node) && local_read?(around.children.first, name) && arm.children[0...-1].all? { _1.type == :const }
    end

    # Whether the statement gives the method's result, or raises, but where
    # the local is of a class.
    # @rbs statement: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def leaves_unless?(statement, name)
      return false unless statement.is_a?(::Parser::AST::Node) && statement.type == :if

      condition, yes, no = statement.children
      out = ->(arm) { arm.is_a?(::Parser::AST::Node) && (arm.type == :return || (arm.type == :send && raise_ends?(arm))) } #: ^(untyped) -> bool
      (yes.nil? && out.(no) && tests_class?(condition, name, true)) || (no.nil? && out.(yes) && tests_class?(condition, name, false))
    end

    #: (untyped, Symbol) -> bool
    def local_read?(node, name) = node.is_a?(::Parser::AST::Node) && node.type == :lvar && node.children.first == name

    # `/(?<x>a)/ =~ text` writes x, and says so in the pattern alone.
    #: (untyped, Symbol) -> bool
    def writes_name?(node, name) = node.type == :match_with_lvasgn || (%i[lvasgn match_var].include?(node.type) && node.children.first == name)

    # @rbs read: untyped
    # @rbs name: Symbol
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Symbol, Hash[untyped, untyped]) -> bool
    def written_in_block?(read, name, parents)
      scope = read
      scope = parents[scope] while parents[scope] && !LOCAL_SCOPES.include?(scope.type)
      [scope, *within(scope)].any? { |block| %i[block numblock itblock].include?(block.type) && within(block).any? { writes_name?(_1, name) } }
    end

    # @rbs body: untyped
    # @rbs pending: Array[untyped]
    # @rbs untyped: ^(untyped) -> bool
    #: (untyped, Array[untyped], ^(untyped) -> bool) -> Array[untyped]
    def open_literals(body, pending, untyped)
      return [] unless pending.one?

      tail = body
      tail = tail.children.last while tail.is_a?(::Parser::AST::Node) && %i[begin kwbegin].include?(tail.type)
      return [] unless tail.is_a?(::Parser::AST::Node)

      if tail.type == :lvar
        # One write, a statement of the body itself, and one read: no
        # branch, loop, or other write joins anything into the local.
        name = tail.children.first
        nodes = [body] #: Array[untyped]
        reads = 0
        written = [] #: Array[untyped]
        nodes.each do |node|
          next unless node.is_a?(::Parser::AST::Node)

          reads += 1 if node.type == :lvar && node.children.first == name
          written << node if node.type == :lvasgn && node.children.first == name
          nodes.concat(node.children)
        end
        write = written.first
        return [] unless written.one? && reads == 1 && body.type == :begin && body.children.any? { _1.equal?(write) }

        tail = write.children[1]
      end
      return [] unless tail.is_a?(::Parser::AST::Node) && tail.type == :array && !tail.children.empty?
      return [] unless tail.children.all? { %i[send csend].include?(_1.type) && untyped.call(_1) }

      [tail]
    end

    # Follow only values that can supply a write. A captured local may
    # refer to any of its writes, including ones in a sibling block.
    # @rbs value: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, Hash[untyped, untyped], ?Set[[Integer, String]]?) -> bool
    def loop_source?(value, parents, choices = nil)
      pending = [value] #: Array[untyped]
      seen = Set.new #: Set[Symbol]
      locals = [] #: Array[untyped]
      indexed = false
      until pending.empty?
        part = pending.pop
        next unless part.is_a?(::Parser::AST::Node)

        parts = part.children
        return true if choices && %i[send csend].include?(part.type) && choices.include?([part.location.line, parts[1].to_s])

        case part.type
        when :while, :until, :while_post, :until_post, :for
          return true if partial_exit?(part, ->(_) { false })
        when :lvar
          return true if choices && handed_by_choice?(part, parents, choices)
          next unless seen.add?(parts.first)

          unless indexed
            indexed = true
            scope = part
            scope = parents[scope] while parents[scope] && !LOCAL_SCOPES.include?(scope.type)
            locals = [scope, *within(scope)].select { _1.type == :lvasgn }
          end
          locals.each do |write|
            next unless write.children.first == parts.first

            # A parallel target has no value child. Follow its entire
            # right side, including for a nested or splatted target.
            parent = parents[write]
            parent = parents[parent] while parent && %i[mlhs splat].include?(parent.type)
            pending << (parent&.type == :masgn ? parent.children.last : written_value(write, parents[write]))
          end
        when :if, :case, :case_match then pending.concat(parts.drop(1))
        when :when, :in_pattern, :begin, :kwbegin then pending << parts.last
        when :ensure then pending << parts.first
        when :resbody then pending << parts[2]
        # As an expression, parallel assignment returns the original RHS,
        # even when a single non-array value is destructured.
        when :masgn then pending << parts.last
        when :ivasgn, :lvasgn, :gvasgn then pending << parts[1]
        when :send, :csend, :return, :hash, :kwargs, :pair, :kwsplat, :block_pass, :super
          pending.concat(parts)
        when :block, :numblock, :itblock
          return true if escaping_break?([parts.last], true)

          pending << parts.first << parts.last
        when :or, :and, :rescue, :or_asgn, :and_asgn, :array, :splat then pending.concat(parts)
        end
      end
      false
    end

    # Whether a local is a parameter of a block, or of a lambda, that goes to
    # one of the calls: another overload may hand it another value.
    # @rbs local: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs choices: Set[[Integer, String]]
    #: (untyped, Hash[untyped, untyped], Set[[Integer, String]]) -> bool
    def handed_by_choice?(local, parents, choices)
      name = local.children.first
      scope = parents[local]
      while scope && !LOCAL_SCOPES.include?(scope.type)
        if %i[block numblock itblock].include?(scope.type)
          own = scope.type == :block ? within(scope.children[1]).any? { _1.type.match?(/arg0?\z/) && _1.children.first == name } : name.match?(/\A(?:_[1-9]|it)\z/)
          taker = lambda_block?(scope) ? parents[scope] : scope.children.first
          return %i[send csend].include?(taker&.type) && choices.include?([taker.location.line, taker.children[1].to_s]) if own
        end
        scope = parents[scope]
      end
      false
    end

    # A bare break supplies nil even when the call normally returns self.
    # Nested blocks and loops establish their own jump targets.
    #: (Array[untyped], bool) -> bool
    def escaping_break?(pending, bare)
      until pending.empty?
        part = pending.pop
        next unless part.is_a?(::Parser::AST::Node)
        next if LOCAL_SCOPES.include?(part.type)
        return true if part.type == :break && (bare || !part.children.empty?)

        case part.type
        when :block, :numblock, :itblock
          # The call is evaluated outside the block's break target.
          pending << part.children.first
        when :while, :until, :while_post, :until_post
          next
        when :for
          pending << part.children[1]
        else
          pending.concat(part.children)
        end
      end
      false
    end

    # A reported result can omit a refused call, a bottom call which
    # returns by break, or a member of a literal. Walk value positions,
    # not predicates or discarded statements.
    # @rbs node: untyped
    # @rbs check: ^(untyped) -> bool
    # @rbs member: bool
    # @rbs open: ^(untyped) -> bool -- whether an array literal leaves nothing out
    #: (untyped, ^(untyped) -> bool, ?bool, ?^(untyped) -> bool) -> bool
    def partial_exit?(node, check, member = false, open = ->(_) { false })
      return false unless node.is_a?(::Parser::AST::Node)

      parts = node.children
      case node.type
      when :lvar, :ivar, :gvar then return check.call(node) && member
      when :while, :until, :while_post, :until_post, :for
        # A value carried by break can be missing from the loop type.
        # Hold this exit only when the loop supplies its value.
        return escaping_break?(parts.dup, false)
      when :sclass then return true
      when :if, :case, :case_match then parts = parts.drop(1)
      when :when, :in_pattern, :begin, :kwbegin then parts = [parts.last]
      when :ensure then parts = [parts.first]
      when :resbody then parts = [parts[2]]
      when :or_asgn, :and_asgn
        # The checker reports the write alone. Short circuiting can
        # return the value before the write instead, but for a local whose
        # type holds both (SteepJoins).
        return true if parts.first.type != :lvasgn || check.call(node)
        parts = [parts[1]]
      when :lvasgn
        return true if check.call(node)
        parts = [parts[1]]
      when :ivasgn, :gvasgn then parts = [parts[1]]
      when :array
        # A literal partial_result? found open leaves nothing out.
        return false if open.call(node)

        member = true
      when :splat then member = true
      when :or, :and, :rescue, :return then nil
      when :block, :numblock, :itblock
        return true if check.call(node)
        # A fold can return the initial accumulator or a later block value.
        # A generic instantiation from the initial argument alone misses
        # a block result which the checker has left unknown.
        call = parts.first
        return false unless %i[send csend].include?(call.type) && %i[inject reduce].include?(call.children[1])

        parts = [parts.last]
        member = true
      when :send, :csend then return check.call(node)
      else return member && node.type == :cvar && check.call(node)
      end
      parts.any? { partial_exit?(_1, check, member, open) }
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def partial_call?(node, typing)
      if node.type == :lvasgn
        rhs = node.children[1]
        return !!rhs && !untyped_value?(rhs, typing) && untyped_part?(rhs, typing)
      end
      # Where raise is Ruby's own (raise_ends), an exit that reached only
      # Kernel#raise or fail ends no run with a value, so the checker's join
      # of the other exits, which drops its bot, leaves nothing out. Any
      # other bot call, such as loop or a library's, can still give one.
      return false if type_of(node, typing) == "bot" && raising?(node, typing) && raise_ends?(node)
      return true if %w[bot untyped].include?(type_of(node, typing))
      return false unless %i[send csend block numblock itblock].include?(node.type)

      call = typing.call_of(node: node)
      kind = CALL_KINDS.fetch(call.class.name, "unknown")
      # Whoever answers the name, the value has the type (untyped_answers).
      return false if kind == "untyped" && @untyped_answers.key?(call.method_name.to_s)

      return false if kind == "error" && nil_refused?(node, call, typing)

      %w[error no_method untyped].include?(kind)
    rescue Steep::Typing::UnknownNodeError
      true
    end

    # Whether a refused call still gives what its method declares
    # (NilArguments).
    # @rbs node: untyped
    # @rbs call: untyped
    # @rbs typing: untyped
    #: (untyped, untyped, untyped) -> bool
    def nil_refused?(node, call, typing)
      return false if call.errors.empty? || call.method_decls.empty?
      return false unless call.errors.all? { _1.class.name == "Steep::Diagnostic::Ruby::ArgumentTypeMismatch" && NilArguments.plain?(_1.actual.to_s) }

      block = %i[block numblock itblock].include?(node.type)
      send = block ? node.children[0] : node
      return false unless %i[send csend].include?(send.type)

      shape = call_shape(send.children.drop(2), block, typing)
      call.method_decls.all? do |decl|
        member = decl.method_def.member
        NilArguments.rubys?(member.location&.buffer&.name.to_s) && NilArguments.settled?(member.name.to_s, overloads_of(member, decl.method_name), [shape])
      end
    end

    # The type Steep gives the value of a body. Steep types `@x ||= value`
    # on the write it makes, and leaves the whole expression without a type.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> String
    def body_type(node, typing, parents)
      %i[or_asgn and_asgn].include?(node.type) && %i[lvasgn ivasgn gvasgn].include?(node.children[0].type) ? value_type(node.children[0], typing, parents) : value_type(node, typing, parents)
    end

    # The type Steep gives a value, or untyped when a call in it chose one
    # of several overloads by an untyped argument: Steep takes the first
    # overload an untyped argument fits, so the type would hold for that
    # overload alone, as `Array(x)` gives the empty tuple of `Array(nil)`.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> String
    def value_type(node, typing, parents)
      overload_by_untyped?(node, typing) || untyped_part?(node, typing, parents) ? "untyped" : type_of(node, typing)
    end

    # Whether a value the node can end with is untyped. Steep joins the
    # branches of `if x then y end` with untyped y into nil, so the type
    # of the whole would leave out every value y can be, and the elements
    # of a hash literal the same way (lossy_hash?).
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, ?Hash[untyped, untyped]) -> bool
    def untyped_part?(node, typing, parents = {})
      return false unless node.is_a?(::Parser::AST::Node)

      parts = case node.type
              when :if then node.children.drop(1)
              when :case, :case_match then node.children.drop(1)
              when :when, :in_pattern, :begin, :kwbegin then [node.children.last]
              when :ivasgn, :lvasgn then [node.children[1]]
              # `@x ||= y` ends with the variable as it was or with y, and
              # Steep joins the two and drops an untyped y. The variable as it
              # was has a declared type, or the checker reports it.
              when :or_asgn, :and_asgn then [node.children[1]]
              when :or, :and then node.children
              when :rescue then node.children
              when :resbody then [node.children[2]]
              when :ensure then [node.children[0]]
              end
      return parts.any? { untyped_part?(_1, typing, parents) } if parts
      return true if untyped_value?(node, typing)
      return true if read_from_lossy_hash?(node, typing, parents)

      node.type == :lvar && lost_branch?(node, typing, parents)
    end

    # Whether a hash literal holds a key, a value, or a `**` the checker did
    # not type where its own type names a part it did type. Steep's type of
    # such a literal joins only the typed ones: `{ "a" => 1, "b" => x }`
    # with x untyped is `::Hash[::String, ::Integer]`, so every value read
    # from it would leave out what x can be. Where the joined part is
    # untyped itself, as the values of `{ a: x }` in
    # `::Hash[::Symbol, untyped]`, nothing was left out. A literal of
    # another type, such as a record, is held to every element.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, ?Hash[untyped, untyped]) -> bool
    def lossy_hash?(node, typing, parents = {})
      key, value = hash_parts(node, typing)
      node.children.any? do |element|
        case element.type
        when :pair
          (key && untyped_element?(element.children[0], typing, parents)) ||
            (value && untyped_element?(element.children[1], typing, parents))
        when :kwsplat then (key || value) && untyped_element?(element.children[0], typing, parents)
        else false
        end
      end
    end

    # Whether the key and the value of a hash literal's own type are
    # typed: both false where the literal is `::Hash[untyped, untyped]` or
    # untyped, both true where it is not a `::Hash` at all.
    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> [bool, bool]
    def hash_parts(node, typing)
      type = typing.type_of(node: node)
      return [false, false] if type.is_a?(Steep::AST::Types::Any)
      return [true, true] unless type.is_a?(Steep::AST::Types::Name::Instance) && type.name.to_s == "::Hash" && type.args.size == 2

      key, value = type.args
      [!key.is_a?(Steep::AST::Types::Any), !value.is_a?(Steep::AST::Types::Any)]
    rescue Steep::Typing::UnknownNodeError
      [true, true]
    end

    # Whether a value is read from a hash literal that left out an untyped
    # element (lossy_hash?): the literal itself, a local whose last write
    # is one, or a call on such a value, as `h["b"]` or `h.values`.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> bool
    def read_from_lossy_hash?(node, typing, parents)
      return false unless node.is_a?(::Parser::AST::Node)

      case node.type
      when :hash then lossy_hash?(node, typing, parents)
      when :lvar then lost_branch?(node, typing, parents)
      when :send, :csend then read_from_lossy_hash?(node.children[0], typing, parents)
      when :begin, :kwbegin then read_from_lossy_hash?(node.children.last, typing, parents)
      else false
      end
    end

    # Whether an element of a hash literal can hold a value the checker
    # did not type: its own type is untyped, or a value it can end with
    # is, as the untyped branch of `x ? x : 2`, which Steep joins into
    # `::Integer`.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> bool
    def untyped_element?(node, typing, parents)
      untyped_or_unread?(node, typing) || untyped_part?(node, typing, parents)
    end

    # A node the checker has no type for counts as untyped.
    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def untyped_or_unread?(node, typing)
      typing.type_of(node: node).to_s == "untyped"
    rescue Steep::Typing::UnknownNodeError
      true
    end

    # Steep may drop an untyped branch when it joins two types. A local
    # then carries the smaller type to a return. Look back to its last
    # direct write in the enclosing statements, stopping at a new scope.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    #: (untyped, untyped, Hash[untyped, untyped]) -> bool
    def lost_branch?(node, typing, parents)
      name = node.children.first
      # A value kept in the object the local holds changes no type but the
      # type arguments of a container's, as `::Hash[::String, ::Integer]`.
      holder = holds_elements?(begin
        typing.type_of(node: node)
      rescue Steep::Typing::UnknownNodeError
        nil
      end)
      while (parent = parents[node])
        break if LOCAL_SCOPES.include?(parent.type)
        # A block or a loop may run its body again after the read, so a
        # call anywhere in it counts, and a block that takes the name as a
        # parameter holds another local.
        if %i[block numblock itblock while until for while_post until_post].include?(parent.type)
          return true if holder && handed_untyped?(parent, name, typing)
          break if parent.type == :block && declares?(parent.children[1], name)
        end

        if %i[begin kwbegin].include?(parent.type)
          parent.children.take_while { !_1.equal?(node) }.reverse_each do |statement|
            # A call on the local between its write and the read can store
            # an untyped value in it, as `h["v"] = x`, which the checker
            # accepts without changing the local's type.
            return true if holder && handed_untyped?(statement, name, typing)
            next unless statement.type == :lvasgn && statement.children.first == name

            value = statement.children[1]
            # A local assigned an untyped value can have been narrowed
            # since. Only follow a join that looked typed to the checker.
            return !!value && !untyped_value?(value, typing) && untyped_part?(value, typing)
          end
        end
        node = parent
      end
      false
    end

    # Whether the node calls a method on the local with an argument the
    # checker did not type, as `h["v"] = x`, `h.store("v", x)`, or
    # `h << x`: the method may keep the value in the object the local
    # holds, and the local keeps its type. A nested def, class, or module
    # holds other locals.
    # @rbs node: untyped
    # @rbs name: Symbol
    # @rbs typing: untyped
    #: (untyped, Symbol, untyped) -> bool
    def handed_untyped?(node, name, typing)
      return false unless node.is_a?(::Parser::AST::Node)
      return false if LOCAL_SCOPES.include?(node.type)
      # A block that takes the name as a parameter holds another local.
      return handed_untyped?(node.children[0], name, typing) if node.type == :block && declares?(node.children[1], name)

      on_local = ->(receiver) { receiver.is_a?(::Parser::AST::Node) && receiver.type == :lvar && receiver.children.first == name }
      case node.type
      when :send, :csend
        if on_local.(node.children[0])
          arguments = node.children.drop(2).reject { _1.is_a?(::Parser::AST::Node) && _1.type == :block_pass }
          return true if arguments.any? { untyped_element?(_1, typing, {}) }
        end
      when :indexasgn
        return true if on_local.(node.children[0]) && node.children.drop(1).any? { untyped_element?(_1, typing, {}) }
      when :op_asgn, :or_asgn, :and_asgn
        target = node.children[0]
        if %i[send csend indexasgn].include?(target.type) && on_local.(target.children[0])
          return true if untyped_element?(node.children.last, typing, {})
        end
      end
      node.children.any? { handed_untyped?(_1, name, typing) }
    end

    # Whether a type holds elements whose type a stored value can widen:
    # a class instance with type arguments, a tuple, or a record, alone or
    # in a union.
    # @rbs type: untyped
    #: (untyped) -> bool
    def holds_elements?(type)
      case type
      when Steep::AST::Types::Name::Instance then !type.args.empty?
      when Steep::AST::Types::Tuple, Steep::AST::Types::Record then true
      when Steep::AST::Types::Union then type.types.any? { holds_elements?(_1) }
      else false
      end
    end

    # Whether a block's parameters name the local, so the block's reads
    # are of its own local.
    # @rbs args: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def declares?(args, name)
      return false unless args.is_a?(::Parser::AST::Node)
      return true if %i[arg optarg restarg kwarg kwoptarg kwrestarg blockarg shadowarg procarg0].include?(args.type) && args.children.first == name

      args.children.any? { declares?(_1, name) }
    end

    # Whether a call in the node passes an untyped argument to a method
    # whose overloads that the call's shape can reach return different
    # types (Overloads.agree?). Where they all return one type, Steep's
    # type holds whichever of them it picked.
    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs block: bool
    # @rbs holder: untyped
    #: (untyped, untyped, ?block: bool, ?holder: untyped) -> bool
    def overload_by_untyped?(node, typing, block: false, holder: nil)
      return false unless node.is_a?(::Parser::AST::Node)
      return false if LOCAL_SCOPES.include?(node.type) || lambda_block?(node)
      if %i[block numblock itblock].include?(node.type)
        return overload_by_untyped?(node.children[0], typing, block: true, holder: node) || node.children.drop(1).any? { overload_by_untyped?(_1, typing) }
      end

      arguments = node.type == :super ? node.children : node.children.drop(2)
      return true if %i[send csend super].include?(node.type) && solved_without?(arguments, typing, holder || node)
      if %i[send csend super].include?(node.type) && arguments.any? { untyped_argument?(_1, typing) || (node.type == :super && SteepJoins.open?(type_of(_1, typing))) }
        call = begin
          typing.call_of(node: holder || node)
        rescue StandardError
          nil
        end
        decls = call.respond_to?(:method_decls) ? call.method_decls.to_a : [] #: Array[untyped]
        shape = call_shape(arguments, block, typing)
        return true if decls.any? { |decl| !Overloads.agree?(overloads_of(decl.method_def.member, decl.method_name), Overloads.taken(decl.method_name.to_s, shape)) }
        # `new` is written as an `initialize` that returns void: only the
        # method the checker makes of it names what the class is made of.
        return true if shape.keyword_splat && decls.any? { |decl| !Overloads.agree?(overload_values([decl.method_type]), shape) }
      end
      node.children.any? { overload_by_untyped?(_1, typing) }
    end

    # Whether Steep solved a type parameter of the result and left out a value
    # of no known type that may fill it too (FilledParameters). Where that
    # value counted, the result holds untyped, and nothing was left out.
    # @rbs arguments: Array[untyped]
    # @rbs typing: untyped
    # @rbs holder: untyped -- the call, or the block node around it
    #: (Array[untyped], untyped, untyped) -> bool
    def solved_without?(arguments, typing, holder)
      open = open_places(arguments, typing, holder)
      return false if open.positionals.empty? && open.keywords.empty? && !open.splat && !open.keyword_splat && !open.block

      call = typing.call_of(node: holder)
      return false unless call.respond_to?(:method_decls) && !SteepJoins.open?(call.return_type)

      call.method_decls.any? { |decl| FilledParameters.any?(decl.method_type, open) }
    rescue Steep::Typing::UnknownNodeError
      false
    end

    # The places of a call whose value is not known, as FilledParameters reads
    # them. An anonymous `*`, `**`, or `&` has no type of its own to read.
    # @rbs arguments: Array[untyped]
    # @rbs typing: untyped
    # @rbs holder: untyped
    #: (Array[untyped], untyped, untyped) -> FilledParameters::Open
    def open_places(arguments, typing, holder)
      positionals = [] #: Array[Integer]
      keywords = [] #: Array[String]
      splat = nil #: Integer?
      keyword_splat = false
      block = %i[block numblock itblock].include?(holder.type) && !holder.children[2].nil? && untyped_value?(holder.children[2], typing)
      arguments.each_with_index do |argument, index|
        case argument.type
        when :splat then splat ||= index if untyped_argument?(argument, typing)
        when :forwarded_restarg then splat ||= index
        when :forwarded_args
          splat ||= index
          keyword_splat = block = true
        when :block_pass then block ||= argument.children.first.nil? || SteepJoins.open?(typing.type_of(node: argument.children.first))
        when :kwargs
          argument.children.each do |pair|
            if pair.type != :pair then keyword_splat ||= pair.type != :kwsplat || untyped_argument?(pair, typing)
            elsif !untyped_value?(pair.children[1], typing) then next
            elsif %i[sym str].include?(pair.children[0].type) then keywords << pair.children[0].children[0].to_s
            else keyword_splat = true
            end
          end
        else positionals << index if untyped_argument?(argument, typing)
        end
      end
      FilledParameters::Open.new(positionals:, splat:, keywords:, keyword_splat:, block:)
    end

    # What a call passes, as Overloads reads it.
    # @rbs arguments: Array[untyped]
    # @rbs block: bool
    # @rbs typing: untyped
    #: (Array[untyped], bool, untyped) -> Overloads::Call
    def call_shape(arguments, block, typing)
      named = arguments.select { _1.is_a?(::Parser::AST::Node) && _1.type == :kwargs }
      pairs = named.flat_map(&:children)
      positional = arguments.reject { named.include?(_1) || (_1.is_a?(::Parser::AST::Node) && _1.type == :block_pass) }
      Overloads::Call.new(
        positionals: positional.count { !(_1.is_a?(::Parser::AST::Node) && _1.type == :splat) },
        splat: positional.any? { _1.is_a?(::Parser::AST::Node) && _1.type == :splat },
        keywords: pairs.filter_map { _1.type == :pair && %i[sym str].include?(_1.children[0].type) ? _1.children[0].children[0].to_s : nil },
        keyword_splat: pairs.any? { _1.type != :pair || !%i[sym str].include?(_1.children[0].type) },
        block: block || arguments.any? { _1.is_a?(::Parser::AST::Node) && _1.type == :block_pass },
        loose: positional.reverse.take_while { _1.is_a?(::Parser::AST::Node) && _1.type != :splat && untyped_value?(_1, typing) }.size
      )
    end

    # Each overload of a method as Overloads reads it. An overload that uses
    # type parameters of its own returns what each call makes of them, so
    # its text says nothing alone: it is written as returning a type no
    # other overload can, and so disagrees with every other one.
    # A member that ends in `| ...`, as bigdecimal adds Float#+, keeps the
    # overloads written before it, and the call reaches those too: reading
    # the member alone would let the added overload stand for all of them.
    # So such a member is read as the whole method the definition builder
    # makes, and where that cannot be read, as an overload that takes
    # anything and agrees with nothing.
    # @rbs member: untyped
    # @rbs name: untyped
    #: (untyped, ?untyped) -> Array[Overloads::Overload]
    def overloads_of(member, name = nil)
      overloads = member.respond_to?(:overloads) ? member.overloads.map(&:method_type) : [] #: Array[untyped]
      if member.respond_to?(:overloading?) && member.overloading?
        whole = method_types_of(name)
        return overload_values(overloads) + [Overloads::Overload.new(required: 0, optional: 0, rest: true, required_keywords: [], optional_keywords: [], rest_keywords: true,
                                                                       block: "optional", returns: "<unread>", any: true, yields: nil)] unless whole

        overloads = whole
      end
      overload_values(overloads)
    end

    # Every overload of the method a call reached, as the definition builder
    # joins the declarations of it; nil when the builder cannot say.
    # @rbs name: untyped
    #: (untyped) -> Array[untyped]?
    def method_types_of(name)
      builder = alias_builder or return nil
      definition =
        if name.is_a?(::Steep::InstanceMethodName) then builder.build_instance(name.type_name)
        elsif name.is_a?(::Steep::SingletonMethodName) then builder.build_singleton(name.type_name)
        end #: untyped
      definition&.methods&.[](name.method_name)&.defs&.map(&:type)
    rescue StandardError
      nil
    end

    # The overloads of a method as a call names it ("::Shop#price",
    # "::Shop.new"), nil where the signatures do not say.
    # @rbs name: String
    #: (String) -> Array[untyped]?
    def method_types_named(name)
      owner, kind, method = name.match(/\A(.+?)([#.])([^#]+)\z/)&.captures
      return unless owner && kind && method

      builder = alias_builder or return
      type_name = ::RBS::TypeName.parse(owner)
      definition =
        if type_name.interface? then builder.build_interface(type_name)
        elsif kind == "#" then builder.build_instance(type_name)
        else builder.build_singleton(type_name)
        end
      definition.methods[method.to_sym]&.defs&.map(&:type)
    rescue StandardError
      nil
    end

    # Whether an overload takes the arguments of a call. sure asks it for
    # every value that their untyped parts may be, else for some value.
    # @rbs method_type: untyped
    # @rbs call: Parameters::Call
    # @rbs subtyping: untyped
    # @rbs sure: bool
    # @rbs passes_block: bool
    #: (untyped, Parameters::Call, untyped, sure: bool, ?passes_block: bool) -> bool
    def takes?(method_type, call, subtyping, sure:, passes_block: false)
      function = method_type.type
      return true unless function.is_a?(::RBS::Types::Function)
      return !sure if call.spread

      any = ::RBS::Types::Bases::Any.new(location: nil, todo: false)
      free = method_type.type_params.reject(&:upper_bound_type).map(&:name)
      return false if sure && passes_block && !any_block?(method_type.block, free)

      # A type parameter of the call itself becomes what it is given. One of
      # the receiver's class, or with a bound, takes some values alone.
      open = ->(type) do
        names = type.free_variables.select { _1.is_a?(Symbol) }
        type.sub(::RBS::Substitution.build(names, names.map { sure && !free.include?(_1) ? ::RBS::Types::Bases::Bottom.new(location: nil) : any }))
      end #: ^(untyped) -> untyped
      named = function.required_keywords.merge(function.optional_keywords)
      takes_keywords = !named.empty? || function.rest_keywords
      return !sure unless call.keywords.empty? || takes_keywords

      firsts = function.required_positionals + function.optional_positionals
      lasts = function.trailing_positionals
      positional = call.arguments.each_with_index.all? do |(_, type), index|
        from_end = call.arguments.size - index
        parameter = from_end <= lasts.size ? lasts.fetch(-from_end) : (firsts[index] || function.rest_positionals)
        !parameter.nil? && fits_parameter?(type, open.(parameter.type), subtyping, sure)
      end
      positional && call.keywords.all? do |key, type|
        parameter = named[key.to_sym] || function.rest_keywords
        !parameter.nil? && fits_parameter?(type, open.(parameter.type), subtyping, sure)
      end
    end

    # Whether an overload takes a block whatever the block gives: a type
    # parameter of its own, or a type that every value has. The call's row
    # does not say what its block gives, which the checker may not know.
    # @rbs block: untyped
    # @rbs free: Array[Symbol]
    #: (untyped, Array[Symbol]) -> bool
    def any_block?(block, free)
      return true unless block

      gives = expanded_alias(block.type.return_type)
      case gives
      when ::RBS::Types::Bases::Any, ::RBS::Types::Bases::Void, ::RBS::Types::Bases::Top then true
      when ::RBS::Types::Variable then free.include?(gives.name)
      else false
      end
    end

    # @rbs text: String
    # @rbs expected: untyped
    # @rbs subtyping: untyped
    # @rbs sure: bool
    #: (String, untyped, untyped, bool) -> bool
    def fits_parameter?(text, expected, subtyping, sure)
      return true if expected.is_a?(::RBS::Types::Bases::Any)

      given = ::RBS::Parser.parse_type(text, require_eof: true) or return !sure
      given = as_top(given) if sure
      subtyping.check(
        ::Steep::Subtyping::Relation.new(sub_type: subtyping.factory.type(given), super_type: subtyping.factory.type(expected)),
        constraints: ::Steep::Subtyping::Constraints.empty, self_type: nil, instance_type: nil, class_type: nil
      ).success?
    rescue StandardError
      !sure
    end

    # A type with top in place of each untyped part.
    # @rbs type: untyped
    #: (untyped) -> untyped
    def as_top(type)
      return ::RBS::Types::Bases::Top.new(location: nil) if type.is_a?(::RBS::Types::Bases::Any)

      type.respond_to?(:map_type) ? type.map_type { as_top(_1) } : type
    end

    # @rbs overloads: Array[untyped]
    #: (Array[untyped]) -> Array[Overloads::Overload]
    def overload_values(overloads)
      overloads.each_with_index.map do |method_type, index|
        function = method_type.type
        returns = generic?(method_type) ? "#{Overloads::GENERIC} #{index}>" : expanded_alias(function.return_type).to_s
        block = method_type.block && (method_type.block.required ? "required" : "optional")
        if function.is_a?(::RBS::Types::Function)
          Overloads::Overload.new(
            required: function.required_positionals.size + function.trailing_positionals.size,
            optional: function.optional_positionals.size, rest: !function.rest_positionals.nil?,
            required_keywords: function.required_keywords.keys.map(&:to_s), optional_keywords: function.optional_keywords.keys.map(&:to_s),
            rest_keywords: !function.rest_keywords.nil?, block: block, returns: returns, any: false, yields: Overloads.yields(method_type)
          )
        else
          Overloads::Overload.new(required: 0, optional: 0, rest: true, required_keywords: [], optional_keywords: [], rest_keywords: true,
                                  block: block, returns: returns, any: true, yields: Overloads.yields(method_type))
        end
      end
    end

    # Whether an overload's type parameters reach what it takes or returns.
    # Signatures tags the arms of a column method with type parameters that
    # the arm names nowhere (Signatures.column_tags); such an arm returns
    # the type it says.
    # @rbs method_type: untyped
    #: (untyped) -> bool
    def generic?(method_type)
      names = method_type.type_params.map(&:name)
      return false if names.empty?

      used = method_type.type.free_variables
      used.merge(method_type.block.type.free_variables) if method_type.block
      names.any? { used.include?(_1) }
    end

    # A type with every alias in it written out, so two overloads that
    # name one type by two names agree. A recursive alias is left as it is
    # past a few steps.
    # @rbs type: untyped
    # @rbs depth: Integer
    #: (untyped, ?Integer) -> untyped
    def expanded_alias(type, depth = 0)
      return type if depth > 8

      if type.is_a?(::RBS::Types::Alias)
        builder = alias_builder or return type
        expanded = begin
          builder.expand_alias2(type.name, type.args)
        rescue StandardError
          nil
        end
        return expanded ? expanded_alias(expanded, depth + 1) : type
      end
      type.respond_to?(:map_type) ? type.map_type { expanded_alias(_1, depth + 1) } : type
    end

    #: () -> untyped
    def alias_builder
      @alias_builder ||= service.signature_services.values.first&.latest_builder
    end

    # A contextual record type can hide an untyped keyword value.
    #: (untyped) -> bool
    def literal_keyword_packet?(packet)
      return false unless packet&.type == :hash

      packet.children.all? do |pair|
        pair.type == :pair && pair.children.first.type == :sym &&
          %i[true false nil int str sym].include?(pair.children.last.type)
      end
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def untyped_argument?(node, typing)
      return false unless node.is_a?(::Parser::AST::Node)
      if %i[hash kwargs].include?(node.type)
        return node.children.any? do |child|
          next false unless child.is_a?(::Parser::AST::Node)

          child.type == :pair ? untyped_value?(child.children[1], typing) : untyped_argument?(child, typing)
        end
      end
      return true if node.type == :kwsplat && node.children.first&.type == :hash && !literal_keyword_packet?(node.children.first)
      return untyped_value?(node.children[0], typing) || untyped_members?(node.children[0], typing) if %i[splat kwsplat].include?(node.type)

      untyped_value?(node.type == :block_pass ? node.children[0] : node, typing)
    end

    # Whether a splatted value may hold an untyped member: the checker
    # matches each member against the parameter it may fill, and an untyped
    # one fits any overload, as `**options` of a `Hash[Symbol, untyped]`
    # fits a `status: ::Integer` keyword whatever the hash holds. A record
    # (`{ status: untyped }`), a tuple (`[untyped]`), and a union with such
    # an arm do the same, so the value counts as known only where its type
    # is an Array, a Hash, a record, a tuple, nil, or a union of them, with
    # no untyped anywhere in it. Any other type (an alias, an interface, a
    # class whose to_a or to_hash the checker reads) counts as unknown.
    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def untyped_members?(node, typing)
      !Project.known_splat?(typing.type_of(node: node))
    rescue Steep::Typing::UnknownNodeError
      false
    end

    # Whether a Steep type of a splatted value is fully known
    # (Project#untyped_members?).
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.known_splat?(type)
      return false if type.to_s.match?(/\buntyped\b/)

      case type
      when ::Steep::AST::Types::Union then type.types.all? { known_splat?(_1) }
      when ::Steep::AST::Types::Record, ::Steep::AST::Types::Tuple, ::Steep::AST::Types::Nil then true
      when ::Steep::AST::Types::Name::Instance then %w[::Array ::Hash].include?(type.name.to_s)
      else false
      end
    end

    # Whether Steep gave the value untyped. A node Steep kept no type for,
    # such as a literal in the keywords of a call, is not one.
    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> bool
    def untyped_value?(node, typing)
      typing.type_of(node: node).to_s == "untyped"
    rescue Steep::Typing::UnknownNodeError
      false
    end

    # @rbs node: untyped
    #: (untyped) -> [Integer, Integer]
    def place(node)
      expression = node.location.expression
      [expression.line, expression.column]
    end

    # @rbs root: untyped
    #: (untyped) -> Hash[untyped, untyped]
    def parents_of(root)
      # Parser's nodes compare by structure, so two equal calls in different
      # places would share one parent.
      parents = {} #: Hash[untyped, untyped]
      parents.compare_by_identity
      queue = [root].compact
      until queue.empty?
        node = queue.shift
        node.children.each do |child|
          next unless child.is_a?(::Parser::AST::Node)

          parents[child] = node
          queue << child
        end
      end
      parents
    end
  end
end
