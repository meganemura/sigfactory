# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "names/computed_names"
require_relative "parameters"
require_relative "results"
require_relative "trees"

module Sigfactory
  # What the texts say of the calls of an attribute writer that no call of it
  # shows. `Order.new(note: "x")` runs `note=`, and Active Model makes that name
  # of the hash's key, so a writer of such a class takes what every hash with
  # that key holds. `order.note += 1` and `order.note, x = pair` run it too, and
  # a checker may read neither as a call.
  #
  # A key stands in a text as a symbol, a string, or a label, which is why any
  # of them that spells the attribute keeps the writer open. Data has keys that
  # no text spells: a call that may hand such a hash to a record (FILLS) keeps
  # the writers of that record open, unless the checker says that the hash is
  # the parameters of a request, whose keys Action Controller takes only where
  # the text permits them by name.
  #
  # Pure: texts and calls in, reasons out. It knows Prism and nothing of Steep,
  # Rails, or files.
  class KeyedWriters
    # The methods of Active Record and Active Model that write each key of the
    # hash they are given, on the object or on one that they make.
    FILLS = /\A(?:new|create!?|create_or_find_by!?|find_or_(?:create|initialize)_by!?|first_or_(?:create|initialize)!?|update!?|build|(?:build|create)_\w+!?|assign_attributes|attributes=|from_json|authenticate_by|where!?|rewhere|create_with!?|with|set|\w+_attributes=)\z/ #: Regexp

    # Those of them that fill the object itself, or make one of its own class.
    # `build_box` and `create_box` make one of the class that an association
    # names.
    OWN_FILLS = /\A(?:new|create!?|create_or_find_by!?|find_or_(?:create|initialize)_by!?|update!?|assign_attributes|attributes=)\z/ #: Regexp

    # The calls by which a relation takes in a hash of its own parts, whose
    # `create_with` fills what it makes later. A Hash answers them too.
    MERGES = %i[merge merge!].freeze #: Array[Symbol]

    # The parts of a relation that such a hash may name, whose value fills it.
    PARTS = %w[create_with where].freeze #: Array[String]

    # The calls that hand each value on to the method whose name they take.
    FOLDS = %i[reduce inject].freeze #: Array[Symbol]

    # The calls that may put a key into the parameters of a request that no
    # `permit` spells, and the ones of them that change their receiver, which
    # another name may still give as parameters.
    ADDS = %i[merge merge! reverse_merge reverse_merge! with_defaults with_defaults! deep_merge deep_merge! []= store
              transform_keys transform_keys! deep_transform_keys deep_transform_keys!].freeze #: Array[Symbol]
    CHANGES = %w[merge! reverse_merge! with_defaults! deep_merge! []= store transform_keys! deep_transform_keys!].freeze #: Array[String]
    REQUEST = "::ActionController::Parameters" #: String

    # The classes and modules of Active Record and Active Model that a record,
    # its class, or a relation may be known by. The ones left out are no part
    # of any.
    LIBRARY = /::Active(?:Record|Model)::(?!ConnectionAdapters|Result\b|Migration|Schema|Errors?\b|\w+Error\b)\w/ #: Regexp

    # What Active Support gives to every call of its block on the object that
    # it yields, the ones of FILLS included.
    OPTIONED = :with_options #: Symbol

    # The calls that run a string as code.
    EVALS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # The classes above every class, and the types that may stand for any.
    ABOVE_ALL = %w[Object BasicObject Module Class].freeze #: Array[String]
    LOOSE_TYPE = /(?<![\w:])(?:self|instance|class|module|top)(?!\w)|::_\w+/ #: Regexp

    # A record of a model with an interface that sigfactory writes for that
    # model, which says how the record was made: still an object of the class.
    MADE = /(::[\w:]+) & \1::_(?:Unsaved|Record)\b/ #: Regexp

    # The calls that run at once the method that they are given the name of.
    RUNS = (ClosedWorld::SENDS + ClosedWorld::TRIES + ComputedNames::SENDERS.keys).to_set.freeze #: Set[Symbol]

    # The calls that take the name of a method for a later call, or give it
    # another name, so that the text around shows no value.
    HANDS = (ClosedWorld::METHOD_OBJECTS + ComputedNames::ENUMERATORS + ComputedNames::LISTED + %i[alias_method inject reduce]).to_set.freeze #: Set[Symbol]

    # The types of values that hold no key.
    PLAIN_TYPE = /\A(?:nil|true|false|bool|bot|void|:\w+[?!=]?|"[^"\\]*"|-?\d+|::(?:String|Symbol|Integer|Float|Rational|BigDecimal|NilClass|TrueClass|FalseClass|Time|Date|DateTime|Regexp|Range\[.*\])|::ActiveSupport::(?:TimeWithZone|Duration|SafeBuffer|StringInquirer)|::Arel::[\w:]+)\z/ #: Regexp

    # What a mock takes: `receive(:call).with(**row)` runs no Object#with.
    MOCKS = /\A(?:receive|receive_messages|have_\w+|expects?|stubs?|at_least|at_most|once|twice|times|never|exactly|on_queue|ordered)\z/ #: Regexp

    # The ones that take the name of one attribute.
    NAMED = %w[update_attribute update_attribute!].freeze #: Array[String]

    # Calls of a class body that name an attribute and write none.
    DECLARES = /\A(?:attr_(?:reader|writer|accessor)|public|private|protected|validates?
      |validates_(?:presence|absence|length|size|numericality|inclusion|exclusion|format|uniqueness|confirmation|acceptance|comparison)_of|validates_(?:associated|each|with)
      |(?:before|after|around)_(?:validation|save|create|update|destroy|action|enqueue|perform|deliver)|after_(?:initialize|find|touch|discard)
      |(?:before|after)_(?:commit|rollback)|after_(?:save|create|update|destroy|create_|update_|save_|destroy_)_?commit)\z/x #: Regexp

    # The options of such a call whose names are methods that it asks.
    ASKED = %w[if unless].freeze #: Array[String]

    # Calls on FactoryBot itself after which a factory still builds only the
    # classes that the `factory` calls name.
    MAKES = /\A(?:define|modify|(?:build|create|build_stubbed|attributes_for)(?:_list|_pair)?|generate(?:_list)?|lint|find_definitions|reload|rewind_sequences?|definition_file_paths=?)\z/ #: Regexp

    # The class that Active Record's own start from.
    RECORD = "ActiveRecord::Base" #: String

    # The classes of Ruby that a factory's own object stands on, so that a
    # method written there may run on it.
    BASES = %w[Object Kernel BasicObject].freeze #: Array[String]

    # What a chain on the parameters of a request may call after `permit`, which
    # adds no key that its own arguments do not spell.
    KEEPS = %i[except slice compact compact_blank to_h to_hash merge reverse_merge with_defaults].freeze #: Array[Symbol]

    # What leaves some pairs of a hash out by a block, and changes no key.
    SIFTS = %i[reject select filter].freeze #: Array[Symbol]

    # Those of KEEPS that take no other hash in.
    LESSENS = %i[except slice compact compact_blank].freeze #: Array[Symbol]

    # What the parameters of a request and the hashes made of them are, by the
    # last names of their classes and of all that stands above them.
    CARRIERS = %w[Parameters Hash HashWithIndifferentAccess Object BasicObject].freeze #: Array[String]

    # Libraries that write to an object of any class by the names a text spells.
    BUILDERS = /\b(?:FactoryBot|FactoryGirl|Fabricator|Fabricate|Machinist)\b/ #: Regexp

    # The first line of a script that another program than Ruby runs.
    SHELL = %r{\A#!(?!.*ruby).*\b(?:ba|da|z|k)?sh\b} #: Regexp

    # The builders beside FactoryBot, and what writes a local that no text shows.
    OTHERS = /\b(?:FactoryGirl|Fabricator|Fabricate|Machinist|local_variable_set)\b/ #: Regexp

    # Ruby's reader of a command line, which writes each option to the object
    # that `into:` names, of any class, and to no other one.
    OPTIONS = /\b(?:OptionParser|OptParse|optparse)\b/ #: Regexp

    # Its methods that take `into:`.
    PARSES = %w[order order! permute permute! parse parse! getopts].freeze #: Array[String]

    # The calls that may run it by another name.
    SENDS = %i[send __send__ public_send try try! call [] bind_call].freeze #: Array[Symbol]

    # The names that a text gives a method of its own.
    DEFINES = /(?:\bdef\s+(?:[\w:]+\.)?|\b(?:define_method|define_singleton_method|alias_method|alias)[\s(]+[:"']*)(\w+[?!=]?)/ #: Regexp

    # A call that gives an object, or its class, the methods of another one,
    # where a name among its arguments is one that fills a record or is not
    # written out.
    LENDS = /\A(?:delegate|def_(?:instance_|single_)?delegators?|(?:instance_|single_)?delegate)\z/ #: Regexp

    # The calls of RSpec, Capybara, and Active Support's tests whose text says
    # what a test is about, and is a key of nothing.
    DESCRIBES = %i[describe context feature scenario it specify example test].freeze #: Array[Symbol]

    # A name that a text gives where it lends every method.
    LENDS_ALL = %w[accepts_nested_attributes_for delegate_missing_to method_missing].freeze #: Array[String]

    # The classes of Ruby that hand every call to the object they hold.
    DELEGATORS = /\b(?:SimpleDelegator|Delegator|DelegateClass)\b/ #: Regexp

    # The classes of Ruby and Rails, as a superclass, whose `new` makes an
    # object of the class below.
    MAKERS = /\A(?:::)?(?:Struct\.new|Data\.define|Array\z|Hash\z|Set\z|String\z|Object\z|Exception\z|(?:Standard|Runtime|Argument)Error\z|Thread\z|Net::HTTP\z|(?:Action(?:Cable|Controller|Dispatch|Mailbox|Mailer|Text|View)|Active(?:Job|Model|Record|Storage|Support))::[\w:]+(?:\[[\d.]+\])?\z)/ #: Regexp

    # What takes the hash itself on the way of Active Record's `new`,
    # `create`, and `update`: a method of the app's under one of the names may add a key.
    HANDED = %w[initialize new create create! update update! assign_attributes attributes= _assign_attributes].freeze #: Array[String]

    # Text of a query whose list of columns names what a row holds.
    LISTS = /\A\s*(?:select\b|(?:insert|update|delete)\b.*\breturning\b)/im #: Regexp

    # Text that takes the Binding of a frame, through which other code reaches
    # a local by its name.
    BINDS = /\bbinding\b/ #: Regexp

    # The modules of Ruby and Rails that a class mixes in and that leave its
    # `new` as it is. What Forwardable defines is read by its calls.
    PLAIN = /\A(?:::)?(?:Comparable|Enumerable|Forwardable|SingleForwardable|Singleton|ERB::Util|Action(?:View|Dispatch|Controller|Text)::[\w:]+|Active(?:Model|Support|Record|Job|Storage)::[\w:]+|Rails\.application\.routes\.url_helpers)\z/ #: Regexp

    # Text that lets a request choose the keys.
    PERMITS_ANY = /\b(?:permit!|permit_all_parameters)/ #: Regexp

    # Text that gives a controller other parameters than the request's.
    GIVES_PARAMS = /
      @_params\b | \.params\s*=(?![=~]) | [:"']params=
      | \bparams\.(?:extend|singleton_class|define_singleton_method|instance_eval|instance_exec)\b
      | \b(?:define_method|define_singleton_method|alias_method)[\s(]+[:"']params\b | \balias\s+:?params\b
      | (?:\.|send[\s(]+:|send[\s(]*["'])attr(?:_reader|_accessor)?\b["']?[\s(,]+(?:[:"'][\w"']+,\s*)*[:"']params\b
    /x #: Regexp

    # What a library class above brings that writes no attribute from a hash.
    # Ruby, Active Support, pp, json, and debug mix the ones of the second
    # and third line into every object.
    QUIET = Set["BasicObject", "Object", "Kernel", "ActiveModel::Validations", "ActiveModel::Validations::HelperMethods", "ActiveSupport::Callbacks",
                "ActiveModel::Conversion", "ActiveModel::Naming", "ActiveSupport::Tryable", "ActiveSupport::ToJsonWithActiveSupportEncoder",
                "ActiveSupport::Dependencies::RequireDependency", "PP::ObjectMixin", "JSON::GeneratorMethods", "DEBUGGER__::TrapInterceptor"].freeze #: Set[String]

    # Stands for every constant, where a text assigns one by a value.
    ANY = "*" #: String

    # What Arel gives a condition by, for a query to take in place of a hash.
    CONDITIONS = %i[arel exists in not_in eq not_eq gt gteq lt lteq matches].freeze #: Array[Symbol]

    # The calls that make objects by the name of a factory: every argument but
    # the last is a name or a count.
    FACTORIES = /\A(?:build|create|build_stubbed|attributes_for)(?:_list|_pair)?\z/ #: Regexp

    # The iterators of Ruby, which run their block on the self around it.
    ITERATES = %i[each each_with_index each_with_object map flat_map filter_map select filter reject find detect any? all? none? sum sort_by min_by max_by
                  group_by partition each_slice each_cons to_h].freeze #: Array[Symbol]

    # Calls that run a block on an object that they are given, so that the class
    # around the block says nothing of its self.
    ELSEWHERE = %i[class_eval module_eval class_exec module_exec instance_eval instance_exec].freeze #: Array[Symbol]

    # A call in the texts, by its path, line, and name.
    # @rbs!
    #   type place = [String, Integer, String]

    # @rbs @words: Hash[String, String]
    # @rbs @swapped: Hash[String, String]
    # @rbs @written: Hash[String, Array[place]]
    # @rbs @counts: Hash[place, Integer]
    # @rbs @fills: Hash[place, String?] -- with the class the call stands in, nil where the text does not say one
    # @rbs @nesting: Array[String]
    # @rbs @builders: Hash[String, Set[String]]
    # @rbs @sent_builders: Hash[place, Set[String]]
    # @rbs @around: String?
    # @rbs @modules: Set[String]
    # @rbs @mixed: Set[String]
    # @rbs @permits: String?
    # @rbs @given_params: String?
    # @rbs @adrift: Set[Prism::Node] -- the defs in a block, which may stand in a class that a call makes
    # @rbs @loose_requests: Set[place] -- the calls in those
    # @rbs @defines: Hash[String, Integer] -- how often the texts define each name
    # @rbs @answers: Hash[String, Set[String]]
    # @rbs @builds: bool
    # @rbs @defined: Set[String]
    # @rbs @built: Array[String]? -- the names that the factories build by, nil where a text does not show them all
    # @rbs @inside: bool -- in a method of a class of the app, outside every block
    # @rbs @other_names: Hash[String, Set[String]]
    # @rbs @assigned: Set[String]
    # @rbs @records: bool -- a factory takes a record that an association gives
    # @rbs @nested: Set[String]? -- the last names of the classes whose hash writes to another record too, nil where a text does not show them
    # @rbs @supers: Hash[String, Set[String]] -- the last names of the classes, each with those of the classes written above it
    # @rbs @sure: Set[place] -- the calls that hand on a key that no text spells, whatever the checker says of the types
    # @rbs @shaped: Hash[place, Array[Regexp]] -- what the keys that a call joins from parts look like, where it has no other unspelled key
    # @rbs @handed: String? -- a place that hands on the name of a call of FILLS
    # @rbs @swaps: String? -- a call of Object#with whose keys no text spells
    # @rbs @merged: Array[[place, String?]] -- the calls of MERGES with keys no text spells, each with the class it stands in
    # @rbs @added: Array[place] -- the calls of ADDS with keys no text spells
    # @rbs @open_requests: String?
    # @rbs @over: Hash[Array[String], Set[String]]
    # @rbs @shells: Set[String] -- the scripts of a shell, which Ruby cannot read, so that `set -e` there is no call
    # @rbs @linked: Set[String] -- the associations that give one record, and that no text defines a method for
    # @rbs @ones: Hash[String, Set[String]] -- the class of the record that each association of one record gives, by the association's name, "" where the text does not say
    # @rbs @asked: Hash[place, String] -- the constant that the call is written on
    # @rbs @selves: Set[place] -- those of them that are written on self in a method of that class
    # @rbs @scope: Prism::Node?
    # @rbs @locals: Hash[Prism::Node, Hash[String, bool]]
    # @rbs @iterated: Prism::Node? -- the block of the last iterator, which runs on the self around it
    # @rbs @defs: Hash[String, Array[Prism::DefNode]]
    # @rbs @lasts: ^(String, Integer) -> bool
    # @rbs @reading: String -- the file whose defs are read
    # @rbs @fleeting: Hash[Prism::Node, bool] -- the defs that another method may replace while the app runs
    # @rbs @pairs: Hash[String, Array[Prism::Node]] -- what the texts give each key and each factory's block of the name
    # @rbs @given: Hash[Prism::Node, Prism::CallNode] -- the arguments of the calls that fill a record, each with the call
    # @rbs @starts: Set[String]? -- the last names of the classes with a method of their own that takes the hash (HANDED), nil where a text may give any class one
    # @rbs @owners: Hash[Prism::Node, String] -- the class whose statement a def of an instance stands in
    # @rbs @evaluated: Hash[Prism::Node, bool] -- the calls on the evaluator of a factory for a name of its own
    # @rbs @spells: Hash[String, Integer] -- how often the texts spell a name as a symbol or a string
    # @rbs @framed: bool
    # @rbs @stated: Hash[String, Set[String]] -- the classes and modules that the texts open, by their last names
    # @rbs @lent: Set[String] -- the last names of the classes that mix in a module of a library's
    # @rbs @mixes: Array[[String, String]] -- the classes, each with a module that it mixes in
    # @rbs @homes: Set[Prism::Node] -- those of them that a method of the class around them calls on self
    # @rbs @open: Array[[place, String?, Prism::CallNode, Prism::Node?]] -- those calls, each with the class and the method around it
    # @rbs @writer_inits: Set[String] -- library classes whose initialize only calls writers for the keys given
    # @rbs @lends_own: Set[String] -- classes whose own body calls a LENDS_ALL macro or defines method_missing
    # @rbs @call_keys: Hash[place, Set[String]] -- literal keyword names written at each call site (nil if unspelled key present)
    # @rbs @unspelled_call: Set[place] -- calls that pass a hash whose keys are not all spelled out
    # @rbs @unsafe_inits: String? -- reason an init-only call cannot be proven by key matching alone
    # @rbs @own_new_defs: Set[String] -- classes that define their own singleton `new`
    # @rbs @any_mixes: Set[String] -- classes that include/prepend/extend any module
    # @rbs @explicit_object_only: Set[String] -- classes with no superclass or literally Object
    # @rbs @class_new_bases: Set[String] -- classes passed to `Class.new(Base)`
    # @rbs @non_plain_supers: Set[String] -- classes with any superclass other than Object

    # mixed names each module that the booted app mixes into something. A
    # module that is not one of them may still be put into any class. answers
    # gives, for a controller of the booted app, the methods that a def of the
    # app answers there. lasting says of a def, by its path and line, that
    # nothing puts another method in its place while the app runs.
    # @rbs texts: Hash[String, String]
    # @rbs mixed: Set[String]
    # @rbs answers: Hash[String, Set[String]]
    # @rbs lasting: ^(String, Integer) -> bool
    # @rbs writer_inits: Set[String]
    #: (Hash[String, String], ?mixed: Set[String], ?answers: Hash[String, Set[String]], ?lasting: ^(String, Integer) -> bool, ?writer_inits: Set[String]) -> void
    def initialize(texts, mixed: Set.new, answers: {}, lasting: ->(_path, _line) { true }, writer_inits: Set.new)
      @mixed = mixed
      @answers = answers
      @writer_inits = writer_inits
      @lends_own = Set.new
      @call_keys = {}
      @unspelled_call = Set.new
      @unsafe_inits = nil
      @own_new_defs = Set.new
      @any_mixes = Set.new
      @explicit_object_only = Set.new
      @class_new_bases = Set.new
      @non_plain_supers = Set.new
      @modules = Set.new
      @words = {}
      @swapped = {}
      @written = {}
      @counts = Hash.new(0)
      @sure = Set.new
      @shaped = {}
      @handed = nil
      @swaps = nil
      @fills = {}
      @builders = {}
      @sent_builders = {}
      @merged = []
      @added = []
      @open_requests = nil
      @over = {}
      @nesting = []
      @around = nil
      @permits = texts.find { |_, text| text.match?(PERMITS_ANY) }&.first
      @given_params = texts.find { |_, text| text.match?(GIVES_PARAMS) }&.first
      @adrift = Set.new.compare_by_identity
      @loose_requests = Set.new
      @shells = Set.new
      trees = texts.map do |path, text|
        parsed = Trees.parse(text)
        @shells << path if text.match?(SHELL) && !parsed.errors.empty?
        [path, parsed.value]
      end #: Array[[String, Prism::ProgramNode]]
      optioned = texts.any? { |_, text| text.match?(OPTIONS) } && trees.any? { |_, tree| into?(tree) }
      @builds = optioned || texts.any? { |_, text| text.match?(BUILDERS) }
      @defines = texts.values.flat_map { |text| text.scan(DEFINES).flatten }.tally
      @defined = @defines.keys.to_set
      @other_names = {}
      @assigned = Set.new
      @assigned << ANY if texts.any? { |_, text| text.match?(/[:"'](?:const_set|stub_const)\b/) }
      @inside = false
      @built = optioned || texts.any? { |_, text| text.match?(OTHERS) } ? nil : []
      @records = false
      @nested = Set.new
      @supers = {}
      @asked = {}
      @selves = Set.new
      @scope = nil
      @iterated = nil
      locals = {} #: Hash[Prism::Node, Hash[String, bool]]
      @locals = locals.compare_by_identity
      given = {} #: Hash[Prism::Node, Prism::CallNode]
      @given = given.compare_by_identity
      owners = {} #: Hash[Prism::Node, String]
      @owners = owners.compare_by_identity
      evaluated = {} #: Hash[Prism::Node, bool]
      @evaluated = evaluated.compare_by_identity
      @starts = Set.new
      @spells = Hash.new(0)
      @framed = false
      @stated = {}
      @lent = Set.new
      @mixes = []
      @pairs = {}
      @open = []
      @homes = Set.new.compare_by_identity
      @defs = {}
      fleeting = {} #: Hash[Prism::Node, bool]
      @fleeting = fleeting.compare_by_identity
      @lasts = lasting
      trees.each do |path, tree|
        @reading = path
        defs(tree, [])
      end
      @ones = ones(texts, trees)
      @linked = Set.new(texts.values.flat_map { |text| text.scan(/\b(?:belongs_to|has_one)[\s(]+:(\w+)/).flatten }) - @defined
      trees.each do |path, tree|
        @scope = tree
        read(tree, path)
      end
      own = @modules.to_set { _1.split("::").last.to_s }
      @mixes.each { |name, mixed| @lent << name unless own.include?(mixed.split("::").last.to_s) || mixed.match?(PLAIN) }
      @open.each do |place, around, node, scope|
        @scope = scope
        record_call_keys(place, around, node) unless @writer_inits.empty?
        filled(place, around, node)
      end
    end

    # The methods with a reason where one is a writer that a call the checker
    # does not show may run. around gives, for each writer, what
    # stands above the classes that hold it, outside the app and in it, and
    # nothing for a writer of a class itself, which no hash reaches.
    # @rbs methods: Array[Parameters::Method]
    # @rbs calls: Array[Parameters::Call]
    # @rbs around: Hash[[String, String], [Array[String], Array[String]]]
    #: (Array[Parameters::Method], Array[Parameters::Call], Hash[[String, String], [Array[String], Array[String]]]) -> Array[Parameters::Method]
    def opened(methods, calls, around)

      return methods if methods.none? { _1.open.nil? && _1.name.end_with?("=") }

      places = calls.group_by { |call| [call.path, call.line, call.name] } #: Hash[place, Array[Parameters::Call]]
      @open_requests = @permits || @given_params || @added.find { |at| adds?(at, places) }&.first
      methods.map do |method|
        next method if method.open || !method.name.end_with?("=")

        above, family = around.fetch([method.owner, method.name])
        reason = why(Parameters.called_as(method), above, family, places)
        reason ? method.with(open: reason) : method
      end
    end

    # A reader can have several independent calls supplying unknown keys.
    # Reuse the receiver and shape checks of the writer rule for each.
    #: (Array[Parameters::Method], Array[Parameters::Call], Hash[[String, String], [Array[String], Array[String]]]) -> Hash[[String, String], Array[String]]
    def fillings(methods, calls, around)
      places = calls.group_by { |call| [call.path, call.line, call.name] } #: Hash[place, Array[Parameters::Call]]
      found = {} #: Hash[[String, String], Array[String]]
      methods.each do |method|
        next if method.open || !method.name.end_with?("=")

        above, family = around.fetch([method.owner, method.name])
        word = Parameters.called_as(method).delete_suffix("=")
        record = !above.all? { QUIET.include?(_1) }
        next unless record || builds?(family)

        sites = @fills.keys.select { |at| !@shaped.fetch(at, nil)&.none? { _1.match?(word) } && fills?(at, above, family, places) }
        @merged.each { |at, body| sites << at if record && merges?(at, body, above, family, places) }
        found[[method.owner, "@#{word}"]] = sites.uniq.map { |at| "the call of #{at[2]} at #{at[0]}:#{at[1]} may hand it a hash whose keys no text spells" }
      end
      found
    end

    # Why a call that the checker does not show may run the writer, nil where
    # none may. above names what the classes that hold the writer inherit from
    # and mix in outside the app, and family the app's classes whose objects or
    # whose own methods may stand for them.
    # @rbs writer: String
    # @rbs above: Array[String]
    # @rbs family: Array[String]
    # @rbs calls: Hash[place, Array[Parameters::Call]]
    #: (String, Array[String], Array[String], Hash[place, Array[Parameters::Call]]) -> String?
    def why(writer, above, family, calls)
      word = writer.delete_suffix("=")
      # Two writes on one line, one of them unsaid, look alike but for their
      # number.
      place = @written.fetch(writer, []).find { |at| calls.fetch(at) { [] }.reject { _1.arguments.empty? }.size < @counts[at] }
      return "the write at #{place[0]}:#{place[1]} calls #{writer}, and the checker gives no type of what it passes" if place

      record = !above.all? { QUIET.include?(_1) }
      init_only = !@writer_inits.empty? && above.any? { @writer_inits.include?(_1) } && above.all? { QUIET.include?(_1) || @writer_inits.include?(_1) }
      keyed = record || builds?(family)
      spelled = @swapped[word] || (@words[word] if keyed && !init_only)
      return "a hash may hand it to #{writer} by the name at #{spelled}" if spelled
      return "#{@swaps} may hand it to #{writer} by a key that no text spells" if @swaps
      return unless keyed
      return "#{@handed} hands on the name of a method that fills an object from a hash" if @handed

      if init_only
        return "#{@unsafe_inits} may call #{writer}" if @unsafe_inits

        hit = @call_keys.find do |at, keys|
          next false unless keys.include?(word) || @unspelled_call.include?(at)

          init_call_reaches?(at, above, family, calls)
        end&.first
        return "the call of #{hit[2]} at #{hit[0]}:#{hit[1]} may hand #{word} to #{writer}" if hit
      end

      filled = @fills.each_key.find { |at| @shaped.fetch(at, nil)&.none? { _1.match?(word) } ? false : fills?(at, above, family, calls) }
      filled ||= @merged.find { |at, around| record && merges?(at, around, above, family, calls) }&.first
      "the call of #{filled[2]} at #{filled[0]}:#{filled[1]} may hand it a hash whose keys no text spells" if filled
    end

    private

    # Whether the call may put a key that no text spells into the parameters of
    # a request. A call that gives new ones on a value of no known type gives
    # another such value, which holds its keys in doubt already.
    # @rbs place: place
    # @rbs calls: Hash[place, Array[Parameters::Call]]
    #: (place, Hash[place, Array[Parameters::Call]]) -> bool
    def adds?(place, calls)
      changes = CHANGES.include?(place[2])
      rows = calls.fetch(place) { return changes }
      rows.any? do |call|
        type = call.receiver_type.to_s
        type.include?(REQUEST) || (changes && (type.empty? || type.match?(/\buntyped\b/) || type.match?(LOOSE_TYPE)))
      end
    end

    # Whether the text may give Ruby's reader of a command line an object to
    # write to: a call spells the keyword, or one that may run a method of the
    # reader takes keywords that the text does not spell, or the text gives such
    # a method a second name or a body that calls the first.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def into?(node)
      case node
      when Prism::AliasMethodNode then return true if PARSES.any? { node.old_name.slice.delete_prefix(":") == _1 }
      when Prism::DefNode then return true if PARSES.include?(node.name.to_s) && node.slice.match?(/\bsuper\b/)
      when Prism::CallNode
        given = node.arguments&.arguments || []
        return true if node.name == :alias_method && given.any? { !name?(_1) || PARSES.include?(_1.slice.delete(":\"'")) }

        runs = PARSES.include?(node.name.to_s) || SENDS.include?(node.name)
        return true if given.any? { |one| into_keyword?(one, runs) }
      end
      node.compact_child_nodes.any? { into?(_1) }
    end

    # Whether the call is on the class around it, on an object of it, or on
    # one of a class below: it stands in a method of the class, and in no block
    # that another method may run on another object.
    # @rbs receiver: Prism::Node?
    #: (Prism::Node?) -> bool
    def home?(receiver)
      return false unless @inside && @around && (receiver.nil? || receiver.is_a?(Prism::SelfNode))

      (scope = @scope).is_a?(Prism::DefNode) && (scope.receiver.nil? || scope.receiver.is_a?(Prism::SelfNode)) && !@adrift.include?(scope)
    end

    # @rbs argument: Prism::Node
    # @rbs runs: bool -- whether the call may run a method of the reader
    #: (Prism::Node, bool) -> bool
    def into_keyword?(argument, runs)
      return runs if argument.is_a?(Prism::ForwardingArgumentsNode)

      argument.is_a?(Prism::KeywordHashNode) && argument.elements.any? do |pair|
        key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
        key.is_a?(Prism::SymbolNode) ? key.unescaped == "into" : runs
      end
    end

    # Whether a builder may make an object of the family. FactoryBot makes the
    # class that the name of a factory spells, or the one that `class:` names.
    # @rbs family: Array[String]
    #: (Array[String]) -> bool
    def builds?(family)
      return false unless @builds
      return true if @built.nil?

      built = @built || []

      parts = family.flat_map { [_1, _1.split("::").last.to_s] }.map { plain(_1) }
      built.any? { |name| assigned?(name) || parts.include?(plain(name)) || parts.include?(plain(name.split("::").last.to_s)) }
    end

    # Whether the value is a literal, which is no class.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def data?(node)
      case node
      when Prism::CallNode then node.name == :freeze && data?(node.receiver)
      when Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::RegularExpressionNode,
           Prism::InterpolatedRegularExpressionNode, Prism::RangeNode, Prism::ArrayNode, Prism::HashNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode then true
      else false
      end
    end

    # Whether a text assigns a constant that the name may read, or that it reads
    # on its way, so that the name says nothing of the class.
    # @rbs name: String
    #: (String) -> bool
    def assigned?(name)
      name = plain(name)
      first = name.split("::").first
      @assigned.any? { |each| each == ANY || "::#{plain(each)}".end_with?("::#{name}") || plain(each).split("::").last == first }
    end

    # A class's name as FactoryBot's camelize could spell it.
    # @rbs name: String
    #: (String) -> String
    def plain(name) = name.delete_prefix("::").gsub("/", "::").delete("_").downcase

    # Whether a `new(...)` call site recorded for writer-initializer matching
    # can construct an object of `family` (ignoring whether its keywords are
    # spelled out, because spelled keys already matched `word`).
    # @rbs place: place
    # @rbs above: Array[String]
    # @rbs family: Array[String]
    # @rbs calls: Hash[place, Array[Parameters::Call]]
    #: (place, Array[String], Array[String], Hash[place, Array[Parameters::Call]]) -> bool
    def init_call_reaches?(place, above, family, calls)
      asked = @asked[place]
      kin = @selves.include?(place) ? over(family) + family : family
      if asked && plain_constructor?(asked, self_call: @selves.include?(place)) && kin.none? { _1.split("::").last == asked.split("::").last }
        return false
      end
      if asked && own_new?(asked) && !nested?(asked.split("::").last.to_s) && kin.none? { _1.split("::").last == asked.split("::").last }
        return false
      end

      calls.fetch(place) { return true }.any? do |call|
        call.kind != "typed" || on?(call, @fills[place], above, family)
      end
    end

    # Whether the call may give a hash of unknown keys to an object of the
    # family. A call with no answer of the checker may.
    # @rbs place: place
    # @rbs above: Array[String]
    # @rbs family: Array[String]
    # @rbs calls: Hash[place, Array[Parameters::Call]]
    #: (place, Array[String], Array[String], Hash[place, Array[Parameters::Call]]) -> bool
    def fills?(place, above, family, calls)
      asked = @asked[place]
      return own?(@fills[place], family) if place[2] == "super"
      # Self may be a class below the one around the call.
      kin = @selves.include?(place) ? over(family) + family : family
      if asked && place[2] == "new" && plain_constructor?(asked, self_call: @selves.include?(place)) && kin.none? { _1.split("::").last == asked.split("::").last }
        return false
      end
      return false if asked && own_new?(asked) && !nested?(asked.split("::").last.to_s) && kin.none? { _1.split("::").last == asked.split("::").last }

      calls.fetch(place) { return true }.any? do |call|
        next false unless call.kind != "typed" || makes?(place[2], family) || sent_builder?(place, call, family) || on?(call, @fills[place], above, family)

        next true if @sure.include?(place)

        given = [*call.arguments.map(&:last), *call.keywords.values_at("**").compact, call.spread].compact
        # The checkers take self in the block of Class.new for the object
        # around, and so its `params` for the one of a controller.
        given.any? { hash?(_1) || (_1.include?(REQUEST) && @loose_requests.include?(place)) }
      end
    end

    # Whether the call may put a hash of unknown keys into a relation of the
    # family. A receiver that the checker gives another class is a Hash or the
    # like, which keeps what it takes to itself.
    # @rbs place: place
    # @rbs around: String?
    # @rbs above: Array[String]
    # @rbs family: Array[String]
    # @rbs calls: Hash[place, Array[Parameters::Call]]
    #: (place, String?, Array[String], Array[String], Hash[place, Array[Parameters::Call]]) -> bool
    def merges?(place, around, above, family, calls)
      calls.fetch(place) { return true }.any? do |call|
        next false if call.kind == "typed" && (Results.arms(call.receiver_type.to_s).all? { _1.match?(/\A(?:::Hash\[|\{)/) } || !on?(call, around, above, family))
        next true if @sure.include?(place)

        [*call.arguments.map(&:last), *call.keywords.values_at("**").compact, call.spread].compact.any? { hash?(_1) }
      end
    end

    # With send the checker names the dispatcher and the class of the
    # parent. The generated builder writes a record on the other side.
    # @rbs place: place
    # @rbs call: Parameters::Call
    # @rbs family: Array[String]
    #: (place, Parameters::Call, Array[String]) -> bool
    def sent_builder?(place, call, family)
      names = @sent_builders[place] or return false
      return true if names.any? { makes?(_1, family) }

      return false unless names.include?("")

      owner = call.receiver_type&.delete_prefix("::") || @fills[place]
      !owner.nil? && !!@builders[owner]&.any? { makes?("build_#{_1}", family) }
    end

    # Whether the call may make a record of the family for an association, as
    # `build_box` does: what it is called on is of another class.
    # @rbs name: String
    # @rbs family: Array[String]
    #: (String, Array[String]) -> bool
    def makes?(name, family)
      one = name[/\A(?:build|create)_(\w+?)!?\z/, 1] or return false
      made = [*@ones[one], *@ones[""]]
      kin = (family + over(family).to_a).to_set { plain(_1.split("::").last.to_s) }
      made.any? { |klass| klass.empty? || kin.include?(plain(klass.split("::").last.to_s)) }
    end

    # The classes that the associations of one record give, by the names of
    # those. A name that a text computes stands under "".
    # @rbs texts: Hash[String, String]
    # @rbs trees: Array[[String, Prism::ProgramNode]]
    #: (Hash[String, String], Array[[String, Prism::ProgramNode]]) -> Hash[String, Set[String]]
    def ones(texts, trees)
      found = {} #: Hash[String, Set[String]]
      asked = trees.select { |path, _| texts.fetch(path, "").match?(/\b(?:belongs_to|has_one)\b/) }
      asked.each do |_, tree|
        # `with_options(class_name: "Box") { has_one :lid }` hands its options
        # to the calls of its block.
        lent = calls_in(tree).select { _1.name == :with_options }.flat_map { |call| calls_in(call.block) }.to_set
        calls_in(tree).each do |call|
          next unless %i[belongs_to has_one].include?(call.name) && (first = call.arguments&.arguments&.first)

          name = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : ""
          (found[name] ||= Set.new) << (lent.include?(call) ? "" : given_class(call, name))
        end
      end
      found
    end

    # The class that the association names, by its own name where its options
    # are written out and none names another, "" where the text does not say.
    # @rbs call: Prism::CallNode
    # @rbs name: String
    #: (Prism::CallNode, String) -> String
    def given_class(call, name)
      last = call.arguments&.arguments&.last
      options = last.is_a?(Prism::KeywordHashNode) ? last.elements : [] #: Array[Prism::AssocNode | Prism::AssocSplatNode]
      keys = options.to_h { |pair| [pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) ? key.unescaped : "", pair] }
      return "" if !call.receiver.nil? || keys.key?("") || keys.key?("polymorphic")

      given = keys["class_name"] or return name
      value = given.value if given.is_a?(Prism::AssocNode)
      value.is_a?(Prism::StringNode) ? value.unescaped : ""
    end

    # Whether the receiver may be of the family. A call with no receiver is on
    # the class around it, or on an object of it.
    # @rbs call: Parameters::Call
    # @rbs around: String?
    # @rbs above: Array[String]
    # @rbs family: Array[String]
    #: (Parameters::Call, String?, Array[String], Array[String]) -> bool
    def on?(call, around, above, family)
      return own?(around, family) if [nil, "self"].include?(call.receiver)

      type = call.receiver_type.to_s.gsub(MADE, '\1')
      return true if type.empty? || type.match?(/\buntyped\b/) || type.match?(LOOSE_TYPE) || type.match?(LIBRARY)

      names = type.scan(/[\w:]+/).map { _1.to_s.delete_prefix("::")[/\A(.+?)(?:::(?:ActiveRecord_\w+|ClassMethods))?\z/, 1].to_s }
      names.any? { over(family).include?(_1) || above.include?(_1) } ||
        type.scan(/\w+/).any? { nested?(_1.to_s) } || family.any? { type.match?(/::#{Regexp.escape(_1)}(?!\w)/) }
    end

    # The names of the classes above the family, whose own value may be one of
    # the classes below, as each of `ApplicationRecord.subclasses` is.
    # @rbs family: Array[String]
    #: (Array[String]) -> Set[String]
    def over(family)
      @over[family] ||= begin
        found = Set.new(ABOVE_ALL + [RECORD])
        queue = family.map { _1.split("::").last.to_s }
        queue.each { |name| @supers.fetch(name, []).each { |above| queue << above.split("::").last.to_s if found.add?(above) } }
        names = found.flat_map { |name| [name, *@stated.fetch(name, [])] } #: Array[String]
        names.to_set
      end
    end

    # Whether self in the class may be of the family.
    # @rbs around: String?
    # @rbs family: Array[String]
    #: (String?, Array[String]) -> bool
    def own?(around, family)
      # A class opened through a second constant may be the very record
      # whose writer is in question, even when its name is different.
      around.nil? || second_name?(around, family) || nested?(around.split("::").last.to_s) || family.include?(around) || (@modules.include?(around) && !@mixed.include?(around))
    end

    # A direct second name of a known record does not put a writer
    # of an unrelated record in reach. A computed or reassigned name may.
    # @rbs name: String
    # @rbs family: Array[String]
    #: (String, Array[String]) -> bool
    def second_name?(name, family)
      targets = @other_names[name] or return false
      targets.any? { |target| target.empty? || !record_class?(target) || family.any? { _1.split("::").last == target } || nested?(target) }
    end

    # @rbs name: String
    # @rbs value: Prism::Node?
    #: (String, ?Prism::Node?) -> void
    def assign(name, value = nil)
      @assigned << name
      target = value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantPathNode) ? value.slice.delete_prefix("::") : ""
      (@other_names[name] ||= Set.new) << target.split("::").last.to_s
    end

    # Whether a hash given to an object of the class writes to other records
    # too, by the attributes that it nests.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> bool
    def nested?(name, seen = [])
      return true if (nested = @nested).nil?
      return false if nested.empty? || seen.include?(name)

      nested.include?(name) || @supers.fetch(name, []).any? { nested?(_1, seen + [name]) }
    end

    # Whether the texts show that the constant is a class of records: every
    # statement of a class of the name has a superclass, and each leads to
    # Active Record's.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> bool
    def record_class?(name, seen = [])
      return false if seen.empty? && assigned?(name)

      last = name.split("::").last.to_s
      above = @supers.fetch(last, [])
      !seen.include?(last) && above.any? && above.all? { _1 == RECORD || record_class?(_1, seen + [last]) }
    end

    # Whether a class is a plain non-record class whose initialize methods only
    # exist locally and do not delegate, use dynamic dispatch, or fill records.
    # This holds even when an unrelated module elsewhere uses method_missing.
    # @rbs name: String
    # @rbs self_call: bool
    # @rbs seen: Set[String]
    #: (String, ?self_call: bool, ?seen: Set[String]) -> bool
    def plain_constructor?(name, self_call: false, seen: Set.new)
      return false if assigned?(name)

      last = name.split("::").last.to_s
      return false if last.empty? || seen.include?(last) || @lends_own.include?(last) || @lent.include?(last)
      return false if @own_new_defs.include?(last) || @any_mixes.include?(last) || @non_plain_supers.include?(last)
      return false unless @explicit_object_only.include?(last)

      above = @supers.fetch(last, nil)
      return false if above.nil? || above.empty? || !above.all? { _1 == "" }

      # For a bare `new(**row)` inside a class, subclasses could override initialize.
      return false if self_call && (@class_new_bases.include?(last) || @supers.any? { |sub, parents| sub != last && parents.include?(last) })

      return false if @starts.nil?

      next_seen = seen | [last]
      inits = (@defs["initialize"] || []).select { |m| @owners[m]&.split("::")&.last == last }
      return false if inits.empty? || inits.any? { @fleeting[_1] }

      inits.all? { plain_initializer_body?(_1.parameters) && plain_initializer_body?(_1.body) } && above.all? { _1.empty? || plain_constructor?(_1, self_call: false, seen: next_seen) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def plain_initializer_body?(node)
      return true unless node

      stack = [node] #: Array[Prism::Node]
      while (cur = stack.pop)
        case cur
        when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::AliasMethodNode,
             Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          return false
        when Prism::CallNode
          return false if cur.name.match?(FILLS) || RUNS.include?(cur.name) || EVALS.include?(cur.name) ||
                          %i[instance_variable_set public_send send __send__ instance_exec class_exec module_exec method public_method instance_method bind_call define_method define_singleton_method].include?(cur.name)
        end
        cur.compact_child_nodes.each { stack << _1 }
      end
      true
    end

    # Whether a call on the constant makes and fills objects of that class
    # alone. A class that no text opens is a library's, which knows no record
    # of the app. One of the app's does where the texts show all that stands
    # above it, but for Active Record: a library's class or module may hand
    # `new` on, and what the class itself hands on is nested?.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> bool
    def own_new?(name, seen = [])
      return false if seen.empty? && assigned?(name)

      last = name.split("::").last.to_s
      written = @stated.fetch(last, []).any? { "::#{_1}".end_with?("::#{name.delete_prefix("::")}") }
      return true if seen.empty? && !written

      above = @supers.fetch(last, nil)
      !above.nil? && !seen.include?(last) && !@lent.include?(last) && above.all? { ["", RECORD].include?(_1) || own_new?(_1, seen + [last]) }
    end

    # @rbs type: String
    #: (String) -> bool
    def hash?(type)
      return true if @open_requests && type.include?(REQUEST)

      Results.arms(type).any? { !_1.match?(PLAIN_TYPE) && !keyless?(_1) }
    end

    # Whether the type is a list of values that hold no key, or a class that
    # answers no `each_pair`, which Active Model asks of what it is given.
    # @rbs type: String
    #: (String) -> bool
    def keyless?(type)
      return true if type == REQUEST
      return !hash?(type.delete_prefix("::Array[").delete_suffix("]")) if type.match?(/\A::Array\[[^\[\]]*\]\z/)

      name = type[/\A::([A-Z][\w:]*)\z/, 1] or return false
      name = name[/\A(.+)::ActiveRecord_\w+\z/, 1] || name
      @stated.fetch(name.split("::").last.to_s, []).any? { _1 == name } && !@defined.include?("each_pair") && !@defined.include?("method_missing") && !@words.key?("each_pair") && !@words.key?("method_missing") &&
        !@supers.fetch(name.split("::").last.to_s, []).any? { _1.match?(/Hash|Delegat|Struct/) }
    end

    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> void
    def read(node, path)
      line = node.location.start_line
      place = "#{path}:#{line}"
      @counts[[path, line, node.name.to_s]] += 1 if node.is_a?(Prism::CallNode) && node.attribute_write?
      case node
      when Prism::SymbolNode, Prism::StringNode
        text = node.unescaped
        @words[text] ||= place
        # Active Record puts the parts `size(1i)` and `size(2i)` together.
        @words[text[/\A[^(]*/].to_s] ||= place if text.include?("(")
        @spells[text] += 1
        @permits ||= path if text == "permit"
        @nested = nil if LENDS_ALL.any? { text.include?(_1) }
      when Prism::AssocNode
        key = node.key
        (@pairs[key.unescaped] ||= []) << node.value if key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)
      when Prism::CallTargetNode then written(node.name, path, line)
      when Prism::SuperNode
        above(path, line) unless (node.arguments&.arguments || []).all? { spelled?(_1) || passed?(_1) }
        @unsafe_inits ||= "super at #{place}" unless @writer_inits.empty?
      when Prism::ForwardingSuperNode
        above(path, line) unless passes?
        @unsafe_inits ||= "super at #{place}" unless @writer_inits.empty?
      when Prism::AliasMethodNode then @handed ||= "the alias at #{place}" if fills_name?(node.old_name)
      when Prism::BlockArgumentNode
        expression = node.expression
        @handed ||= "the block at #{place}" if expression.is_a?(Prism::SymbolNode) && fills_name?(expression) && !@iterated.equal?(node)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then written(node.write_name, path, line)
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode, Prism::IndexTargetNode
        @added << [path, line, "[]="] unless (node.arguments&.arguments || []).all? { name?(_1) }
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode
        assign([*@nesting, node.name].join("::"), node.value) unless data?(node.value) || struct?(node.value)
      when Prism::ConstantTargetNode, Prism::ConstantOperatorWriteNode then assign([*@nesting, node.name].join("::"))
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        assign(node.target.slice.delete_prefix("::"), node.is_a?(Prism::ConstantPathOperatorWriteNode) ? nil : node.value)
      when Prism::ConstantPathTargetNode then assign(node.slice.delete_prefix("::"))
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        # A constant of FactoryBot's, or FactoryBot itself handed on, may reach
        # what makes its objects.
        @built = nil if node.slice.match?(/\bFactoryBot\b/) && !node.slice.match?(/\A(?:::)?FactoryBot::Syntax::Methods\z/)
        return
      when Prism::CallNode
        lent(node)
        if %i[include extend prepend].include?(node.name) && node.receiver.nil? && !@nesting.empty?
          last_name = @nesting.last.to_s.split("::").last.to_s
          @any_mixes << last_name
          (node.arguments&.arguments || []).each { @mixes << [last_name, _1.slice] }
        elsif %i[include extend prepend].include?(node.name) && node.receiver
          @any_mixes << node.receiver.slice.delete_prefix("::").split("::").last.to_s
        end
        if node.name == :new && node.receiver&.slice&.delete_prefix("::") == "Class"
          first = node.arguments&.arguments&.first
          @class_new_bases << first.slice.delete_prefix("::").split("::").last.to_s if first.is_a?(Prism::ConstantReadNode) || first.is_a?(Prism::ConstantPathNode)
        end
        if !@writer_inits.empty? && %i[send public_send __send__ try try!].include?(node.name)
          first = node.arguments&.arguments&.first
          if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
            @unsafe_inits ||= "#{node.name} at #{place}" if %w[new initialize].include?(first.unescaped)
          else
            @unsafe_inits ||= "#{node.name} at #{place}"
          end
        end
        @framed = true if node.name.match?(BINDS)
        evaluators(node) if node.name == :factory && node.receiver.nil? && node.block
        return declared(node, path) if node.receiver.nil? && node.name.match?(DECLARES) && !@defined.include?(node.name.to_s)
        return described(node, path) if DESCRIBES.include?(node.name) && node.receiver.nil? && node.block.is_a?(Prism::BlockNode) && !@defined.include?(node.name.to_s)

        # A factory names an attribute with a call: `note { "x" }`.
        @words[node.name.to_s] ||= place if @builds && node.receiver.nil? && !(@inside && @built && node.variable_call?)
        @iterated = node.block if ITERATES.include?(node.name) && !@defined.include?(node.name.to_s) && !(node.block.is_a?(Prism::BlockArgumentNode) && %i[each_with_index each_with_object].include?(node.name))
        (@pairs[node.name.to_s] ||= []) << node.block if @builds && node.receiver.nil? && node.arguments.nil? && node.block
        if %i[const_set stub_const].include?(node.name)
          names = (node.arguments&.arguments || []).first(2).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
          assign(names.first || ANY)
        end
        called(node, path)
        factory(node) if node.name == :factory
        @built = nil if node.name == :initialize_with && !record?(node.block)
        if factory_bot?(node.receiver)
          @built = nil unless node.name.match?(MAKES)
          [node.arguments, node.block].compact.each { |part| read(part, path) }
          return
        end
      end
      outer = [@nesting, @around, @inside, @scope] #: [Array[String], String?, bool, Prism::Node?]
      stand(node)
      node.compact_child_nodes.each { read(_1, path) }
      @nesting, @around, @inside, @scope = outer
    end

    # Keeps the class whose body or whose method the node's parts stand in. A
    # path in a nesting, as `class A::B` in a module, may name a class that
    # stands elsewhere.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def stand(node)
      case node
      when Prism::DefNode
        nests if node.name == :method_missing
        @inside = !@nesting.empty? && !@modules.include?(@nesting.join("::")) && !BASES.include?(@nesting.last)
        @scope = node
      when Prism::BlockNode then @inside &&= @iterated.equal?(node)
      when Prism::LambdaNode then @inside = false
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice
        above = node.is_a?(Prism::ClassNode) ? node.superclass : nil
        if node.is_a?(Prism::ClassNode)
          raw_super = above&.slice&.delete_prefix("::")
          last_written = written.split("::").last.to_s
          if raw_super.nil? || raw_super == "Object"
            @explicit_object_only << last_written
          else
            @non_plain_supers << last_written
          end
          name = above.nil? ? "" : raw_super.to_s
          name = name.match?(MAKERS) ? "" : name.split("::").last.to_s if name != RECORD
          (@supers[last_written] ||= Set.new) << name
        end
        sure = @nesting.empty? || !written.include?("::")
        @nesting += [written.delete_prefix("::")]
        @around = sure ? @nesting.join("::") : nil
        @modules << @nesting.join("::") if node.is_a?(Prism::ModuleNode)
        state
        nests if above&.slice&.match?(DELEGATORS)
      when Prism::ConstantWriteNode
        return unless struct?(node.value)

        (@supers[node.name.to_s] ||= Set.new) << ""
        @nesting += [node.name.to_s]
        @around = @nesting.join("::") if @around || @nesting.size == 1
        state
      when Prism::SingletonClassNode then @around = nil unless node.expression.is_a?(Prism::SelfNode)
      when Prism::CallNode
        # Active Support makes the block of a concern its module ClassMethods.
        if node.name == :class_methods && node.receiver.nil? && @around
          @nesting += ["ClassMethods"]
          @modules << (@around = @nesting.join("::"))
        elsif ELSEWHERE.include?(node.name)
          @around = nil
        end
      end
    end

    #: () -> void
    def state = (@stated[@nesting.last.to_s.split("::").last.to_s] ||= Set.new) << @nesting.join("::")

    # Whether the value is a class that Ruby makes of the names of its members.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def struct?(node)
      node.is_a?(Prism::CallNode) && node.slice.match?(/\A(?:::)?(?:Struct\.new|Data\.define)\b/) && %i[new define].include?(node.name) && (node.arguments&.arguments || []).all? { data?(_1) || _1.is_a?(Prism::KeywordHashNode) }
    end

    # Keeps the class around a call through which a hash given to its object,
    # or to the class itself, reaches a record of another class: attributes
    # that it nests, or a method that it has from another object.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> void
    def lent(node)
      name = node.name.to_s
      if LENDS_ALL.include?(name) then node.receiver.nil? ? nests : @nested = nil
      elsif name.match?(LENDS)
        given = (node.arguments&.arguments || []).reject { _1.is_a?(Prism::KeywordHashNode) }
        return if given.all? { |one| (one.is_a?(Prism::SymbolNode) || one.is_a?(Prism::StringNode)) && !one.unescaped.match?(FILLS) && !NAMED.include?(one.unescaped) }

        node.receiver.nil? ? nests : @nested = nil
      end
    end

    # Keeps the calls that a callback of the factory writes on its evaluator, by
    # a name that a block of the same factory gives a value.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> void
    def evaluators(node)
      return if @defined.include?("factory")

      calls = calls_in(node.block)
      own = calls.select { _1.receiver.nil? && _1.arguments.nil? && _1.block }.to_set { _1.name }
      calls.each do |call|
        block = call.block
        next unless %i[after before callback].include?(call.name) && call.receiver.nil? && block.is_a?(Prism::BlockNode)

        parameters = block.parameters
        second = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters&.requireds&.at(1) : nil
        body = block.body
        next if !second.is_a?(Prism::RequiredParameterNode) || body.nil? || writes?(body, second.name.to_s)

        calls_in(body).each do |one|
          on = one.receiver
          @evaluated[one] = true if on.is_a?(Prism::LocalVariableReadNode) && on.name == second.name && own.include?(one.name)
        end
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::CallNode]
    def calls_in(node)
      return [] if node.nil?

      below = node.compact_child_nodes.flat_map { calls_in(_1) }
      node.is_a?(Prism::CallNode) ? [node, *below] : below
    end

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def writes?(node, name)
      return true if named?(node, name) || (node.is_a?(Prism::LocalVariableWriteNode) && node.name.to_s == name)

      node.compact_child_nodes.any? { writes?(_1, name) }
    end

    # Keeps the class around a call that lets its hash write to other records.
    # A module or a block may lend it to any class.
    #: () -> void
    def nests
      name = @around
      if name && !@modules.include?(name) && !@nesting.empty?
        last = name.split("::").last.to_s
        @lends_own.add(last)
        @nested&.add(last)
      else
        @nested = nil
      end
    end

    # @rbs name: Symbol
    # @rbs path: String
    # @rbs line: Integer
    #: (Symbol, String, Integer) -> void
    def written(name, path, line)
      place = [path, line, name.to_s] #: place
      (@written[name.to_s] ||= []) << place
      @counts[place] += 1
      return unless name.match?(FILLS)

      @fills[place] = nil
      @sure << place
    end

    # Keeps a `super` that may hand on another hash than the call of the method
    # around it was given.
    # @rbs path: String
    # @rbs line: Integer
    #: (String, Integer) -> void
    def above(path, line)
      name = (scope = @scope).is_a?(Prism::DefNode) ? scope.name.to_s : ""
      @fills[[path, line, "super"]] = @around if name.empty? || name == "initialize" || name.match?(FILLS)
    end

    # Whether the value is a parameter of the method around it that nothing but
    # a `super` reads, so that it is what the call of the method was given.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def passed?(node)
      case node
      when Prism::LocalVariableReadNode then name = node.name
      when Prism::SplatNode, Prism::AssocSplatNode
        value = node.is_a?(Prism::SplatNode) ? node.expression : node.value
        return value.nil? || passed?(value)
      when Prism::ForwardingArgumentsNode then return true
      when Prism::KeywordHashNode then return !nests_unspelt?(node) && node.elements.grep(Prism::AssocSplatNode).all? { passed?(_1) }
      else return false
      end
      scope = @scope
      scope.is_a?(Prism::DefNode) && !@framed && parameters(scope).include?(name) && !touched?(scope.body, name)
    end

    # Whether a `super` with no arguments of its own hands on what the method
    # was given.
    #: () -> bool
    def passes?
      scope = @scope
      return false unless scope.is_a?(Prism::DefNode)

      !@framed && parameters(scope).none? { touched?(scope.body, _1) }
    end

    # @rbs method: Prism::DefNode
    #: (Prism::DefNode) -> Array[Symbol]
    def parameters(method)
      list = method.parameters or return []
      list.compact_child_nodes.filter_map { _1.respond_to?(:name) ? _1.public_send(:name) : nil }
    end

    # Whether the body names the local anywhere but as an argument of a `super`.
    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def touched?(node, name)
      return false if node.nil?
      return true if node.is_a?(Prism::LocalVariableReadNode) && node.name == name
      return true if !node.is_a?(Prism::LocalVariableReadNode) && node.respond_to?(:name) && node.class.name.to_s.include?("LocalVariable") && node.public_send(:name) == name

      parts = node.compact_child_nodes
      parts = parts.flat_map { _1.is_a?(Prism::ArgumentsNode) ? _1.arguments.reject { |one| plain_read?(one, name) } : [_1] } if node.is_a?(Prism::SuperNode)
      parts.any? { touched?(_1, name) }
    end

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def plain_read?(node, name)
      case node
      when Prism::LocalVariableReadNode then node.name == name
      when Prism::SplatNode then plain_read?(node.expression, name)
      when Prism::AssocSplatNode then plain_read?(node.value, name)
      when Prism::KeywordHashNode then node.elements.all? { plain_read?(_1, name) }
      else false
      end
    end

    # Whether the node spells the name of a call that fills an object.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def fills_name?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && (node.unescaped.match?(FILLS) || NAMED.include?(node.unescaped))

    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> void
    def declared(node, path)
      given = (node.arguments&.arguments || []).reject { name?(_1) }
      hashes, rest = given.partition { _1.is_a?(Prism::KeywordHashNode) }
      pairs = hashes.flat_map(&:compact_child_nodes).reject do |pair|
        pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && ASKED.include?(key.unescaped) &&
          (name?(pair.value) || ((list = pair.value).is_a?(Prism::ArrayNode) && list.elements.all? { name?(_1) }))
      end
      [*rest, *pairs, node.block].compact.each { read(_1, path) }
    end

    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> void
    def described(node, path)
      given = (node.arguments&.arguments || []).reject { _1.is_a?(Prism::StringNode) }
      [*given, node.block].compact.each { read(_1, path) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def name?(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def factory_bot?(node) = !node.nil? && node.slice.delete_prefix("::") == "FactoryBot"

    # Keeps the classes that a `factory` call names, and takes every class for
    # built where it shows one by a value.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> void
    def factory(node)
      return unless (built = @built)

      parts = node.arguments&.arguments || [] #: Array[Prism::Node]
      until parts.empty?
        part = parts.shift
        case part
        when Prism::SymbolNode, Prism::StringNode then built << part.unescaped
        when Prism::ConstantReadNode, Prism::ConstantPathNode then built << part.slice
        when Prism::KeywordHashNode, Prism::AssocNode, Prism::ArrayNode then parts.concat(part.compact_child_nodes)
        else return @built = nil
        end
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> void
    def called(node, path)
      given = node.arguments&.arguments || []
      if (owner = @around) && %i[has_one belongs_to].include?(node.name) && ((key = given.first).is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))
        (@builders[owner] ||= Set.new) << key.unescaped
      end
      line = node.location.start_line
      if NAMED.include?(node.name.to_s)
        first = given.first
        unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          @fills[[path, line, node.name.to_s]] = @around
          @sure << [path, line, node.name.to_s]
        end
      elsif node.name.match?(FILLS) && !given.empty? && !(node.name == :set && node.receiver.nil? && @shells.include?(path))
        @given[node.arguments] = node if node.arguments
        @open << [[path, line, node.name.to_s], @around, node, @scope]
        @homes << node if node.name.match?(OWN_FILLS) && home?(node.receiver)
        @loose_requests << [path, line, node.name.to_s] if @adrift.include?(@scope)
      end
      merged([path, line, node.name.to_s], given) if MERGES.include?(node.name)
      folded = given.last || node.block
      folded = folded.expression if folded.is_a?(Prism::BlockArgumentNode)
      if FOLDS.include?(node.name) && (folded.is_a?(Prism::SymbolNode) || folded.is_a?(Prism::StringNode)) && MERGES.include?(folded.unescaped.to_sym)
        @merged << [[path, line, node.name.to_s], @around]
        @sure << [path, line, node.name.to_s]
      end
      @added << [path, line, node.name.to_s] if ADDS.include?(node.name) && adds_unspelt?(node, given)
      @handed ||= "the call of with_options at #{path}:#{line}" if node.name == OPTIONED && !given.all? { spelled?(_1) }
      runs_text(node, given, "#{path}:#{line}") if EVALS.include?(node.name)
      # A chain that permits names of its own choosing gives them to all that
      # take its type. RSpec's `expect` has no receiver.
      if !node.receiver.nil? && !given.all? { listed?(_1) } && %i[permit expect].include?(node.name)
        @permits ||= path
      end
      if RUNS.include?(node.name)
        sent(node, given.drop(ComputedNames::SENDERS.fetch(node.name, 0)), path)
      elsif HANDS.include?(node.name)
        named = given.reject { _1.is_a?(Prism::KeywordHashNode) }
        unspelt = ClosedWorld::METHOD_OBJECTS.include?(node.name) && named.size == 1 && !name?(named.first)
        @handed ||= "the call of #{node.name} at #{path}:#{line}" if unspelt || named.any? { fills_name?(_1) || (!FOLDS.include?(node.name) && merges_name?(_1)) }
      end
      swapping(given, "#{path}:#{line}") if %i[with set].include?(node.name) && !mock?(node.receiver)
    end

    # Keeps a call of MERGES that may hand a relation a hash of its parts with
    # a key that no text spells: a hash of no known keys, or one written out
    # whose part is such a hash.
    # @rbs place: place
    # @rbs given: Array[Prism::Node]
    #: (place, Array[Prism::Node]) -> void
    def merged(place, given)
      hashes = given.select { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::HashNode) }
      part = hashes.flat_map(&:compact_child_nodes).any? { |pair| pair.is_a?(Prism::AssocNode) && (!name?(pair.key) || (PARTS.any? { |name| pair.key.slice.include?(name) } && !(pair.value.is_a?(Prism::HashNode) && spelled?(pair.value)))) }
      return if !part && given.all? { spelled?(_1) }

      @merged << [place, @around]
      @sure << place if part
    end

    # Whether a call of ADDS may add a key that no text spells.
    # @rbs node: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Array[Prism::Node]) -> bool
    def adds_unspelt?(node, given)
      case node.name
      when :[]=, :store then !(given.size == 2 && name?(given.first))
      when /transform_keys/ then !node.block.nil? || !given.all? { listed?(_1) }
      else !given.all? { spelled?(_1) }
      end
    end

    # Whether the node spells the name of a call that hands a hash on to a
    # relation, or to every call of a block.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def merges_name?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && (MERGES + [OPTIONED]).include?(node.unescaped.to_sym)

    # Keeps the words of a text that a call runs as code, since each may be a
    # key there. One that is not written out may hold any.
    # @rbs node: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    # @rbs place: String
    #: (Prism::CallNode, Array[Prism::Node], String) -> void
    def runs_text(node, given, place)
      text = given.first or return
      parts = text.is_a?(Prism::InterpolatedStringNode) ? text.parts : [text]
      parts.each do |part|
        if part.is_a?(Prism::StringNode) then part.unescaped.scan(/\w+/) { |word| @words[word.to_s] ||= place }
        else @handed ||= "the code that #{node.name} runs at #{place}"
        end
      end
    end

    # Keeps a send that may run a call of FILLS. A name that the text does not
    # give may be any of them.
    # @rbs node: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    # @rbs path: String
    #: (Prism::CallNode, Array[Prism::Node], String) -> void
    def sent(node, given, path)
      first = given.first or return
      line = node.location.start_line
      spelt = name?(first)
      if spelt && merges_name?(first)
        merged([path, line, node.name.to_s], given.drop(1)) unless first.slice.include?(OPTIONED.to_s)
        @handed ||= "the call of #{node.name} at #{path}:#{line}" if first.slice.include?(OPTIONED.to_s) && !given.drop(1).all? { spelled?(_1) }
      end
      return if spelt && !fills_name?(first)

      word = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
      rest = given.drop(1)
      swapping(rest, "#{path}:#{line}") if [nil, "with", "set"].include?(word)
      place = [path, line, node.name.to_s] #: place
      if NAMED.include?(word) && !(rest.first && name?(rest.first))
        @sure << place
      elsif rest.all? { spelled?(_1) }
        return
      end
      (@sent_builders[place] ||= Set.new) << (word || "")
      @fills[place] = @around
    end

    # Whether the call sets up a mock, whose `with` names what a call is given.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def mock?(node) = node.is_a?(Prism::CallNode) && node.name.match?(MOCKS) && !@defined.include?(node.name.to_s)

    # Active Support's Object#with and CurrentAttributes.set write to an object
    # of any class, each by the labels that it is given.
    # @rbs given: Array[Prism::Node]
    # @rbs place: String
    #: (Array[Prism::Node], String) -> void
    def swapping(given, place)
      given.each do |hash|
        @swaps ||= "the call at #{place}" if hash.is_a?(Prism::ForwardingArgumentsNode)
        keys(hash, place) if hash.is_a?(Prism::KeywordHashNode)
      end
    end

    # @rbs hash: Prism::KeywordHashNode | Prism::HashNode
    # @rbs place: String
    #: (Prism::KeywordHashNode | Prism::HashNode, String) -> void
    def keys(hash, place)
      hash.elements.each do |pair|
        key = pair.is_a?(Prism::AssocNode) ? pair.key : pair.value
        if key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode) then @swapped[key.unescaped] ||= place
        elsif key.is_a?(Prism::HashNode) && pair.is_a?(Prism::AssocSplatNode) then keys(key, place)
        else @swaps ||= "the call at #{place}"
        end
      end
    end

    # Records literal keyword names (or marks unspelled) for calls that may
    # construct a writer-initializer class.
    # @rbs place: place
    # @rbs around: String?
    # @rbs node: Prism::CallNode
    #: (place, String?, Prism::CallNode) -> void
    def record_call_keys(place, around, node)
      return unless place[2] == "new"

      given = node.arguments&.arguments || []
      keys = (@call_keys[place] ||= Set.new)
      given.each do |arg|
        if arg.is_a?(Prism::KeywordHashNode) || arg.is_a?(Prism::HashNode)
          arg.elements.each do |pair|
            if pair.is_a?(Prism::AssocNode) && (pair.key.is_a?(Prism::SymbolNode) || pair.key.is_a?(Prism::StringNode))
              keys << pair.key.unescaped
            else
              @unspelled_call << place
            end
          end
        else
          @unspelled_call << place
        end
      end
      on = node.receiver
      name = on.slice.delete_prefix("::") if on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)
      if @homes.include?(node)
        name = around
        @selves << place
      end
      if name && (!@call_keys.key?(place) || @asked[place] == name)
        @asked[place] = name
      else
        @asked.delete(place)
      end
    end

    # Keeps the call where it may give a hash that holds a key no text spells.
    # @rbs place: place
    # @rbs around: String?
    # @rbs node: Prism::CallNode
    #: (place, String?, Prism::CallNode) -> void
    def filled(place, around, node)
      given = node.arguments&.arguments || []
      given = [given.last].compact if given.first.is_a?(Prism::SymbolNode) && node.name.match?(FACTORIES)
      return if given.all? { spelled?(_1) } || plain?(node.name, given) || connection?(node.receiver)

      # Two calls of one name on a line are one place.
      shapes = @fills.key?(place) ? nil : shapes(given)
      shapes ? @shaped[place] = shapes : @shaped.delete(place)
      @sure << place if given.any? { nests_unspelt?(_1) }
      on = node.receiver
      name = on.slice.delete_prefix("::") if on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)
      if @homes.include?(node)
        name = around
        @selves << place
      end
      # Two calls of one name on a line are one place.
      if name && (!@fills.key?(place) || @asked[place] == name) then @asked[place] = name
      else @asked.delete(place)
      end
      @fills[place] = around
    end

    # What the names that `"#{kind}_id": 1` may give look like, nil where the
    # call also has keys of which the text shows nothing, or where a name may
    # be the one of nested records.
    # @rbs given: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[Regexp]?
    def shapes(given)
      shapes = [] #: Array[Regexp]
      given.each do |one|
        next if spelled?(one)
        return unless one.is_a?(Prism::KeywordHashNode) || one.is_a?(Prism::HashNode)

        one.elements.each do |pair|
          key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
          return if key.nil?
          next if name?(key) && !key.slice.include?("_attributes")
          return unless key.is_a?(Prism::InterpolatedSymbolNode) || key.is_a?(Prism::InterpolatedStringNode)

          last = key.parts.last
          return if !last.is_a?(Prism::StringNode) || "_attributes".end_with?(last.unescaped) || last.unescaped.end_with?("_attributes", ")")

          shapes << /\A#{key.parts.map { _1.is_a?(Prism::StringNode) ? Regexp.escape(_1.unescaped) : ".*" }.join}\z/m
        end
      end
      shapes
    end

    # Whether a hash written out holds a pair whose key, or whose nested hash
    # for another record, no text spells. The checker names no such key.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def nests_unspelt?(node)
      (node.is_a?(Prism::KeywordHashNode) || node.is_a?(Prism::HashNode)) && node.elements.any? do |pair|
        pair.is_a?(Prism::AssocNode) && (!name?(pair.key) || (pair.key.slice.include?("_attributes") && !inner?(pair.value)))
      end
    end

    # Keeps each def by its name, and the class that an instance's stands in
    # where nothing but class and module statements are around it.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]?
    # @rbs block: bool
    #: (Prism::Node, Array[String]?, ?bool) -> void
    def defs(node, nesting, block = false)
      case node
      when Prism::DefNode
        (@defs[node.name.to_s] ||= []) << node
        @fleeting[node] = true unless @lasts.call(@reading, node.location.start_line)
        @adrift << node if block
        if node.name == :new && !node.receiver.nil? && nesting
          @own_new_defs << nesting.last.to_s.split("::").last.to_s
        end
        if HANDED.include?(node.name.to_s)
          owner = nesting&.last if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          owner ? @starts&.add(owner.split("::").last.to_s) : @starts = nil
        end
        @owners[node] = nesting.join("::") if nesting && node.receiver.nil? && !nesting.empty?
        nesting = nil
      when Prism::ClassNode then nesting = [*nesting, node.constant_path.slice.delete_prefix("::")] if nesting
      when Prism::ModuleNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode then nesting = nil
      when Prism::AliasMethodNode then @starts = nil if HANDED.any? { node.new_name.slice.include?(_1) }
      when Prism::CallNode
        if node.name.match?(/\A(?:define_method|define_singleton_method|alias_method)\z/)
          first = node.arguments&.arguments&.first
          named = first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode) ? first.unescaped : nil
          @starts = nil if named.nil? || HANDED.include?(named)
        end
      end
      block ||= node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)
      node.compact_child_nodes.each { defs(_1, nesting, block) }
    end

    # Whether the call takes text and values, and no hash that names attributes:
    # `where("score > ?", low)`. Object#with takes keywords alone.
    # @rbs name: Symbol
    # @rbs given: Array[Prism::Node]
    #: (Symbol, Array[Prism::Node]) -> bool
    def plain?(name, given)
      case name
      when :where, :rewhere then given.size == 1 && condition?(given.first) || given.first.is_a?(Prism::StringNode) || given.first.is_a?(Prism::InterpolatedStringNode)
      when :with then given.none? { _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::SplatNode) }
      else false
      end
    end

    # Whether the value is a database connection, whose `update` and `create`
    # take a statement.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def connection?(node)
      return false unless node.is_a?(Prism::CallNode) && %i[connection lease_connection].include?(node.name) && node.arguments.nil?

      (on = node.receiver).is_a?(Prism::ConstantPathNode) && on.slice.delete_prefix("::") == "ActiveRecord::Base" && !@defined.include?(node.name.to_s)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def condition?(node) = node.is_a?(Prism::CallNode) && !node.receiver.nil? && CONDITIONS.include?(node.name) && !@defined.include?(node.name.to_s)

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def sql?(node) = node.name == :sql && !node.receiver.nil? && node.receiver.slice.delete_prefix("::") == "Arel"

    # Whether the value is a row that the database gives for a query written
    # out: its keys are names in that text, which @words then holds.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def row?(node)
      result = node.receiver
      return false unless node.name == :first && node.arguments.nil? && result.is_a?(Prism::CallNode) && result.name == :exec_query && !result.receiver.nil?
      return false if @defined.include?("exec_query")

      query = result.arguments&.arguments&.first
      query = only(query) if query.is_a?(Prism::LocalVariableReadNode)
      text = written_text(query)
      # `*` gives the columns of a table, which no text need spell, and so does
      # another statement, as a pragma. PostgreSQL gives a name in lower case.
      return false if text.nil? || !text.match?(LISTS) || text.gsub(/count\s*\(\s*\*\s*\)/i, "").include?("*")

      text.scan(/\w+/) { |word| [word.to_s, word.to_s.downcase].each { @words[_1] ||= "the text of a query" } }
      true
    end

    # A string with nothing put into it, as a heredoc of several lines is too.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def written_text(node)
      case node
      when Prism::StringNode then node.unescaped
      when Prism::InterpolatedStringNode
        texts = node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : nil }
        texts.join if texts.none?(&:nil?)
      end
    end

    # The query text determines all the keys only if it has a single
    # assignment and the query is its only use. Another read can hand the
    # mutable string to a helper, an alias or a container that changes it.
    # @rbs query: Prism::LocalVariableReadNode
    #: (Prism::LocalVariableReadNode) -> Prism::Node?
    def only(query)
      # A nested assignment can give the string to another expression
      # without a second read, as in "other = sql = ...".
      scope = @scope
      return unless scope.is_a?(Prism::DefNode) && (body = scope.body).is_a?(Prism::StatementsNode)

      name = query.name.to_s
      values = [] #: Array[Prism::Node]
      nodes = [@scope].compact #: Array[Prism::Node]
      until nodes.empty?
        node = nodes.shift or break
        case node
        when Prism::LocalVariableWriteNode
          if node.name.to_s == name
            return unless body.body.include?(node) && node.location.end_offset < query.location.start_offset

            values << node.value
          end
        when Prism::LocalVariableReadNode
          return if node.name == query.name && !node.equal?(query)
        when Prism::CallNode then nil
        else return if named?(node, name)
        end
        nodes.concat(node.compact_child_nodes)
      end
      values.first if values.size == 1
    end

    # Whether the call asks a factory's evaluator for a value of its own, and
    # each text that gives the name one gives a hash with its keys spelled.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def transient?(node)
      return false unless @builds && @evaluated.key?(node) && node.arguments.nil? && node.block.nil? && !@defined.include?(node.name.to_s)

      values = @pairs.fetch(node.name.to_s, [])
      # A name spelled in another place than a pair may be a key there.
      return false unless @spells[node.name.to_s] == values.count { !_1.is_a?(Prism::BlockNode) }

      !values.empty? && values.all? do |value|
        value = value.body.is_a?(Prism::StatementsNode) && value.body.body.size == 1 ? value.body.body.first : nil if value.is_a?(Prism::BlockNode)
        value.is_a?(Prism::HashNode) && spelled?(value)
      end
    end

    # Whether the block of a factory gives what an association of one record
    # gives, which is a record.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def record?(block)
      parts = block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode) ? body.body : [] #: Array[Prism::Node]
      last = parts.last
      return false unless parts.size == 1 && last.is_a?(Prism::CallNode) && last.receiver && last.arguments.nil? && @linked.include?(last.name.to_s)

      @records = true
    end

    # Whether every way through the value gives a hash whose keys a text spells.
    # @rbs node: Prism::Node?
    # @rbs seen: Array[String]
    #: (Prism::Node?, Array[String]) -> bool
    def ends?(node, seen)
      case node
      when nil then true
      when Prism::ParenthesesNode then ends?(node.body, seen)
      when Prism::StatementsNode then ends?(node.body.last, seen)
      when Prism::ElseNode then ends?(node.statements, seen)
      when Prism::IfNode then ends?(node.statements, seen) && ends?(node.subsequent, seen)
      when Prism::UnlessNode then ends?(node.statements, seen) && ends?(node.else_clause, seen)
      else spelled?(node, seen)
      end
    end

    # Whether the local holds only such hashes: each write of the name in the
    # method gives one, and the method only reads it, stores under a key that is
    # written out, or hands it to a call that fills a record.
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, Array[String]) -> bool
    def local?(name, seen)
      scope = @scope
      return false if scope.nil? || @framed

      known = (@locals[scope] ||= {})
      return known.fetch(name) if known.key?(name)

      known[name] = false
      known[name] = held?(scope, nil, name, seen)
    end

    # Whether the node gives the local a value in another way than a plain
    # write, as a parameter does.
    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def named?(node, name)
      case node
      when Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode,
           Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
        node.name.to_s == name
      else false
      end
    end

    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs name: String
    # @rbs seen: Array[String]
    #: (Prism::Node, Prism::Node?, String, Array[String]) -> bool
    def held?(node, parent, name, seen)
      fine = case node
             when Prism::LocalVariableWriteNode then node.name.to_s != name || (!node.value.slice.include?("_attributes") && ends?(node.value, seen))
             when Prism::LocalVariableReadNode then node.name.to_s != name || kept?(node, parent)
             else !named?(node, name)
             end
      fine && node.compact_child_nodes.all? { held?(_1, node, name, seen) }
    end

    # The expressions that the method ends with.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def tails(node)
      case node
      when nil, Prism::ProgramNode then []
      when Prism::DefNode then tails(node.body)
      when Prism::ParenthesesNode then tails(node.body)
      when Prism::StatementsNode then tails(node.body.last)
      when Prism::ElseNode then tails(node.statements)
      when Prism::IfNode then tails(node.statements) + tails(node.subsequent)
      when Prism::UnlessNode then tails(node.statements) + tails(node.else_clause)
      else [node]
      end
    end

    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    #: (Prism::Node, Prism::Node?) -> bool
    def kept?(node, parent)
      case parent
      when Prism::StatementsNode then tails(@scope).any? { _1.equal?(node) }
      when Prism::ArgumentsNode then @given.key?(parent) && reads?(@given.fetch(parent))
      when Prism::AssocSplatNode then true
      when Prism::CallNode
        return false if !parent.receiver.equal?(node) || @defined.include?(parent.name.to_s)

        key, value = parent.arguments&.arguments || []
        case parent.name
        when :[], :key?, :keys, :dig, :fetch, :except, :slice then parent.block.nil?
        when :[]= then (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && !value.nil? && !key.unescaped.end_with?("_attributes")
        else false
        end
      else false
      end
    end

    # Whether the call writes the hash to a record and adds no key to it: it
    # runs Active Record's own `new` or `create` on a class of records, or its
    # own `update` in a method of such a class.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def reads?(call)
      on = call.receiver
      name = case call.name
             when :new, :create, :create! then on&.slice if on.is_a?(Prism::ConstantReadNode) || on.is_a?(Prism::ConstantPathNode)
             when :assign_attributes, :update, :update! then @owners[@scope] if @scope && (on.nil? || on.is_a?(Prism::SelfNode))
             end
      return false if name.nil?

      last = name.split("::").last.to_s
      record_class?(name) && !nested?(last) && !starts?(last)
    end

    # Whether the class, or one above it, has such a method of its own.
    # @rbs name: String
    #: (String) -> bool
    def starts?(name)
      own = @starts
      own.nil? || own.include?(name) || @supers.fetch(name, []).any? { _1 != RECORD && starts?(_1) }
    end

    # Whether the call runs a method of the app's own, written in the class
    # around it, and each method of that name gives such a hash. A library may
    # answer the name in a class that has none of its own.
    # @rbs node: Prism::CallNode
    # @rbs seen: Array[String]
    #: (Prism::CallNode, Array[String]) -> bool
    def answered?(node, seen)
      name = node.name.to_s
      return false unless node.variable_call? && !seen.include?(name) && !@words.key?(name) && (found = @defs[name])

      owner = @scope && @owners[@scope]
      return false unless owner && found.any? { @owners[_1] == owner } && found.none? { @fleeting[_1] }

      outer = @scope
      known = found.all? do |method|
        @scope = method
        method.parameters.nil? && method.receiver.nil? && !returns?(method) && method.body.is_a?(Prism::StatementsNode) && ends?(method.body, seen + [name])
      end
      @scope = outer
      known
    end

    # Whether the call hands such a hash to a method of the app's own that only
    # leaves pairs of it out, as `files_only(permitted, :cover)` may. The booted
    # app says that a def of the app answers the name in each controller that
    # has the method around the call, every def of the name is read, and
    # nothing may put another method in the place of one.
    # @rbs node: Prism::CallNode
    # @rbs seen: Array[String]
    #: (Prism::CallNode, Array[String]) -> bool
    def lessened?(node, seen)
      name = node.name.to_s
      return false if !node.receiver.nil? || node.block || @framed || seen.include?(name) || @words.key?(name)

      given = node.arguments&.arguments || []
      around = @scope
      owner = around && @owners[around]
      return false unless around.is_a?(Prism::DefNode) && owner && given.any? && given.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      holders = @answers.values.select { _1.include?(around.name.to_s) }
      return false unless @answers.fetch(owner, Set.new).include?(name) && holders.all? { _1.include?(name) }

      found = @defs.fetch(name, [])
      found.any? && found.all? { !@fleeting[_1] && lessens?(_1) } && spelled?(given.first, seen + [name])
    end

    # Whether all that the method does is to give its first parameter back with
    # some of its pairs left out.
    # @rbs method: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def lessens?(method)
      first = method.parameters&.requireds&.first
      body = method.body
      return false unless method.receiver.nil? && first.is_a?(Prism::RequiredParameterNode) && body.is_a?(Prism::StatementsNode) && body.body.size == 1

      call = body.body.first
      return false unless call.is_a?(Prism::CallNode) && call.receiver.is_a?(Prism::LocalVariableReadNode) && call.receiver.name == first.name && !carried?(call.name.to_s)
      return LESSENS.include?(call.name) && call.block.nil? if call.block.nil? || !SIFTS.include?(call.name)

      block = call.block
      block.is_a?(Prism::BlockNode) && call.arguments.nil? && !leaves?(block, first.name)
    end

    # Whether the block may leave its method with another value, or reach what
    # the name holds.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def leaves?(node, name)
      case node
      when Prism::ReturnNode, Prism::BreakNode then return true
      when Prism::LocalVariableReadNode then return true if node.name == name
      end
      node.compact_child_nodes.any? { leaves?(_1, name) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def returns?(node) = node.is_a?(Prism::ReturnNode) || node.compact_child_nodes.any? { returns?(_1) }

    # Whether the value holds no key that the text does not spell: a hash with
    # each key written out, or a value that is no hash.
    # @rbs node: Prism::Node
    # @rbs seen: Array[String]
    #: (Prism::Node, ?Array[String]) -> bool
    def spelled?(node, seen = [])
      case node
      when Prism::HashNode, Prism::KeywordHashNode
        node.elements.all? do |pair|
          next !(whole = pair.value).nil? && spelled?(whole, seen) if pair.is_a?(Prism::AssocSplatNode)

          key = pair.key
          name = key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode) ? key.unescaped : nil
          # The hashes of nested records stand under a key of this form.
          !name.nil? && (!name.end_with?("_attributes") || inner?(pair.value))
        end
      when Prism::CallNode then sql?(node) || permitted?(node, seen) || answered?(node, seen) || lessened?(node, seen) || row?(node) || transient?(node)
      when Prism::LocalVariableReadNode then local?(node.name.to_s, seen)
      when Prism::ArrayNode then node.elements.all? { spelled?(_1, seen) }
      when Prism::IfNode, Prism::UnlessNode, Prism::ParenthesesNode then ends?(node, seen)
      when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::InterpolatedStringNode then true
      else false
      end
    end

    # Whether the call is a chain on the parameters of the request that permits
    # keys by name. The names stand in the text, so @words has them, and a chain
    # whose receiver is no parameters has no `permit`. A method of the app's
    # own under one of the names may answer in its place.
    # @rbs node: Prism::CallNode
    # @rbs seen: Array[String]
    #: (Prism::CallNode, Array[String]) -> bool
    def permitted?(node, seen)
      return false if @permits || node.block || node.safe_navigation? || carried?(node.name.to_s)

      given = node.arguments&.arguments || []
      receiver = node.receiver
      return false if receiver.nil?

      if %i[permit expect].include?(node.name) then !@defined.include?(node.name.to_s) && given.all? { listed?(_1) } && request?(receiver)
      else KEEPS.include?(node.name) && ends?(receiver, seen) && given.all? { spelled?(_1) }
      end
    end

    # Whether a method of the app's own may answer the name on the parameters of
    # a request or a hash. A def in the body of another class does not, as the
    # `fetch` of a class that reads a document.
    # @rbs name: String
    #: (String) -> bool
    def carried?(name)
      times = @defines.fetch(name) { return false }
      found = @defs.fetch(name, [])
      found.size != times || found.any? do |method|
        owner = @owners[method]
        owner.nil? || @modules.include?(owner) || CARRIERS.include?(owner.split("::").last)
      end
    end

    # `params`, or `params.require(:name)`. Another object may stand under the
    # name in a class that is no controller, as a member of a Struct does.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def request?(node)
      return false unless node.is_a?(Prism::CallNode) && node.block.nil? && !carried?(node.name.to_s)
      return node.receiver.nil? && node.arguments.nil? && !@defined.include?("params") && @given_params.nil? && controller? if node.name == :params

      given = node.arguments&.arguments || []
      return given.size == 2 && name?(given[0]) && given[1].slice == "{}" && request?(node.receiver) if node.name == :fetch

      node.name == :require && given.all? { name?(_1) } && request?(node.receiver)
    end

    # Whether the def around is one of a controller of the booted app that has
    # no `params` of the app's own.
    #: () -> bool
    def controller?
      owner = @scope && @owners[@scope]
      answers = owner && @answers[owner]
      !answers.nil? && !answers.include?("params")
    end

    # Whether what `permit` takes is written out. An empty hash permits any key
    # under its own, and the attributes of a nested record are keys too. A
    # condition may choose between names, and nil permits nothing.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def listed?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode, Prism::NilNode then true
      when Prism::IfNode, Prism::UnlessNode, Prism::ParenthesesNode, Prism::StatementsNode, Prism::ElseNode then chosen(node).all? { listed?(_1) }
      when Prism::ArrayNode then node.elements.all? { listed?(_1) }
      when Prism::KeywordHashNode, Prism::HashNode
        !node.elements.empty? && node.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && name?(pair.key) && listed?(pair.value) }
      else false
      end
    end

    # The values that a condition may give, an absent branch left out.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def chosen(node)
      case node
      when Prism::IfNode then [node.statements, node.subsequent].compact
      when Prism::UnlessNode then [node.statements, node.else_clause].compact
      when Prism::ParenthesesNode then [node.body].compact
      when Prism::ElseNode then [node.statements].compact
      when Prism::StatementsNode then [node.body.last].compact
      else []
      end
    end

    # Whether what the hash holds for nested records shows each of their keys.
    # A hash may be one record, or hold records under keys that say nothing, as
    # `{ "0" => row }` does.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def inner?(node)
      return node.elements.all? { inner?(_1) } if node.is_a?(Prism::ArrayNode)
      return false unless node.is_a?(Prism::HashNode) && spelled?(node)

      node.elements.none? do |pair|
        key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
        (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && !key.unescaped.match?(/\A[a-z_]\w*\z/) && !(pair.value && inner?(pair.value))
      end
    end
  end
end
