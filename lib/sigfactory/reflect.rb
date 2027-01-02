# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require "pathname"
require "ripper"
require "yaml"
require_relative "inputs"
require "fileutils"
require_relative "booted/recorders"
require_relative "booted/schema_file"
require_relative "booted/handed_locals"
require_relative "trees"

# Reads the facts of a booted Rails app: its models, each attribute's Ruby
# types, its associations, enums, and scopes, the shape of every class and
# module the app's own code defines, and what the app answers about each name
# the app's own signature files declare. It runs inside the app process (through
# `bin/rails runner`), so it loads nothing of sigfactory but Inputs and Recorders, and nothing
# outside the standard library. Asked about the methods a shipped contract
# stands on, it loads Definitions too, which reads them with Prism.
# Everything after it reads the JSON.
module Sigfactory
  # Declares the Ruby types of an attribute type class the app defines.
  # config/sigfactory.rb calls it; the block receives the type object.
  #
  #   Sigfactory.attribute_type "Money::Type", reads: Money, writes: [Money, Integer]
  #
  # @rbs name: String
  # @rbs reads: untyped
  # @rbs writes: untyped
  # @rbs &block: ? (untyped) -> Hash[Symbol, untyped]
  #: (String, ?reads: untyped, ?writes: untyped) ?{ (untyped) -> Hash[Symbol, untyped] } -> void
  def self.attribute_type(name, reads: nil, writes: nil, &block)
    Reflect::DECLARED[name] = block || ->(_type) { { reads: reads, writes: writes } }
  end

  # @rbs!
  #   self.@infer_types: bool

  @infer_types = false

  # Whether sigfactory writes the result type of each method of the app's
  # own, and the type of each instance variable, from the types the
  # checker gives their bodies and the values written to them.
  # config/sigfactory.rb turns it on:
  #
  #   Sigfactory.infer_types = true
  #
  # @rbs on: bool
  #: (bool) -> void
  def self.infer_types=(on)
    raise ArgumentError, "config/sigfactory.rb: infer_types takes true or false, not #{on.inspect}" unless on == true || on == false

    @infer_types = on
  end

  #: () -> bool
  def self.infer_types = @infer_types

  # The name of the switch before any release had it. An app that sets it keeps its
  # types, and the command says what to write (CLI#renamed).
  # @rbs on: bool
  #: (bool) -> void
  def self.types_from_bodies=(on)
    self.infer_types = on
  end

  #: () -> bool
  def self.types_from_bodies = infer_types

  # Says that premises of the types sigfactory ships do not hold in the
  # app, each as the sentence `sigfactory assumed` prints. sigfactory reads
  # these sentences from the text of config/sigfactory.rb, not from this
  # call, so the call only checks that each is a String:
  #
  #   Sigfactory.does_not_hold "no render passes stream: true; a streamed render gives a streaming body, not a String"
  #
  # @rbs sentences: Array[untyped]
  #: (*untyped) -> void
  def self.does_not_hold(*sentences)
    raise ArgumentError, "config/sigfactory.rb: does_not_hold takes the sentences of sigfactory assumed, not #{sentences.inspect}" if sentences.empty? || !sentences.all?(String)
  end

  # @rbs!
  #   self.@check_templates: bool

  @check_templates = true

  # Whether the checker reads the app's templates, each as a method of the
  # view of its controller or mailer, and sigfactory check prints what it
  # finds there. config/sigfactory.rb turns it off:
  #
  #   Sigfactory.check_templates = false
  #
  # @rbs on: bool
  #: (bool) -> void
  def self.check_templates=(on)
    raise ArgumentError, "config/sigfactory.rb: check_templates takes true or false, not #{on.inspect}" unless on == true || on == false

    @check_templates = on
  end

  #: () -> bool
  def self.check_templates = @check_templates

# @rbs!
#   self.@check_tests: bool

@check_tests = false

# Whether the checker reads the app's test/ and spec/ too, in the target
# of the Steepfile that checks app/, so an app need not change its own
# Steepfile. config/sigfactory.rb turns it on:
#
#   Sigfactory.check_tests = true
#
# @rbs on: bool
#: (bool) -> void
def self.check_tests=(on)
  raise ArgumentError, "config/sigfactory.rb: check_tests takes true or false, not #{on.inspect}" unless on == true || on == false

  @check_tests = on
end

#: () -> bool
def self.check_tests = @check_tests

# @rbs!
#   self.@check_db: bool?

@check_db = nil

# Whether the checker reads the app's db/ too (its migrations and schema
# files), in the target of the Steepfile that checks app/, as check_tests
# does for the tests. Nil, where the app does not say, is on where the
# booted app settles the statements of a migration and sigfactory declares
# them (Reflect.migrations_typed?). config/sigfactory.rb turns it off:
#
#   Sigfactory.check_db = false
#
# @rbs on: bool
#: (bool) -> void
def self.check_db=(on)
  raise ArgumentError, "config/sigfactory.rb: check_db takes true or false, not #{on.inspect}" unless on == true || on == false

  @check_db = on
end

#: () -> bool?
def self.check_db = @check_db

# Where the check of the migrations starts: sigfactory check lists what it
# finds in the migrations after this version, and only counts what it finds
# in the ones up to it. sigfactory reads the number from the text of
# config/sigfactory.rb, not from this call, so the call only checks that it
# is one:
#
#   Sigfactory.check_migrations_after = 20250101000000
#
# @rbs version: untyped
#: (untyped) -> void
def self.check_migrations_after=(version)
  raise ArgumentError, "config/sigfactory.rb: check_migrations_after takes the version of a migration, not #{version.inspect}" unless version.is_a?(Integer)
end

# @rbs!
#   self.@check_scripts: bool

@check_scripts = false

# Whether the checker reads the app's other Ruby too: config/ (the routes
# and the initializers), the Rake tasks, the Rakefile, config.ru, the
# scripts under bin/ and script/, and any other folder of Ruby files at the
# top, in the target of the Steepfile that checks app/, as check_tests does
# for the tests. A rename then sees the calls these files make.
# config/sigfactory.rb turns it on:
#
#   Sigfactory.check_scripts = true
#
# @rbs on: bool
#: (bool) -> void
def self.check_scripts=(on)
  raise ArgumentError, "config/sigfactory.rb: check_scripts takes true or false, not #{on.inspect}" unless on == true || on == false

  @check_scripts = on
end

#: () -> bool
def self.check_scripts = @check_scripts

  module Reflect
    # What a date column's cast asks for its day.
    DAY = "::Date | ::Time | ::ActiveSupport::TimeWithZone" #: String

    # Each type class Rails ships, by exact class name, to what a read returns
    # and what an assignment or a query condition accepts. A subclass is not
    # looked up through its parent: an app's subclass can cast to anything.
    # An assignment accepts each class that the cast turns into what a read
    # gives and that code writes on purpose. A Float for an Integer column
    # loses its fraction, and a text may name no date, so neither is here.
    BUILT_IN = {
      "ActiveModel::Type::BigInteger" => ["::Integer", "::Integer"],
      "ActiveModel::Type::Binary" => ["::String", "::String"],
      "ActiveModel::Type::Boolean" => ["bool", "bool"],
      "ActiveModel::Type::Date" => ["::Date", DAY],
      "ActiveModel::Type::DateTime" => ["::Time", "::Time | ::ActiveSupport::TimeWithZone"],
      "ActiveModel::Type::Decimal" => ["::BigDecimal", "::BigDecimal | ::Integer | ::Float"],
      "ActiveModel::Type::Float" => ["::Float", "::Float | ::Integer | ::BigDecimal"],
      "ActiveModel::Type::ImmutableString" => ["::String", "::String"],
      "ActiveModel::Type::Integer" => ["::Integer", "::Integer"],
      "ActiveModel::Type::String" => ["::String", "::String"],
      "ActiveModel::Type::Time" => ["::Time", "::Time | ::ActiveSupport::TimeWithZone"],
      "ActiveRecord::Type::Date" => ["::Date", DAY],
      "ActiveRecord::Type::DateTime" => ["::Time", "::Time | ::ActiveSupport::TimeWithZone"],
      "ActiveRecord::Type::DecimalWithoutScale" => ["::Integer", "::Integer"],
      "ActiveRecord::Type::Text" => ["::String", "::String"],
      "ActiveRecord::Type::Time" => ["::Time", "::Time | ::ActiveSupport::TimeWithZone"],
      "ActiveRecord::Type::UnsignedInteger" => ["::Integer", "::Integer"],
      "ActiveRecord::ConnectionAdapters::SQLite3Adapter::SQLite3Integer" => ["::Integer", "::Integer"]
    }.freeze #: Hash[String, [String, String]]

    DECIMAL = "ActiveModel::Type::Decimal" #: String

    # A time zone aware attribute wraps the database type and reads in the
    # app's zone. Only these wrapped types are known to read as a time: an
    # adapter's own date type can read as something else, such as infinity.
    TIME_ZONE_CONVERTER = "ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter" #: String
    ZONED = ["ActiveModel::Type::DateTime", "ActiveRecord::Type::DateTime", "ActiveModel::Type::Time", "ActiveRecord::Type::Time"].freeze #: Array[String]
    IN_ZONE = ["::ActiveSupport::TimeWithZone", "::ActiveSupport::TimeWithZone | ::Time"].freeze #: [String, String]
    # The converter puts a Date, and so a DateTime, at that day's or its own
    # time in the app's zone. For a time of day a Date says nothing.
    DATED = ["ActiveModel::Type::DateTime", "ActiveRecord::Type::DateTime"].freeze #: Array[String]

    # Built-in types whose values have no shape sigfactory can name.
    SHAPELESS = {
      "ActiveRecord::Type::Json" => "a JSON column has no declared shape",
      "ActiveRecord::Type::Serialized" => "a serialized column holds whatever its coder loads",
      "ActiveModel::Type::Value" => "an attribute declared without a type holds any value"
    }.freeze #: Hash[String, String]

    # Wrappers that change how a value is stored, not what it is: the Ruby
    # types are the wrapped type's.
    WRAPPERS = [
      "ActiveModel::Attributes::Normalization::NormalizedValueType",
      "ActiveRecord::Normalization::NormalizedValueType",
      "ActiveRecord::Encryption::EncryptedAttributeType"
    ].freeze #: Array[String]

    ENUM_TYPE = "ActiveRecord::Enum::EnumType" #: String

    # An attribute the model declares with no column under it, as the
    # column it stands in for.
    Virtual = Data.define(
      :name, #: String
      :null #: bool
    )

    # The names RBS can spell as a keyword argument, as Signatures::KEYWORD
    # says; Reflect cannot load Signatures, which needs the rbs gem.
    KEYWORD = /\A[A-Za-z_][A-Za-z0-9_]*[?!]?\z/ #: Regexp

    DECLARED = {} #: Hash[String, ^(untyped) -> Hash[Symbol, untyped]]

    # Every class and module the process holds, less the ones that stand in
    # for another (stands_in?).
    #: () -> Array[untyped]
    def self.modules = ObjectSpace.each_object(Module).reject { stands_in?(_1) }

    # Whether the value is what Active Support puts in the place of a
    # constant with a new name: a Module that hands each question, also one
    # Reflect means for the module itself, to the new one, and warns, or
    # raises in an app that sets its deprecations to. It is no class or
    # module of its own, so Reflect reads none of it.
    # @rbs value: untyped
    #: (untyped) -> bool
    def self.stands_in?(value)
      !defined?(ActiveSupport::Deprecation::DeprecatedConstantProxy).nil? && ActiveSupport::Deprecation::DeprecatedConstantProxy === value
    end

    # What Ruby itself says of a class or module of the process, whatever
    # method of the same name it defines: a tree may have
    # `def self.ancestors(node)`, and settings a `def self.constants(group)`.
    # @rbs mod: untyped
    # @rbs question: Symbol
    # @rbs *given: untyped
    #: (untyped, Symbol, *untyped) -> untyped
    def self.ask(mod, question, *given) = (question == :superclass ? Class : Module).instance_method(question).bind_call(mod, *given)

    # @rbs mod: untyped
    #: (untyped) -> Array[untyped]
    def self.ancestors_of(mod) = NilClass === mod ? [] : ask(mod, :ancestors)

    # The name a sentence gives a module, or what it is when it has none.
    # @rbs value: untyped
    #: (untyped) -> String
    def self.module_text(value)
      return value.class.to_s unless module?(value)

      Namespaces::MODULE_NAME.bind_call(value) || "a module with no name"
    end

    # Whether the value is a class or a module, by what Ruby says of it.
    # @rbs value: untyped
    #: (untyped) -> bool
    def self.module?(value) = Module === value && !stands_in?(value)

    # Reflects the app and writes the facts as JSON to the given path. The
    # request is a JSON file of the names to answer about, which sigfactory
    # reads from the app's own signature files, and of the classes and
    # modules the signatures the app reads declare, or null when sigfactory
    # did not read them: Reflect cannot read RBS.
    # @rbs path: String
    # @rbs request: String
    #: (String, String) -> void
    def self.write(path, request)
      root = File.realpath(Rails.root.to_s)
      roots = autoload_roots(root)
      views = view_roots(root)
      patterns = Inputs::FACTS + roots.map { "#{_1}/**/*.rb" } + views.map { "#{_1}/**/*" } + FactoryAttributes.patterns(root) + Inputs::SIGNATURES
      # The order of the test helper's statements matters even if its
      # literal requires stay the same (query_helper?).
      direct_tests = Inputs.direct_test_loads?(root)
      patterns << Inputs::QUERY_HELPER if direct_tests
      inputs = Inputs.read(root, patterns + required(root, patterns), rendering: Sigfactory.check_templates)
      # Before any model is asked for its columns.
      SchemaFile.install
      # Already so where the process loaded boot.rb first.
      record
      config = File.join(root, "config/sigfactory.rb")
      load config if File.file?(config)
      eager_load(root, roots)
      # Before a question below can load one more.
      ran = required(root, [])

      asked = JSON.parse(File.read(request, encoding: "UTF-8"))
      # Before anything below looks a constant up: a lookup can load a
      # library, and which ones are looked up depends on what is declared,
      # which in turn depends on this answer.
      libraries = libraries(asked["libraries"])
      declared = asked.fetch("declared")&.to_set
      own = ActiveRecord::Base.descendants.select { own?(_1, root) }.sort_by(&:name)
      models, tableless = own.reject(&:abstract_class?).partition(&:table_exists?)
      # A library's model with a table in the app's database, such as
      # ActiveStorage::Attachment, gets the same signature as the app's, so
      # its query methods and the columns the app adds to its table are
      # found: less what the library's signature declares where one
      # declares it as a plain class, and around the methods the booted app
      # reports on it where no signature declares it.
      referenced = asked["referenced"] #: Array[Hash[String, untyped]]?
      # sigfactory asks about a declared name only where the app's own
      # signature files alone declare it.
      partial = (referenced || []).map { _1.fetch("path") }.select { _1.start_with?("::") }.to_set { _1.delete_prefix("::") } & (declared || [])
      library = declared ? ActiveRecord::Base.descendants.select { library_model?(_1, root, declared - partial) }.sort_by(&:name) : [] #: Array[untyped]
      own += library
      models += library
      reader = Namespaces.new(root, roots, partial)
      namespaces = reader.read
      # A model stands on its nearest superclass that sigfactory reads or a
      # signature declares, such as ActionText::Record under a model the
      # app adds to Action Text.
      named = declared ? own + ActiveRecord::Base.descendants.select { _1.name && declared.include?(_1.name) } : own
      read = models.map { [_1, model(_1, root, named, models, roots.map { |dir| File.join(root, dir) })] }
      # Last, because naming what a model hands on defines the attribute
      # methods of both sides, which gives each an id_value alias that a
      # model in a fresh process does not have yet.
      read.each { |klass, fact| fact[:generated_methods] += missing_delegated(klass, fact[:untyped]) }
      # Last of all, because it defines the attribute methods of the
      # models it is asked about, as their first record would.
      answers = Answers.new(asked.fetch("answers")).read
      # What the checked code names that the booted app does not answer yet.
      all_references = referenced
      referenced = hooked(referenced) if referenced
      test_names = [] #: Array[Hash[String, untyped]]
      if referenced && (deferred = asked["test_references"]) && !deferred.empty?
        test_names, referenced = referenced.partition { test_reference?(_1, deferred) }
      end
      # Reading a library constant may autoload a test case, which puts
      # public testing methods on controllers. Read their actions first.
      actions = controllers(root) unless test_names.empty?
      old_names = (referenced || []).filter_map { reader.resolve(_1.fetch("path"), _1.fetch("nesting"), old: true) }.uniq
      unresolved = (referenced || []).reject { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) || reader.resolve(_1.fetch("path"), _1.fetch("nesting"), old: true) }
      unresolved += test_names
      patches = declared ? reader.patches(namespaces, declared) : [] #: Array[Hash[Symbol, untyped]]
      helpers = namespaces.select { _1[:self_type] == Namespaces::VIEW }.to_set { _1[:name] }
      # Before the views are read: a library may define their methods as the
      # routes load, as Devise's `user_signed_in?`.
      helpers_of_routes = route_helpers
      view_classes = reader.views(helpers, namespaces.to_set { _1[:name] }, declared)
      tested_view = reader.tested_view(helpers, namespaces.to_set { _1[:name] }, declared)
      compiled = templates(root, views)
      # The checker reads the templates only where the app turns them on,
      # and only then does a class a template alone names need a skeleton.
      named_in_templates = Sigfactory.check_templates ? compiled.flat_map { constant_paths(template_tree(_1[:code].to_s)) }.uniq : [] #: Array[String]
      own = namespaces.to_set { _1[:name] }
      # A class that answers any call through method_missing, as a faker
      # gem's generators do, is written as an untyped constant: a skeleton
      # of it would refuse every call that works. Its namespaces still get
      # skeletons, so RBS can spell the constant's name.
      resolved = declared ? named_in_templates.filter_map { reader.resolve(_1, []) }.uniq : [] #: Array[String]
      answering, typed = resolved.partition { !NAMED_CALLS.include?(_1) && answers_any?(_1) }
      # That holds where a Ruby file names the class too, as an initializer
      # does to mix a module into JbuilderTemplate.
      # So is a name that means another constant until a library drops it.
      untyped_constants = (answering | old_names).reject { declared&.include?(_1) || own.include?(_1) }.sort
      enclosing = untyped_constants.flat_map { |name| parts = name.split("::"); (1...parts.size).map { parts.take(_1).join("::") } }
      # Devise's mappings and the like are made when the routes load, so the
      # app holds them by now.
      expansions = expansions(asked["typed_methods"], asked["expansions"])
      object = application_object
      endpoints = endpoints(root)
      forms = forms(root)
      graphql = graphql()
      held = reader.held_constants
      facts = {
        sigfactory: 150,
        read_from: "app",
        ruby: Inputs::RUBY,
        rails: Rails.version,
        inputs: inputs.to_h,
        route_helpers: helpers_of_routes,
        route_overrides: route_overrides(helpers_of_routes),
        named_route_helpers: named_route_helpers(helpers_of_routes),
        route_extensions: reader.route_extensions.sort,
        routes: routes(root),
        namespaces: namespaces,
        constants: (reader.values | reader.library_values((all_references || []).map { _1.fetch("path") } + named_in_templates)).sort,
        held_constants: held,
        beside_constants: reader.beside_constants,
        held_elements: (elements = reader.held_elements),
        models: read.map(&:last),
        tableless: tableless.map { { name: _1.name, table: _1.table_name } },
        unloaded: (ignored = unloaded(root, inputs)),
        required: ignored & ran,
        outside: declared && reader.outside(namespaces, declared, (held.values.uniq - Namespaces::PLAIN.map(&:name)) + elements.values.flatten.uniq.map { _1[/\Asingleton\((.+)\)\z/, 1] || _1 } + (referenced || []).filter_map { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) } - untyped_constants +
                                                                    patches.flat_map { [*_1[:includes], *_1[:extends]] } +
                                                                    [*view_classes, tested_view].compact.flat_map { _1[:helpers] } + value_classes(read.map(&:last)) +
                                                                    library.map { Namespaces::MODULE_NAME.bind_call(_1) } +
                                                                    typed + enclosing + expanded_classes(expansions) + named_classes(asked["named_classes"]) + [*object&.fetch(:superclass)] + endpoint_classes(endpoints) +
                                                                    value_classes([{ attributes: (forms || []).flat_map { _1.fetch(:attributes) }, virtual_attributes: [] }]) + graphql_values(graphql) + graphql_definitions),
        referenced: all_references,
        indexed: indexed(reader, referenced || []),
        lineages: lineages(namespaces, reader, referenced || []),
        installations: installations(root, inputs),
        evaluations: evaluations(root, inputs),
        libraries: libraries,
        bodies: nil,
        typed_methods: nil,
        expansions: expansions,
        patches: patches,
        config_options: config_options,
        load_hooks: load_hooks,
        **binding_writers(root),
        other_raises: other_raises(namespaces),
        class_named: class_named(root),
        association_targets: association_targets(models),
        views: view_classes,
        tested_view: tested_view,
        controllers: actions || controllers(root),
        templates: compiled,
        answers: answers,
        infer_types: Sigfactory.infer_types,
        check_templates: Sigfactory.check_templates,
        check_tests: Sigfactory.check_tests,
        check_db: Sigfactory.check_db.nil? ? migrations_typed?(declared, expansions) : Sigfactory.check_db,
        check_scripts: Sigfactory.check_scripts,
        untyped_constants: untyped_constants,
        anonymous_concerns: anonymous_concerns(root, inputs),
        application_object: object,
        endpoints: endpoints,
        forms: forms,
        graphql: graphql
      }
      # After every other fact is read: asking an owner for a method can
      # load the owner, and the rest describes the app as it was booted.
      facts[:bodies] = bodies(asked["bodies"], root)
      facts[:typed_methods] = typed_methods(filled(asked["typed_methods"], expansions), root)
      # Only the types from the code read these answers.
      if asked["lookup"] && Sigfactory.infer_types
        require_relative "booted/lookup"
        FileUtils.mkdir_p(File.dirname(asked["lookup"]))
        Lookup.write(asked["lookup"])
      end
      # Last: it loads library code the boot did not, which may add to
      # Ruby's own classes, as rspec-expectations adds `should`.
      # A name the checked code writes can answer by now, as a library
      # file the reads above loaded defines it: it is described as the
      # boot's own. The rest may be defined by a test helper's require.
      late = unresolved.filter_map { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) }.uniq
      if declared && !late.empty?
        outside = (_ = facts[:outside]) || [] #: Array[Hash[Symbol, untyped]]
        known = outside.to_set { _1.dig(:namespace, :name) }
        facts[:outside] = [*outside, *reader.outside([], declared, late, prepends: !test_names.empty?).reject { known.include?(_1.dig(:namespace, :name)) }]
      end
      missing = unresolved.reject { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) }
      # The Steepfile may already include tests with check_tests off.
      # Keep the existing fixture mixins there. Only load the additional
      # query assertions when the app asks for test checking.
      asked["test_libraries"]["direct_tests"] = Sigfactory.check_tests && direct_tests if asked["test_libraries"]
      facts[:test_libraries] = declared && test_libraries(asked["test_libraries"], reader, declared, (_ = facts[:outside]) || [], missing)
      facts[:rake_files] = declared && rake_files(asked["rake_files"], reader, declared, (_ = facts[:outside]) || [], missing)
      facts[:required_constants] = (_ = required_constants(asked["requires"] || [], reader, declared ? missing : []))
      # Beside the facts, where a run keeps what it can make again.
      cache = File.join(File.dirname(path), "cache/libraries.json")
      facts[:library_calls] = {}
      facts[:library_runs] = nil
      sent = asked["library_calls"] || [] #: Array[String]
      checked = (_ = Sigfactory.infer_types ? asked["library_runs"] : nil) #: Array[[String, Array[[String, String]]]]?
      if checked || !sent.empty?
        bundled = bundled(root)
        required = asked["outside"] || [] #: Array[String]
        outside = outside(root, required, bundled)
        texts = bundled.select { |_, runs| runs }.keys | outside
        facts[:library_calls] = (_ = library_calls(sent, texts, LibraryCache.new(cache))) unless sent.empty?
        facts[:library_runs] = library_runs(taking(namespaces) | checked, texts | other_library_files(root), LibraryCache.new(cache)) if checked
        facts[:inputs] = inputs.and(root, unpinned(root, required, outside)).to_h
      end
      facts[:library_files] = declared && library_files(asked["library_files"], reader, declared, (_ = facts[:outside]) || [])
      # In a brief read sigfactory asks again, with what this one says declared.
      if asked["brief"]
        facts.merge!(stand_ins: [], class_checks: nil, other_holders: [], odd_defaults: nil, library_writes: nil, core_places: nil, nil_answers: nil, class_answers: nil, literal_answers: nil, every_answers: nil, name_definers: [])
      else
        facts_of_every_class(facts, asked, root, models, cache)
      end
      File.write(path, JSON.generate(facts))
    end

    # The facts that take most of the time of a read, from what every class of
    # the process answers. Nothing else of the read stands on them.
    # @rbs facts: Hash[Symbol, untyped]
    # @rbs asked: Hash[String, untyped]
    # @rbs root: String
    # @rbs models: Array[untyped]
    # @rbs cache: String
    #: (Hash[Symbol, untyped], Hash[String, untyped], String, Array[untyped], String) -> void
    def self.facts_of_every_class(facts, asked, root, models, cache)
      # It loads every class of Rails, which no other fact may see.
      facts[:stand_ins] = stand_ins
      facts[:class_checks] = class_checks((facts[:namespaces] || []).to_set { _1[:name] })
      facts[:other_holders] = other_holders
      facts[:odd_defaults] = odd_defaults
      facts[:library_writes] = library_writes
      facts[:core_places] = asked["core_places"] && { asked: asked["core_places"].fetch("asked"), replaced: replaced_core(asked["core_places"].fetch("methods")) }
      # After all of the library code: a part of it may add a method to nil.
      facts[:nil_answers] = nil_answers
      facts[:class_answers] = class_answers
      facts[:literal_answers] = literal_answers
      facts[:every_answers] = answers = (_ = every_answers(root, models, cache)) #: Hash[String, Hash[Symbol, untyped]]
      facts[:name_definers] = name_definers(root, answers.keys | answers.each_value.flat_map { _1.fetch(:leans) }, cache)
    end

    # The gems that make up Rails. A file of one is never required for a
    # test helper: what Rails' test parts give comes from contracts, and
    # `rails/test_help` keeps the test database's schema on require.
    RAILS_GEMS = %w[
      rails railties activesupport activemodel activerecord actionpack actionview
      activejob actionmailer actioncable activestorage actiontext actionmailbox
    ].freeze #: Array[String]

    # A module function copies the method. Checking only its private
    # original misses a replacement on the module itself. The macros
    # must also be the ones the matcher class actually receives.
    # @rbs key: String
    # @rbs name: String
    #: (String, String) -> bool
    def self.matcher_receiver?(key, name)
      if key.start_with?("RSpec::Support::")
        support = Object.const_get("RSpec::Support::WithKeywordsWhenNeeded")
        copy = support.public_method(name)
        return copy.owner == support.singleton_class && copy.source_location == support.instance_method(name).source_location
      end

      matcher = Object.const_get("RSpec::Matchers::DSL::Matcher")
      return false unless matcher.public_method(:new).owner == Class

      if key.start_with?("RSpec::Matchers::DSL::Macros#")
        return matcher.method(name).owner == Object.const_get("RSpec::Matchers::DSL::Macros")
      end

      matcher.instance_method(name).owner == matcher
    rescue NameError
      false
    end

    # The classes that declare attributes and have no table (Forms), nil
    # where the app does not ask for their types or has none.
    # @rbs root: String
    #: (String) -> Array[Hash[Symbol, untyped]]?
    def self.forms(root)
      return nil unless Sigfactory.infer_types

      require_relative "booted/forms"
      Forms.read(root)
    end

    # What the app's GraphQL schemas hand to each resolver and input object
    # (GraphqlArguments), nil where the app does not ask for their types or
    # has no schema.
    #: () -> Hash[Symbol, untyped]?
    def self.graphql
      return nil unless Sigfactory.infer_types

      require_relative "booted/graphql_arguments"
      GraphqlArguments.read
    end

    # The classes that the arguments' types name.
    # @rbs graphql: Hash[Symbol, untyped]?
    #: (Hash[Symbol, untyped]?) -> Array[String]
    def self.graphql_values(graphql)
      return [] unless graphql

      (graphql.fetch(:arguments) + graphql.fetch(:readers)).flat_map { _1.fetch(:reads) || [] }.grep(/\A::/).map { _1.delete_prefix("::") }.uniq
    end

    # What graphql-ruby runs the block of `field`, `argument`, and an enum's
    # `value` on, whether the app asks for the types of the arguments or not.
    #: () -> Array[String]
    def self.graphql_definitions
      defined?(::GraphQL::Schema::Field) ? ["GraphQL::Schema::Field", "GraphQL::Schema::Argument", "GraphQL::Schema::EnumValue"] : []
    end

    # The endpoints of the Grape APIs the app holds (Endpoints), nil where
    # it has none.
    # @rbs root: String
    #: (String) -> Hash[Symbol, untyped]?
    def self.endpoints(root)
      require_relative "booted/endpoints"
      require_relative "booted/entities"
      found = Endpoints.read(root, ->(name, method) { method_fact(name, false, "public", method) })
      return found unless found

      return found.merge(inputs: Endpoints.inputs(root), entities: Entities.read || [], answering: Entities.answering) if Sigfactory.infer_types

      none = [] #: Array[Hash[Symbol, untyped]]
      found.merge(inputs: none, entities: none, answering: none)
    end

    # The classes and modules that code run on an endpoint names or calls
    # on: the endpoint, the scope of a params block, and the helpers.
    # @rbs endpoints: Hash[Symbol, untyped]?
    #: (Hash[Symbol, untyped]?) -> Array[String]
    def self.endpoint_classes(endpoints)
      return [] unless endpoints

      ["Grape::Endpoint", "Grape::Validations::ParamsScope", "ActiveSupport::HashWithIndifferentAccess", *endpoints.fetch(:helpers).flat_map { _1.fetch(:modules) }].uniq
    end

    # Each file the app's test helpers require by a literal name, as asked:
    # required when it is a lib file of a gem in the app's bundle, never a
    # file of the app and never one of Rails, with the modules asked about
    # that answer once it is, each with the first require that ran, and
    # described as an outside one less the ones read already. A module
    # the app's boot loaded answers with the first require too: the helper
    # would have loaded it, as Bundler.require does for a gem of the test
    # group. The classes and modules the checked code names, as missing
    # lists them, that answer only once a file is required are described
    # with it too, but are not modules for a spec group. A require that
    # raises or exits is kept with the class of the error, and nothing else.
    # The requires run in a child process that cannot reach a database:
    # any gem's file may connect when it loads, as Rails' own test helper
    # does, and nothing a require changes reaches the facts but the plain
    # names the child writes back.
    # @rbs asked: Hash[String, untyped]?
    # @rbs reader: Namespaces
    # @rbs declared: Set[String]
    # @rbs known: Array[Hash[Symbol, untyped]]
    # @rbs missing: Array[Hash[String, untyped]]
    #: (Hash[String, untyped]?, Namespaces, Set[String], Array[Hash[Symbol, untyped]], ?Array[Hash[String, untyped]]) -> Array[Hash[Symbol, untyped]]
    def self.test_libraries(asked, reader, declared, known, missing = [])
      return [] unless asked

      requires = asked.fetch("requires") #: Array[Hash[String, String]]
      return [] if requires.empty?
      none = [] #: Array[untyped]
      no_dependencies = {} #: Hash[String, Array[String]]
      unless Process.respond_to?(:fork)
        return requires.map { { feature: _1.fetch("feature"), helper: _1.fetch("helper"), gem: nil, skipped: "this Ruby cannot fork a process that keeps the database away", error: nil, modules: none, group_modules: none, group_bodies: none, group_dependencies: no_dependencies, outside: none, named: none, patch_bodies: none, patch_methods: none, patches: none, includes: none, changed: none } }
      end

      from, to = IO.pipe
      pid = fork do
        from.close
        found = begin
          refuse_databases
          helper_requires(requires, asked.fetch("modules"), reader, declared, known, missing, asked).each { installed(_1, reader) }
        rescue Exception => e # rubocop:disable Lint/RescueException
          requires.map { { feature: _1.fetch("feature"), helper: _1.fetch("helper"), gem: nil, skipped: nil, error: e.class.name, modules: none, group_modules: none, group_bodies: none, group_dependencies: no_dependencies, outside: none, named: none, patch_bodies: none, patch_methods: none, patches: none, includes: none, changed: none } }
        end
        to.write(JSON.generate(found))
        to.close
        exit!(0)
      end
      to.close
      text = from.read
      from.close
      Process.wait(pid)
      JSON.parse(text, symbolize_names: true)
    end

    # The constants each asked file brings, by the name `require` takes: of
    # the ones the checked code names and the booted app does not answer,
    # the ones that answer once the file is required, as written. A name
    # counts only where every place that writes it finds it. A file that is
    # no lib file of a gem in the app's bundle, one of Rails, and one whose
    # require raises bring none. Each require runs in a child process of its
    # own that cannot reach a database, so what one brings is not taken for
    # another's. One that asks where a name stands is answered here.
    # @rbs features: Array[String]
    # @rbs reader: Namespaces
    # @rbs missing: Array[Hash[String, untyped]]
    #: (Array[String], Namespaces, Array[Hash[String, untyped]]) -> Hash[String, Array[String]]
    def self.required_constants(features, reader, missing)
      none = [] #: Array[String]
      features.to_h do |feature|
        next [feature, at_the_top(feature)] if feature.include?(" in ")

        spec = Gem.loaded_specs.each_value.find { |gem| gem.full_require_paths.any? { File.file?(File.join(_1, "#{feature}.rb")) } }
        next [feature, none] if missing.empty? || spec.nil? || RAILS_GEMS.include?(spec.name) || !Process.respond_to?(:fork)

        from, to = IO.pipe
        pid = fork do
          from.close
          found = begin
            refuse_databases
            require feature
            missing.group_by { _1.fetch("path") }.select { |_, rows| rows.all? { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) } }.keys
          rescue Exception # rubocop:disable Lint/RescueException
            none
          end
          to.write(JSON.generate(found))
          to.close
          exit!(0)
        end
        to.close
        text = from.read
        from.close
        Process.wait(pid)
        [feature, JSON.parse(text)]
      end
    end

    # Whether Ruby finds a name of two parts or more at the top from a body
    # that is written with a compact name: `Robot::CallJob in Customer::Robot`
    # gives `Robot::CallJob` where no body around it has a Robot, and neither
    # has anything that the innermost one descends from or mixes in. Ruby looks
    # a bare name up so, private constants and modules with no name included.
    # @rbs question: String
    #: (String) -> Array[String]
    def self.at_the_top(question)
      path, *names = question.split(" in ")
      first = path.to_s[/\A\w+/].to_s
      bodies = names.map { Object.const_get(_1) }
      found = Object.const_get(first).equal?(bodies.fetch(0).const_get(first)) && bodies.none? { _1.const_defined?(first, false) }
      return [] unless found && path.to_s.match?(/\A\w+(?:::\w+)+\z/)

      # Read as code reads it, since const_get takes a private one too.
      Object.class_eval("::#{path}", __FILE__, __LINE__)
      [path.to_s]
    rescue Exception # rubocop:disable Lint/RescueException
      []
    end

    # How the app's Rake files run, as asked: the feature that Rake's
    # command requires is required, where it is a lib file of a gem in the
    # app's bundle, and the modules Ruby's main object is extended with
    # from then on are kept, since Rake loads a Rake file with `load` and
    # its top level runs on main. Those modules, what they mix in, and the
    # classes and modules the checked code names that answer only once the
    # feature is loaded, such as Rake::Task, are described as outside ones
    # less the ones read already. As with the test libraries, the require
    # runs in a child process that cannot reach a database, and only plain
    # names come back.
    # @rbs asked: Hash[String, untyped]?
    # @rbs reader: Namespaces
    # @rbs declared: Set[String]
    # @rbs known: Array[Hash[Symbol, untyped]]
    # @rbs missing: Array[Hash[String, untyped]]
    #: (Hash[String, untyped]?, Namespaces, Set[String], Array[Hash[Symbol, untyped]], Array[Hash[String, untyped]]) -> Hash[Symbol, untyped]?
    def self.rake_files(asked, reader, declared, known, missing)
      return nil unless asked

      feature = asked.fetch("feature") #: String
      none = [] #: Array[untyped]
      empty = { gem: nil, skipped: nil, error: nil, extends: none, outside: none } #: Hash[Symbol, untyped]
      return empty.merge(skipped: "this Ruby cannot fork a process that keeps the database away") unless Process.respond_to?(:fork)

      from, to = IO.pipe
      pid = fork do
        from.close
        found = begin
          refuse_databases
          rake_load(feature, reader, declared, known, missing, empty)
        rescue Exception => e # rubocop:disable Lint/RescueException
          empty.merge(error: e.class.name)
        end
        to.write(JSON.generate(found))
        to.close
        exit!(0)
      end
      to.close
      text = from.read
      from.close
      Process.wait(pid)
      JSON.parse(text, symbolize_names: true)
    end

    # What the child writes back for rake_files.
    # @rbs feature: String
    # @rbs reader: Namespaces
    # @rbs declared: Set[String]
    # @rbs known: Array[Hash[Symbol, untyped]]
    # @rbs missing: Array[Hash[String, untyped]]
    # @rbs empty: Hash[Symbol, untyped]
    #: (String, Namespaces, Set[String], Array[Hash[Symbol, untyped]], Array[Hash[String, untyped]], Hash[Symbol, untyped]) -> Hash[Symbol, untyped]
    def self.rake_load(feature, reader, declared, known, missing, empty)
      spec = Gem.loaded_specs.each_value.find { |gem| gem.full_require_paths.any? { File.file?(File.join(_1, "#{feature}.rb")) } }
      return empty.merge(skipped: "it is no lib file of a gem in the app's bundle") unless spec

      begin
        require feature
      rescue DatabaseRefused, ActiveRecord::ConnectionNotEstablished
        return empty.merge(gem: spec.name, skipped: "it touched the database on require")
      rescue ScriptError, StandardError, SystemExit => e
        return empty.merge(gem: spec.name, error: e.class.name)
      end
      extends = reader.extended(TOPLEVEL_BINDING.receiver)
      booted = known.to_set { _1.dig(:namespace, :name) }
      answered = missing.filter_map { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) }.uniq
      outside = reader.outside([], declared, extends + answered).reject { booted.include?(_1.dig(:namespace, :name)) }
      empty.merge(gem: spec.name, extends: extends, outside: outside)
    end

    # @rbs!
    #   self.@ran: Array[[String, untyped]]

    @ran = []

    # What a file that a library ran says of itself: the object it ran on.
    # @rbs object: untyped
    # @rbs path: String
    #: (untyped, String) -> void
    def self.ran(object, path)
      @ran << [path, object]
    end

    # Which object each asked file of the app runs on, where a library
    # reads the file as text (LibraryFiles). The library is asked, not its
    # source: in a child process that cannot reach a database, each path
    # holds a file in an empty folder whose one line hands self to ran, and
    # the library reads the files it would read in the app's folder. So no
    # line of the app's own files runs here. The classes the files ran on
    # come back as outside ones, each with the route helpers it answers,
    # as SitemapGenerator's interpreter includes them.
    # @rbs asked: Array[String]?
    # @rbs reader: Namespaces
    # @rbs declared: Set[String]
    # @rbs known: Array[Hash[Symbol, untyped]]
    #: (Array[String]?, Namespaces, Set[String], Array[Hash[Symbol, untyped]]) -> Hash[Symbol, untyped]?
    def self.library_files(asked, reader, declared, known)
      return nil if asked.nil? || asked.empty?

      none = [] #: Array[untyped]
      unread = ->(why) { { files: asked.map { { path: _1, owner: nil, reason: why } }, outside: none } } #: ^(String) -> Hash[Symbol, untyped]
      return unread.("this Ruby cannot fork a process that keeps the database away") unless Process.respond_to?(:fork)

      from, to = IO.pipe
      pid = fork do
        from.close
        found = begin
          refuse_databases
          library_files_run(asked, reader, declared, known)
        rescue Exception => e # rubocop:disable Lint/RescueException
          unread.("asking its library raised #{e.class.name}")
        end
        to.write(JSON.generate(found))
        to.close
        exit!(0)
      end
      to.close
      text = from.read
      from.close
      Process.wait(pid)
      JSON.parse(text, symbolize_names: true)
    end

    # What the child writes back for library_files.
    # @rbs asked: Array[String]
    # @rbs reader: Namespaces
    # @rbs declared: Set[String]
    # @rbs known: Array[Hash[Symbol, untyped]]
    #: (Array[String], Namespaces, Set[String], Array[Hash[Symbol, untyped]]) -> Hash[Symbol, untyped]
    def self.library_files_run(asked, reader, declared, known)
      root = File.realpath(Rails.root.to_s)
      raised = {} #: Hash[String, String]
      # Here and not at the top of this file: the facts name the standard
      # libraries the booted app has loaded.
      require "tmpdir"
      require "fileutils"
      Dir.mktmpdir do |dir|
        dir = File.realpath(dir)
        asked.each do |path|
          FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
          File.write(File.join(dir, path), "::Sigfactory::Reflect.ran(self, #{path.dump})\n")
        end
        Dir.chdir(dir) do
          asked.group_by { _1[%r{\Aconfig/(\w+)}, 1].to_s }.each do |library, paths|
            FILE_RUNNERS.fetch(library).call(root, dir, paths)
          rescue ScriptError, StandardError, SystemExit => e
            paths.each { raised[_1] = "asking its library raised #{e.class.name}" }
          end
        end
      end
      files = asked.map do |path|
        owner, reason = file_owner(@ran.filter_map { |ran, object| object if ran == path }) #: [String?, String?]
        { path: path, owner: owner, reason: owner ? nil : raised[path] || reason }
      end
      owners = files.filter_map { _1[:owner] }.uniq
      booted = known.to_set { _1.dig(:namespace, :name) }
      outside = reader.outside([], declared, owners).filter_map do |row|
        name = row.dig(:namespace, :name)
        if owners.include?(name) then row.merge(namespace: row[:namespace].merge(url_helpers: reader.url_helpers_in(name)))
        elsif !booted.include?(name) then row
        end
      end
      { files: files, outside: outside }
    end

    # The class of the objects a file ran on, or nil with why there is not
    # one that says all of them. An object with methods or modules of its
    # own answers what no class does.
    # @rbs objects: Array[untyped]
    #: (Array[untyped]) -> [String?, String?]
    def self.file_owner(objects)
      return [nil, "no library of the app reads it"] if objects.empty?

      names = objects.map do |object|
        klass = Kernel.instance_method(:class).bind_call(object)
        own = Kernel.instance_method(:singleton_class).bind_call(object)
        methods = own.instance_methods(false) + own.private_instance_methods(false)
        return [nil, "it runs on an object with methods of its own"] unless methods.empty? && own.ancestors - klass.ancestors == [own]

        Module.instance_method(:name).bind_call(klass)
      end.uniq
      return [nil, "it runs on objects of several classes"] unless names.one?

      names.first ? [names.first, nil] : [nil, "it runs on an object of a class with no name"]
    end

    # Whether the app's bundle holds the file of a feature.
    # @rbs feature: String
    #: (String) -> bool
    def self.bundled?(feature)
      Gem.loaded_specs.each_value.any? { |gem| gem.full_require_paths.any? { File.file?(File.join(_1, "#{feature}.rb")) } }
    end

    # How each library is asked to read the files of its name under
    # config/, given the app's root, the folder that stands for it, which
    # is the current one, and the paths of the files there.
    FILE_RUNNERS = {
      # importmap-rails draws the paths of its configuration on the app's
      # own map. Only a path the app's boot drew counts.
      "importmap" => lambda do |root, dir, paths|
        application = Rails.application
        next unless application.respond_to?(:importmap) && application.config.respond_to?(:importmap)

        drawn = application.config.importmap.paths.map { File.expand_path(_1.to_s, root) }
        drawn = drawn.map { File.exist?(_1) ? File.realpath(_1) : _1 }
        paths.each { |path| application.importmap.draw(File.join(dir, path)) if drawn.include?(File.realpath(File.join(root, path))) }
      end,
      # Puma reads config/puma/<environment>.rb, or config/puma.rb where
      # there is none, so it is asked once for each environment that has a
      # file and once for one that has none.
      "puma" => lambda do |_root, _dir, paths|
        next unless bundled?("puma/configuration")

        require "puma"
        require "puma/configuration"
        names = paths.filter_map { _1[%r{\Aconfig/puma/(.+)\.rb\z}, 1] }
        none = "none"
        none += "_" while names.include?(none)
        [*names, none].each { Object.const_get("Puma::Configuration").new({ environment: _1 }).load }
      end,
      # SitemapGenerator's Rake tasks run config/sitemap.rb of the app's
      # root, as SitemapGenerator.app gives it.
      "sitemap" => lambda do |root, dir, _paths|
        next unless bundled?("sitemap_generator")

        require "sitemap_generator"
        generator = Object.const_get("SitemapGenerator")
        application = generator.app
        next unless File.realpath(application.root.to_s) == root

        application.define_singleton_method(:root) { Pathname.new(dir) }
        generator.const_get(:Interpreter).run
      end
    }.freeze #: Hash[String, ^(String, String, Array[String]) -> void]

    # A library can define a module without enabling its feature. Read
    # the filters as data so no example group or application hook runs.
    # @rbs entries: untyped
    # @rbs name: String
    # @rbs type: String
    #: (untyped, String, String) -> bool
    def self.registered_group?(entries, name, type)
      return false unless entries.is_a?(Array)

      entries.any? do |mod, filters|
        mod.is_a?(Module) && Namespaces::MODULE_NAME.bind_call(mod) == name && filters == { type: type.to_sym }
      end
    end

    # Adds to the rows of the group modules what one gives a class that
    # includes it and does not hold itself: rspec-rails defines `refute` on
    # each group, and a feature group includes the app's route helpers, both
    # in a block that runs on the include. So the row of a module says what
    # a group with it answers. The class it is included in here belongs to no
    # run of RSpec, and this runs last, in the process that is thrown away,
    # so nothing else that is read can see what the blocks did.
    # @rbs entry: Hash[Symbol, untyped]
    # @rbs reader: Namespaces
    #: (Hash[Symbol, untyped], Namespaces) -> void
    def self.installed(entry, reader)
      names = entry[:group_modules] #: Array[String]
      rows = entry[:outside] #: Array[Hash[Symbol, untyped]]
      rows.each do |row|
        described = row[:namespace] #: Hash[Symbol, untyped]
        next unless names.include?(described[:name]) && defined?(::RSpec::Core::ExampleGroup)

        group = Class.new(Object.const_get("RSpec::Core::ExampleGroup")) #: untyped
        begin
          group.include(Object.const_get(described[:name]))
        rescue ScriptError, StandardError
          next
        end
        held = described[:defined_methods].reject { _1[:singleton] }.to_set { _1[:name] } #: Set[String]
        given = reader.written_on(group).reject { _1[:name].start_with?("_") || held.include?(_1[:name]) }
        described[:defined_methods] = (described[:defined_methods] + given).sort_by { [_1[:singleton] ? 1 : 0, _1[:name]] }
        described[:url_helpers] ||= reader.url_helpers_of(group)
      end
    end

    # The modules RSpec's configuration includes in every group, and in
    # each group of a type, as `config.include Capybara::DSL, type:
    # :feature` registers them, by whatever library. An entry with any
    # other filter, or a module with no name, is left out: which groups it
    # joins is not read. The table is read as data, so nothing runs.
    #: () -> Array[[String, String?]]
    def self.registered_modules
      return [] unless defined?(::RSpec::Core)

      config = Object.const_get("RSpec").instance_variable_get(:@configuration)
      entries = config&.instance_variable_get(:@include_modules)&.instance_variable_get(:@items_and_filters)
      return [] unless entries.is_a?(Array)

      entries.filter_map do |mod, filters|
        next unless mod.is_a?(Module) && filters.is_a?(Hash)

        name = Namespaces::MODULE_NAME.bind_call(mod) or next
        type = filters[:type]
        next unless filters.empty? || (filters.keys == [:type] && type.is_a?(Symbol))

        [name, type&.to_s] #: [String, String?]
      end.uniq
    end

    # Compare literal directory names and choices only. Never run a
    # regular expression from the application.
    # @rbs expected: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.group_folders?(expected)
      mappings = Object.const_get("RSpec::Rails::DIRECTORY_MAPPINGS")
      return false unless mappings.is_a?(Hash)

      found = {} #: Hash[String, String]
      mappings.each do |type, parts|
        return false unless type.is_a?(Symbol) && parts.is_a?(Array) && parts.size == 2 && parts.first == "spec"

        path = parts.last
        return false unless path.is_a?(String) && path.match?(/\A(?:\w+|\(\w+(?:\|\w+)+\))\z/)

        path.delete("()").split("|").each { |folder| found[folder] ||= type.to_s }
      end
      expected.all? { |folder, type| found[folder] == type }
    rescue NameError
      false
    end

    # Raised where a require in the child reaches for a database.
    class DatabaseRefused < StandardError; end

    # Leaves the child no database: the pools it took over from the boot are
    # dropped without closing what the parent holds, and a new connection,
    # through the pools or by establish_connection, raises.
    #: () -> void
    def self.refuse_databases
      return unless defined?(ActiveRecord::Base)

      handler = ActiveRecord::Base.connection_handler
      handler.connection_pool_list.each(&:discard!)
      ActiveRecord::Base.connection_handler = ActiveRecord::ConnectionAdapters::ConnectionHandler.new
      refuse = Module.new do
        define_method(:establish_connection) { |*, **| Kernel.raise DatabaseRefused, "touched the database on require" }
        define_method(:connection_pool) { Kernel.raise DatabaseRefused, "touched the database on require" }
      end
      ActiveRecord::Base.singleton_class.prepend(refuse)
    end

    # The child never runs the helper. Only trust its search path for the
    # ordinary Rails preamble. Any other code, including a relative require,
    # could change how the helper or the assertions are loaded.
    #: (String) -> bool
    def self.query_helper?(text)
      lines = text.each_line.map(&:strip).reject { _1.empty? || _1.start_with?("#") }
      lines.shift if lines.first&.match?(/\AENV\[(["'])RAILS_ENV\1\] *(?:\|\|)?= *(["'])test\2\z/)
      [%q[require_relative "../config/environment"], %q[require_relative '../config/environment']].include?(lines.first.to_s) &&
        [%q[require "rails/test_help"], %q[require 'rails/test_help']].include?(lines[1].to_s)
    end

    # Rails uses a feature name. An earlier load path entry or a feature
    # already loaded from elsewhere can give a different file.
    #: (String, String) -> bool
    def self.fixture_feature?(feature, file)
      suffix = "/#{feature}.rb"
      $LOAD_PATH.resolve_feature_path(feature) == [:rb, file] &&
        $LOADED_FEATURES.none? { |path| path.end_with?(suffix) && path != file }
    end

    # The class that Rails mixes the fixtures of the tests into.
    FIXTURE_TEST = "ActiveSupport::TestCase" #: String

    # What `rails/test_help` mixes into the class of the app's tests, so that
    # `fixtures :all` and `self.use_transactional_tests = false` stand there.
    # The file itself is not required, since it keeps the test database's
    # schema; its line for the fixtures is run in this process instead, which
    # ends after the requires. The modules the signatures do not declare are
    # described; the class is read again with every row a require changed.
    # @rbs reader: Namespaces
    # @rbs declared: Set[String]
    # @rbs seen: Set[String]
    #: (Namespaces, Set[String], Set[String], String?) -> Array[Hash[Symbol, untyped]]
    def self.fixture_tests(reader, declared, seen, helper_path)
      return [] unless defined?(::ActiveRecord::Base) && reader.holds?(FIXTURE_TEST)

      Object.const_get(FIXTURE_TEST).include(Object.const_get("ActiveRecord::TestFixtures"))
      names = ["ActiveRecord::TestFixtures", "ActiveRecord::TestFixtures::ClassMethods"]
      # Read the small assertion module in this child. Requiring
      # rails/test_help itself would also maintain the test database.
      rails = Gem.loaded_specs["railties"]
      record = Gem.loaded_specs["activerecord"]
      if rails && record && helper_path == Inputs::QUERY_HELPER && query_helper?(Inputs.text(File.join(Rails.root.to_s, Inputs::QUERY_HELPER)))
        helper = File.join(rails.full_gem_path, "lib/rails/test_help.rb")
        queries = File.join(record.full_gem_path, "lib/active_record/testing/query_assertions.rb")
        if fixture_feature?("rails/test_help", helper) && fixture_feature?("active_record/testing/query_assertions", queries)
          hook = <<~RUBY
            if defined?(ActiveRecord::Base)
              require "active_record/testing/query_assertions"
              ActiveSupport.on_load(:active_support_test_case) do
                include ActiveRecord::TestDatabases
                include ActiveRecord::TestFixtures
                include ActiveRecord::Assertions::QueryAssertions
          RUBY
          if File.read(helper).include?(hook)
            require queries
            name = "ActiveRecord::Assertions::QueryAssertions"
            Object.const_get(FIXTURE_TEST).include(Object.const_get(name))
            names << name
          end
        end
      end
      reader.outside([], declared, names).reject { seen.include?(_1.dig(:namespace, :name)) }
    rescue NameError, DatabaseRefused, ActiveRecord::ConnectionNotEstablished
      []
    end

    # What the child writes back: each asked file, required where it may
    # be, with the modules that answer from then on.
    # @rbs requires: Array[Hash[String, String]]
    # @rbs modules: Array[String]
    # @rbs reader: Namespaces
    # @rbs declared: Set[String]
    # @rbs known: Array[Hash[Symbol, untyped]]
    # @rbs asked: Hash[String, untyped]
    # @rbs missing: Array[Hash[String, untyped]]
    #: (Array[Hash[String, String]], Array[String], Namespaces, Set[String], Array[Hash[Symbol, untyped]], Array[Hash[String, untyped]], Hash[String, untyped]) -> Array[Hash[Symbol, untyped]]
    def self.helper_requires(requires, modules, reader, declared, known, missing, asked)
      booted = known.to_set { _1.dig(:namespace, :name) }
      seen = booted.dup
      given = [] #: Array[String]
      named = [] #: Array[String]
      mixed = reader.mixed(declared)
      registered = registered_modules
      rows = known.dup
      # @type var libraries: Array[Hash[Symbol, untyped]]
      libraries = requires.map do |wanted|
        feature = wanted.fetch("feature")
        entry = { feature: feature, helper: wanted.fetch("helper"), gem: nil, skipped: nil, error: nil, modules: [], group_modules: [], group_bodies: [], group_dependencies: {}, outside: [], named: [], patch_bodies: [], patch_methods: [], patches: [], includes: [], changed: [] } #: Hash[Symbol, untyped]
        spec = Gem.loaded_specs.each_value.find { |gem| gem.full_require_paths.any? { File.file?(File.join(_1, "#{feature}.rb")) } }
        next entry.merge(skipped: "it is no lib file of a gem in the app's bundle") unless spec
        if RAILS_GEMS.include?(spec.name)
          fixtures = feature == "rails/test_help" ? fixture_tests(reader, declared, seen, (wanted.fetch("helper") if asked["direct_tests"])) : [] #: Array[Hash[Symbol, untyped]]
          mixed = reader.mixed(declared) if fixtures.any?
          seen.merge(fixtures.map { _1.dig(:namespace, :name) })
          rows.concat(fixtures)
          next entry.merge(gem: spec.name, named: fixtures, skipped: "it is a file of a Rails component, whose test parts come from contracts, not from a require")
        end

        begin
          require feature
        rescue DatabaseRefused, ActiveRecord::ConnectionNotEstablished
          next entry.merge(gem: spec.name, skipped: "it touched the database on require")
        rescue ScriptError, StandardError, SystemExit => e
          next entry.merge(gem: spec.name, error: e.class.name)
        end
        # What the require mixed into a class or module that a signature
        # declares and that was there before it, as Mocha's test helper
        # mixes its stubs into Object: true in the test process only.
        now = reader.mixed(declared)
        patches = now.filter_map { |name, found| (before = mixed[name]) && (added = found - before).any? ? reader.patch_of(name, declared, added) : nil }
        mixed = now
        joined = registered_modules
        includes = (joined - registered).select { |name, _| reader.holds?(name) }
        registered = joined
        answering = modules.select { reader.holds?(_1) } - given
        if feature == "rspec/core/mocking_adapters/rspec" && !reader.rspec_mocks?
          next entry.merge(gem: spec.name, skipped: "the adapter does not include the mock methods")
        end
        given.concat(answering)
        # Group modules are conditional. Keep them out of the list of
        # modules that every group receives, even when boot loaded them.
        groups = [] #: Array[String]
        if feature == "rspec/rails" && spec.name == "rspec-rails"
          names = asked.fetch("groups") #: Hash[String, String]
          shared = asked.fetch("shared") #: Array[String]
          config = Object.const_get("RSpec").instance_variable_get(:@configuration)
          entries = config&.instance_variable_get(:@include_modules)&.instance_variable_get(:@items_and_filters)
          groups = shared.select { reader.holds?(_1) } + names.filter_map do |type, name|
            name if reader.holds?(name) && registered_group?(entries, name, type)
          end
          entry[:group_modules] = groups
          answers = bodies(asked.fetch("group_bodies"), Dir.pwd) || []
          # The directory table is a constant, outside the reviewed
          # inference method. A different table can change the first match.
          unless group_folders?(asked.fetch("folders"))
            answers.each do |answer|
              next unless answer[:key].include?("infer_spec_type_from_file_location!")

              answer.merge!(state: "unsettled", detail: "the spec directory mappings differ")
            end
          end
          # The library can refer to the assertion module by a second constant.
          # The adapter installs only names the assertion object answers.
          # Do not include it in an invented group here: that would run hooks.
          delegates = asked.fetch("delegates") #: Array[Hash[String, untyped]]
          delegates.each do |rule|
            sources = rule.fetch("sources") #: Array[String]
            next unless sources.all? do |source|
              owner, _, name = source.partition("#")
              target = Object.const_get(owner)
              Module === target && Module.instance_method(:public_method_defined?).bind_call(target, name)
            rescue NameError, LoadError
              false
            end

            answers.concat(bodies(rule.fetch("bodies"), Dir.pwd) || [])
          end
          entry[:group_bodies] = answers.uniq
          dependencies = groups.to_h { [_1, reader.concern_dependencies(_1)] }.reject { _2.empty? }
          entry[:group_dependencies] = dependencies
        end
        # The helper, not the app boot, may first load the matcher DSL.
        # A replacement on the receiver can hide even an unchanged DSL.
        if answering.include?("RSpec::Matchers")
          owner = Object.const_get("RSpec::Matchers")
          answers = bodies(asked.fetch("matcher_bodies"), Dir.pwd) || []
          answers.each do |answer|
            name = answer.fetch(:key).split(/[.#]/).last.to_s.split("@").first.to_s
            key = answer.fetch(:key)
            if key.start_with?("RSpec::Matchers::DSL::", "RSpec::Support::")
              next if matcher_receiver?(key, name)

              answer.merge!(state: "displaced", detail: "the matcher uses a different method")
              next
            end
            held = owner.respond_to?(name) ? owner.method(name) : nil #: Method?
            # The public alias wrapper forwards straight to the DSL.
            if name == "alias_matcher" && held && held.owner == owner.singleton_class
              held = held.super_method
            end
            next if defined?(::RSpec::Matchers::DSL) && held&.owner == Object.const_get("RSpec::Matchers::DSL")

            answer.merge!(state: "displaced", detail: "the matcher module does not answer with the DSL")
          end
          entry[:group_bodies] = [*entry[:group_bodies], *answers]
        end
        depended = (entry[:group_dependencies].values.flatten - groups).uniq #: Array[String]
        entered = includes.map(&:first).uniq
        entered.each do |name|
          behind = reader.concern_dependencies(name)
          entry[:group_dependencies] = entry[:group_dependencies].merge(name => behind) unless behind.empty?
          depended |= behind
        end
        described = reader.outside([], declared, answering + groups + depended + entered).reject { seen.include?(_1.dig(:namespace, :name)) }
        seen.merge(described.map { _1.dig(:namespace, :name) })
        answered = missing.filter_map { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) }.uniq - named
        answered |= patches.flat_map { _1[:includes] + _1[:extends] + _1[:prepends] } - named
        named.concat(answered)
        # A name may also be a module asked about, which the rows of the
        # modules describe only where a spec group can include it.
        found = reader.outside([], declared, answered).reject { booted.include?(_1.dig(:namespace, :name)) }
        rows.concat(described, found)
        entry.merge(gem: spec.name, modules: answering, outside: described, named: found, patches: patches, includes: includes.map { |name, type| { module: name, type: type } })
      end
      # A later require can add a method to a module that was described
      # before it, as capybara/rspec gives RSpec itself `feature`. Only the
      # rows it changed are kept, once every require has run. The parts of
      # Rails stay as the boot left them: the app's own code runs on those.
      # The class of its tests is none of them (fixture_tests).
      read = rows.reject { RAILS_GEMS.include?(_1[:library].to_s) && _1.dig(:namespace, :name) != FIXTURE_TEST }.to_h { [_1.dig(:namespace, :name), _1] } #: Hash[String, Hash[Symbol, untyped]]
      changed = reader.outside([], declared, read.keys).select { (row = read[_1.dig(:namespace, :name)]) && row[:namespace].except(:constants) != _1[:namespace].except(:constants) }
      libraries.last&.store(:changed, changed)
      # A later helper can replace a method the first one supplied.
      # Ask only after the last require, and only about new patch modules.
      rules = asked.fetch("patches") #: Array[Hash[String, untyped]]
      libraries.each do |library|
        patches = library.fetch(:patches) #: Array[Hash[Symbol, untyped]]
        names = patches.flat_map { _1[:includes] + _1[:extends] + _1[:prepends] }.to_set
        members = rules.select { names.include?(_1.fetch("owner")) && !booted.include?(_1.fetch("owner")) }
        next if members.empty?

        library[:patch_bodies] = bodies(members.flat_map { _1.fetch("bodies") }.uniq, Dir.pwd) || []
        library[:patch_methods] = typed_methods(members, Dir.pwd) || []
      end
      libraries
    end

    # The forms a value of an expansion has to fit: a scope and a singular
    # go into a method's name, and a model and a listed class are class
    # names, as is an application.
    EXPANSION_FORMS = {
      "attribute" => /\A[a-z_]\w*\z/, "scope" => /\A[a-z_]\w*\z/, "model" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/,
      "listed" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/, "singular" => /\A[a-z_]\w*\z/,
      "reader" => /\A[a-z_]\w*\z/, "text" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/,
      "application" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/, "accessor" => /\A[a-z_]\w*\z/,
      "names" => /\A(?::[a-z_]\w*|"[a-z_]\w*")(?: \| (?::[a-z_]\w*|"[a-z_]\w*"))*\z/,
      "traits" => /\A(?:untyped|\((?::[a-z_]\w*|"[a-z_]\w*")(?: \| (?::[a-z_]\w*|"[a-z_]\w*"))*\))\z/,
      "templates" => /\A(?:bot|(?::[a-z_]\w*|"[a-z_]\w*")(?: \| (?::[a-z_]\w*|"[a-z_]\w*"))*)\z/,
      "partials" => /\A(?:bot|(?::[a-z_]\w*|"[a-z_]\w*")(?: \| (?::[a-z_]\w*|"[a-z_]\w*"))*)\z/,
      "statement" => %r{\A(?:[a-z_]\w*[?!]?|\*\*|[<>]=?|<<|>>|\[\]|[&|^~+\-*/%])\z}, "element" => /\A[a-z]\w*\z/, "void" => /\A[a-z]\w*\z/, "controller" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/, "parameters" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/, "strategy" => /\A[a-z_]\w*\z/, "connection" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/, "definition" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/, "table" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/,
      "routes" => /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/, "above" => /\A[A-Z]\w*(?:::[A-Z]\w*)*(?: [A-Z]\w*(?:::[A-Z]\w*)*)*\z/, "beside" => /\A[A-Z]\w*(?:::[A-Z]\w*)*(?: [A-Z]\w*(?:::[A-Z]\w*)*)*\z/, "told" => /\A(?:plain|own)\z/,
      "apart" => /\A(?:[A-Z]\w*(?: [A-Z]\w*)*)?\z/, "hooked" => /\A(?:[A-Z]\w*(?: [A-Z]\w*)*)?\z/
    }.freeze #: Hash[String, Regexp]

    # The keys each value of an expansion fills, which a template of it
    # may name.
    EXPANSION_FILLS = {
      "devise_mappings" => %w[model scope],
      "devise_mailers" => %w[above apart beside hooked listed model told],
      "delegated_types" => %w[listed model singular],
      "rich_texts" => %w[model reader text],
      "models" => %w[model],
      "sqlite_models" => %w[model],

      "configured_application" => %w[application],
      "rails_application" => %w[application],
      "application_routes" => %w[application routes],
      "rails_root" => [], #: Array[String]
      "rails_environment" => [], #: Array[String]
      "text_inquirer" => [], #: Array[String]
      "mail_delivery_jobs" => [], #: Array[String]
      "content_sanitizer" => [], #: Array[String]
      "fixture_sets" => %w[accessor model names],
      "unsettled_fixture_sets" => %w[accessor],
      "factory_attributes" => %w[accessor],
      "factory_saved" => %w[model names strategy],
      "factory_saved_traited" => %w[model names strategy traits],
      "factory_unsaved" => %w[model names strategy],
      "factory_unsaved_traited" => %w[model names strategy traits],
      "factory_called_back" => %w[model names strategy],
      "factory_called_back_traited" => %w[model names strategy traits],
      "migration_statements" => %w[statement],
      "migration_tables" => %w[definition table],
      "forwarded_time_methods" => %w[statement],
      "forwarded_number_methods" => %w[statement],
      "route_parameters" => %w[controller names parameters],
      "plain_renders" => [], #: Array[String]
      "controller_renders" => %w[controller partials templates],
      "controller_helpers" => %w[controller],
      "attachment_names" => %w[names],
      "default_time_zone" => [], #: Array[String]
      "current_time" => [], #: Array[String]
      "zoned_times" => [], #: Array[String]
      "whole_responses" => [], #: Array[String]
      "plain_verifiers" => [], #: Array[String]
      "token_models" => %w[model],
      "password_models" => %w[model],
      "password_tokens" => %w[attribute model],
      "tag_elements" => %w[element],
      "void_tag_elements" => %w[void],
      "plain_strings" => [], #: Array[String]
      "string_inclusion" => [], #: Array[String]
      "current_instance_keys" => [], #: Array[String]
      "transliterated_strings" => [], #: Array[String]
      "array_indexes" => [], #: Array[String]
      "plain_lists" => [], #: Array[String]
      "library_digests" => [], #: Array[String]
      "library_json" => [], #: Array[String]
      "library_base64" => [], #: Array[String]
      "library_plain_text" => [], #: Array[String]
      "library_rich_text" => [], #: Array[String]
      "retried_requests" => [] #: Array[String]
    }.freeze #: Hash[String, Array[String]]

    # The keys the first overload of a controller's render takes, as the
    # controller renders contract writes them, and the template it names
    # first.
    RENDER_KEYS = %w[action template partial plain html body status layout formats content_type locals location].freeze #: Array[String]

    # The values a template of a shipped contract is filled with, by the
    # name the template gives (its `expands`), each read from the booted
    # app as the scope and the model it fills. A library that defines
    # methods for each value at boot keeps the values here, and the
    # template's names are the ones it made for them.
    EXPANSIONS = {
      # Devise defines current_<scope> and its other helpers for each
      # mapping that devise_for made; the mapping's class is the user it
      # signs in. Devise.mappings is keyed by the scope.
      "devise_mappings" => lambda do
        next [] unless Object.const_defined?(:Devise)

        devise = Object.const_get(:Devise) #: untyped
        next [] unless devise.respond_to?(:mappings)

        devise.mappings.values.map { { "scope" => _1.name.to_s, "model" => _1.class_name.to_s } }
      end,
      # Active Record's delegated_type defines <singular>? and <singular>
      # on the model for each class its list names, and keeps the list in
      # the class method <role>_types, which it defines on the model
      # itself. The singular is the name Active Record makes of the class.
      "delegated_types" => lambda do
        next [] unless defined?(ActiveRecord::Base)

        ActiveRecord::Base.descendants.select(&:name).sort_by(&:name).flat_map do |model|
          model.reflect_on_all_associations(:belongs_to).select(&:polymorphic?).flat_map do |reflection|
            reader = :"#{reflection.name}_types"
            next [] unless model.singleton_methods(false).include?(reader)

            listed = model.public_send(reader) #: untyped
            next [] unless listed.is_a?(Array)

            listed.map { |type| { "model" => model.name, "listed" => type.to_s, "singular" => type.to_s.tableize.tr("/", "_").singularize } }
          end
        end
      end,
      # Action Text's has_rich_text defines a reader and a predicate on the
      # model itself and declares the has_one that they read, with the
      # class of the text. The value stands where that has_one is still the
      # one that Active Record's own methods read and build.
      "rich_texts" => lambda do
        next [] unless Object.const_defined?(:ActionText) && defined?(ActiveRecord::Base)

        texts = %w[ActionText::RichText ActionText::EncryptedRichText].filter_map { |name| [Object.const_get(name), name] if Object.const_defined?(name) }.to_h.compare_by_identity #: Hash[untyped, String]
        ActiveRecord::Base.descendants.select { tabled?(_1) && _1.name }.sort_by(&:name).flat_map do |model|
          made = model.const_get(:GeneratedAssociationMethods, false) #: untyped
          model.reflect_on_all_associations(:has_one).filter_map do |reflection|
            reader = reflection.name.to_s.delete_prefix("rich_text_")
            next if reader == reflection.name.to_s

            text = texts[reflection.klass]
            next if text.nil? || !Reflect.ask(model, :method_defined?, reader.to_sym, false)
            # A model below may declare the has_one again with another class.
            held = [model, *model.descendants].all? do |each|
              Reflect.same?(each.reflect_on_association(reflection.name)&.klass, reflection.klass) &&
                %W[#{reflection.name} build_#{reflection.name}].all? { Reflect.same?(Reflect.ask(each, :instance_method, _1.to_sym).owner, made) }
            end
            next unless held

            { "model" => model.name, "reader" => reader, "text" => text }
          end
        end
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # The class that sends the mails of each model of Devise's, where every
      # object that has Devise's `devise_mailer` is a record that no method of
      # Ruby takes for a text, a name, or a path (RecordMails): it answers
      # none of the methods Ruby asks for that, by an attribute neither, and
      # each method_missing in front of Rails' own hands the name on. One class that is not so
      # settles nothing for any: a call names no class. The values name what
      # stands above the mailer (`above`) and its singleton class (`beside`), the mailer as `listed`, a class the app lists
      # in its settings, and whether the records have the text that Ruby gives
      # an object (RecordMails.owners). `apart` and `hooked` are the modules that code may
      # mix into a record later with no change to that (harmless).
      "devise_mailers" => lambda do
        next [] unless Object.const_defined?(:Devise) && defined?(ActiveRecord::Base) && defined?(ActionMailer::Base)

        devise = Object.const_get(:Devise) #: untyped
        module_of = devise.const_get(:Models).const_get(:Authenticatable)
        mailer = devise.mailer
        name = mailer.is_a?(Class) && mailer < ActionMailer::Base ? Reflect.ask(mailer, :name) : nil
        next [] unless name && Reflect.same?(Object.const_get(name.to_s), mailer)

        texts = %i[to_str to_sym to_path]
        records = ObjectSpace.each_object(Class).select { |each| !Reflect.ask(each, :singleton_class?) && Reflect.ask(each, :include?, module_of) }
        sure = records.all? do |each|
          each < ActiveRecord::Base && Reflect.ask(each, :name) &&
            Reflect.same?(Reflect.ask(each, :instance_method, :devise_mailer).owner, module_of) &&
            texts.none? { |text| Reflect.ask(each, :method_defined?, text) || Reflect.ask(each, :private_method_defined?, text) } &&
            missing_to_rails?(each) &&
            Reflect.ask(each, :instance_method, :attribute_missing).owner == ActiveModel::AttributeMethods &&
            (each.attribute_names + each.attribute_aliases.keys).none? { texts.include?(_1.to_sym) }
        end
        above, beside = [mailer, mailer.singleton_class].map { |each| each.ancestors.filter_map { Reflect.ask(_1, :name) }.uniq.join(" ") }
        # A macro of a gem may make a helper of what it is given behind the record.
        plain = !helped?(mailer) && records.all? do |each|
          Reflect.same?(Reflect.ask(each, :instance_method, :to_s).owner, Kernel) && Reflect.ask(each, :instance_method, :to_ary).owner == ActiveRecord::Core &&
            !(each.attribute_names + each.attribute_aliases.keys).intersect?(%w[to_s to_ary])
        end
        apart, hooked = sure ? harmless(records, RECORD_ASKED) : ["", ""]
        sure ? records.map { { "above" => above, "apart" => apart, "beside" => beside, "hooked" => hooked, "listed" => name, "model" => Reflect.ask(_1, :name), "told" => plain ? "plain" : "own" } } : []
      rescue NameError, ActiveRecord::ConnectionNotEstablished, ActiveRecord::StatementInvalid
        [] #: Array[Hash[String, String]]
      end,
      # Active Record makes a relation class and an association proxy
      # class for each model, which answer the query methods with the
      # defs of the modules Relation includes: a template owner such as
      # `%{model}::ActiveRecord_Relation` is one of those classes. Only a
      # model with a table gets a signature of its own; a model of a
      # library whose load failed, such as Active Storage's without its
      # configuration, would load again when its name is looked up.
      "models" => lambda do
        next [] unless defined?(ActiveRecord::Base)

        ActiveRecord::Base.descendants.select { tabled?(_1) }.filter_map { Module.instance_method(:name).bind_call(_1) }.sort.map { { "model" => _1 } }
      end,
      # The same models, where the count of rows a statement changed is
      # SQLite3's adapter's own (Counted).
      "sqlite_models" => lambda do
        none = [] #: Array[Hash[String, String]]
        Counted.sqlite? ? EXPANSIONS.fetch("models").call : none
      end,
      # Rails.application keeps the one instance of the app's own subclass
      # of Rails::Application, made by the time the app has booted. An
      # object with methods of its own, as `class << Rails.application`
      # gives it, answers more than its class says: its value is then the
      # name Signatures gives the object's singleton class
      # (application_object).
      "rails_application" => lambda do
        next [] unless Object.const_defined?(:Rails)

        rails = Object.const_get(:Rails) #: untyped
        application = rails.respond_to?(:application) ? rails.application : nil
        next [] if application.nil?

        name = Module.instance_method(:name).bind_call(application.class)
        next [] unless name

        [{ "application" => application_object ? APPLICATION_OBJECT : name }]
      end,
      # The application whose routes hold the helpers that Reflect lists
      # (route_helpers): its `routes` is Rails' own method and gives a route
      # set of Rails' own, and the module that `url_helpers` makes answers
      # each of those names with the def that Rails wrote for the route.
      # The set of an app in development is a LazyRouteSet, which adds no
      # public method, so the class both descend from is named.
      "application_routes" => lambda do
        app = Rails.application or next []
        base = Object.instance_method(:class).bind_call(app)
        name = Module.instance_method(:name).bind_call(base) or next []
        next [] unless Object.instance_method(:public_method).bind_call(app, :routes).owner == Rails::Engine

        set = app.routes
        next [] unless [ActionDispatch::Routing::RouteSet, (Rails::Engine::LazyRouteSet if Rails::Engine.const_defined?(:LazyRouteSet))].include?(Object.instance_method(:class).bind_call(set))
        next [] unless Object.instance_method(:singleton_methods).bind_call(set).empty?

        names = route_helpers
        helpers = set.url_helpers
        written = [set.named_routes.path_helpers_module, set.named_routes.url_helpers_module]
        next [] if names.empty? || !names.all? { written.include?(helpers.singleton_class.public_instance_method(_1).owner) }

        # Rails defines these two on the module itself, as a library that
        # replaced one would, so the file says whose def answers.
        own = ActionDispatch::Routing::RouteSet.instance_method(:generate_url_helpers).source_location&.first
        next [] unless %i[polymorphic_path polymorphic_url].all? { helpers.singleton_class.public_instance_method(_1).source_location&.first == own }

        [{ "application" => name, "routes" => "ActionDispatch::Routing::RouteSet" }]
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # Whether the booted application's configuration gives its root with
      # Rails' own attribute reader, from a Pathname. An initializer that puts
      # a method on that one object changes neither Rails.application nor
      # the class that the signatures know.
      "rails_root" => lambda do
        app = Rails.application or next []
        config = app.config
        reader = Object.instance_method(:public_method).bind_call(config, :root)
        next [] unless reader.owner == Rails::Engine::Configuration && reader.original_name == :root && RubyVM::InstructionSequence.of(reader).nil?

        Pathname === Object.instance_method(:instance_variable_get).bind_call(config, :@root) ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError, TypeError
        [] #: Array[Hash[String, String]]
      end,
      # Whether Rails.env is an object of Active Support's own class, with no
      # method of its own and no module between its classes and String, which
      # may answer a method of String with another class. The instance
      # variable is read, since the reader would make a value of its own.
      "rails_environment" => lambda do
        env = Object.instance_method(:instance_variable_get).bind_call(Rails, :@_env)
        inquirer = ActiveSupport::EnvironmentInquirer
        next [] unless Object.instance_method(:instance_of?).bind_call(env, inquirer)

        singleton = Object.instance_method(:singleton_class).bind_call(env)
        next [] unless Module.instance_method(:ancestors).bind_call(singleton).first(4) == [singleton, inquirer, ActiveSupport::StringInquirer, String]

        own = Module.instance_method(:instance_methods).bind_call(singleton, false) + Module.instance_method(:private_instance_methods).bind_call(singleton, false)
        own.empty? ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError, TypeError
        [] #: Array[Hash[String, String]]
      end,
      # Whether String#inquiry gives an object that has String's own methods
      # alone, beside the questions that Active Support's class answers: no
      # module stands between the two, and the class has no public method.
      "text_inquirer" => lambda do
        inquirer = ActiveSupport::StringInquirer
        next [] unless Module.instance_method(:ancestors).bind_call(inquirer).first(2) == [inquirer, String]

        Module.instance_method(:instance_methods).bind_call(inquirer, false).empty? ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # Whether each mailer hands its deliveries to a class of Active Job.
      # A mailer's delivery_job is a class attribute that any code may set,
      # and the settings of an environment that did not boot may too, so no
      # file of the app names it but in a comment.
      "mail_delivery_jobs" => lambda do
        next [] unless Object.const_defined?(:ActionMailer) && Object.const_defined?(:ActiveJob)

        base = Object.const_get("ActionMailer::Base")
        job = Object.const_get("ActiveJob::Base")
        next [] unless [base, *base.descendants].all? { |mailer| Class === (held = mailer.delivery_job) && held <= job }

        Subclasses.unspelled?(/\b_?delivery_job\b/, comments: false) ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError, TypeError
        [] #: Array[Hash[String, String]]
      end,
      # The sanitizer of Action Text's helper, which the engine writes once
      # Action View loads: an object of a safe list sanitizer's own class
      # that nothing changed, where no text writes the class variable that
      # holds it. The value is a gate.
      "content_sanitizer" => lambda do
        next [] unless Object.const_defined?(:ActionText) && Object.const_defined?(:ActionView)

        Object.const_get("ActionView::Base")
        held = Module.instance_method(:class_variable_get).bind_call(Object.const_get("ActionText::ContentHelper"), :@@sanitizer)
        klass = %w[Rails::HTML4::SafeListSanitizer Rails::HTML5::SafeListSanitizer].map { Object.const_get(_1) }.find { |each| Object.instance_method(:instance_of?).bind_call(held, each) }
        next [] unless klass

        singleton = Object.instance_method(:singleton_class).bind_call(held)
        own = Module.instance_method(:instance_methods).bind_call(singleton, false) + Module.instance_method(:private_instance_methods).bind_call(singleton, false)
        next [] unless own.empty? && Reflect.same?(Module.instance_method(:ancestors).bind_call(singleton)[1], klass)

        Subclasses.unspelled?(/@@sanitizer\b|class_variable_set/) ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError, TypeError
        [] #: Array[Hash[String, String]]
      end,
      # The block runs on the actual receiver. A replacement of either
      # call, even on just the one object, can change that receiver.
      "configured_application" => lambda do
        next [] unless (Sigfactory.check_scripts || Sigfactory.infer_types) && defined?(Rails::Railtie)

        app = Rails.application
        next [] unless app
        # The signature lives on the named class. An object with its own
        # methods can inherit it only if both lookups agree with Rails.
        base = Object.instance_method(:class).bind_call(app)
        configure = Rails::Railtie.instance_method(:configure).bind(app)
        evaluate = BasicObject.instance_method(:instance_eval).bind(app)
        next [] unless base.public_instance_method(:configure).bind(app) == configure
        next [] unless base.instance_method(:instance_eval).bind(app) == evaluate
        next [] unless Object.instance_method(:public_method).bind_call(app, :configure) == configure
        next [] unless Object.instance_method(:method).bind_call(app, :instance_eval) == evaluate

        name = Module.instance_method(:name).bind_call(base)
        name ? [{ "application" => name }] : [] #: Array[Hash[String, String]]
      rescue NameError, TypeError
        [] #: Array[Hash[String, String]]
      end,
      # `fixtures :all` names a set for each YAML file under the paths of
      # ActiveSupport::TestCase, which rails/test_help.rb starts with
      # test/fixtures, and a test reads a set by the name with `/` made
      # `_` (FixtureSets.read).
      # The keys each controller's params reads as text (RouteSegments).
      "route_parameters" => -> { RouteSegments.read(File.realpath(Rails.root.to_s)) },
      "fixture_sets" => -> { FixtureSets.read(Rails.root.to_s).select { _1.key?("names") } },
      "unsettled_fixture_sets" => -> { FixtureSets.read(Rails.root.to_s).reject { _1.key?("names") } },
      # FactoryBot's definition proxy answers any name it does not define
      # (FactoryAttributes).
      "factory_attributes" => -> { FactoryAttributes.read(File.realpath(Rails.root.to_s)) },
      # What FactoryBot's strategy methods give for each factory
      # (FactoryStrategies).
      "factory_saved" => -> { FactoryStrategies.read("factory_saved") },
      "factory_saved_traited" => -> { FactoryStrategies.read("factory_saved_traited") },
      "factory_unsaved" => -> { FactoryStrategies.read("factory_unsaved") },
      "factory_unsaved_traited" => -> { FactoryStrategies.read("factory_unsaved_traited") },
      "factory_called_back" => -> { FactoryStrategies.read("factory_called_back") },
      "factory_called_back_traited" => -> { FactoryStrategies.read("factory_called_back_traited") },
      # A migration answers each public method of its connection through
      # method_missing, and create_table and change_table yield what that
      # connection makes (Migrations).
      "migration_statements" => -> { Migrations.statements },
      "migration_tables" => -> { Migrations.tables },
      # A TimeWithZone sends each name that it has no public method of to
      # the Time of its zone's clock, in method_missing. So it answers
      # every public method of Time, with those that Active Support,
      # another gem, or the app adds to it.
      "forwarded_time_methods" => lambda do
        next [] unless Object.const_defined?(:ActiveSupport)

        zoned = Object.const_get("ActiveSupport::TimeWithZone") #: untyped
        Time.public_instance_methods.reject { zoned.public_method_defined?(_1) }.map { { "statement" => _1.to_s } }
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # A Duration sends each name that it has no public method of to its
      # number, in method_missing: an Integer, or a Float for 1.5.hours.
      "forwarded_number_methods" => lambda do
        next [] unless Object.const_defined?(:ActiveSupport)

        duration = Object.const_get("ActiveSupport::Duration") #: untyped
        (Integer.public_instance_methods | Float.public_instance_methods).reject { duration.public_method_defined?(_1) }.map { { "statement" => _1.to_s } }
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # A controller's render hands its options to the renderer of each
      # key it holds that ActionController.add_renderer added
      # (Renderers#_render_to_body_with_renderer). The controller renders
      # contract types the render whose keys are RENDER_KEYS, so it holds
      # where no renderer is added under one of them. The base classes are
      # named first, since a gem adds its renderer in their load hooks.
      # A render of a template gives what the template's compiled method
      # ends with, made a String where it is Action View's buffer
      # (Template#render), so it holds also where every template a render
      # can reach ends with the buffer (PlainTemplates).
      # The value is a gate: one empty value where it holds, none where it
      # does not.
      "plain_renders" => lambda do
        next [] unless Object.const_defined?(:ActionController)

        controller = Object.const_get(:ActionController) #: untyped
        next [] unless controller.const_defined?(:Renderers)

        %i[Base API].each { controller.const_get(_1) if controller.const_defined?(_1) }
        added = controller.const_get(:Renderers).const_get(:RENDERERS).map(&:to_s) #: Array[String]
        (added & RENDER_KEYS).empty? && PlainTemplates.hold? ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # Action View's tag builder has a method for each HTML element, which
      # it makes from text (TagBuilder.define_element and its two kin): one
      # that takes content, and one for an element that holds none.
      "tag_elements" => -> { TagElements.read("element", %i[opt key keyrest block]) },
      "void_tag_elements" => -> { TagElements.read("void", %i[key keyrest block]) },
      # Active Support's railtie gives Time.zone_default the zone of
      # config.time_zone, and Time.zone gives it where a request set none.
      # The value is a gate, as plain_renders is.
      "default_time_zone" => lambda do
        next [] unless Object.const_defined?(:ActiveSupport) && Time.respond_to?(:zone_default)

        zone = (_ = Time).zone_default #: untyped
        next [] unless zone.instance_of?(Object.const_get("ActiveSupport::TimeZone"))

        # A subclass of Time has no zone_default of its own. TZInfo makes
        # one that it keeps for its own times.
        Subclasses.none?("Time", but: ["TZInfo::TimeWithOffset"], texts: /IsolatedExecutionState|active_support_execution_state/) ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # Time.current reads the zone of Time itself, whatever class it is
      # called on, so it needs no more than the default zone there, and
      # that no class below Time answers the name with a method of its own.
      # The value is a gate.
      "current_time" => lambda do
        next [] unless Object.const_defined?(:ActiveSupport) && Time.respond_to?(:zone_default)

        zone = (_ = Time).zone_default #: untyped
        next [] unless zone.instance_of?(Object.const_get("ActiveSupport::TimeZone"))
        next [] unless ObjectSpace.each_object(Time.singleton_class).all? { Kernel.instance_method(:method).bind_call(_1, :current).owner == Time.singleton_class }

        Subclasses.unspelled?(/IsolatedExecutionState|active_support_execution_state/) ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # A class below TimeWithZone may make its objects hold another value
      # than a Time. The value is a gate.
      "zoned_times" => lambda do
        Subclasses.none?("ActiveSupport::TimeWithZone") && Subclasses.plain_moves? ? [{}] : [] #: Array[Hash[String, String]]
      end,
      # Ask Ruby for the actual owners without calling application code.
      # This sees singleton prepends and anonymous extensions as well
      # as overrides written directly on a CurrentAttributes subclass.
      "current_instance_keys" => lambda do
        LibraryTexts.gate do
          base = Object.const_get("ActiveSupport::CurrentAttributes").singleton_class
          owners = { name: Module, current_instances_key: base, current_instances: base, instance: base, new: Class }
          lookup = Module.instance_method(:instance_method)
          cached = Kernel.instance_method(:instance_variable_get)
          ObjectSpace.each_object(base).all? do |klass|
            # Rails memoizes the key. An initializer can set the cache
            # without overriding the method that normally computes it.
            key = cached.bind_call(klass, :@current_instances_key)
            next false if key && !Module.instance_method(:name).bind_call(klass)&.to_sym.equal?(key)

            singleton = Kernel.instance_method(:singleton_class).bind_call(klass)
            owners.all? { |name, owner| owner.equal?(lookup.bind_call(singleton, name).owner) }
          end
        end
      end,
      # What the bodies of Active Support's and Action Text's own methods
      # read at run time (LibraryTexts). Each value is a gate.
      "plain_strings" => -> { LibraryTexts.gate { LibraryTexts.strings? } },
      "string_inclusion" => -> { LibraryTexts.gate { LibraryTexts.answered_by?(String, :include?, [String]) } },
      "transliterated_strings" => -> { LibraryTexts.gate { LibraryTexts.strings? && LibraryTexts.transliterated? } },
      "array_indexes" => -> { LibraryTexts.gate { LibraryTexts.answered_by?(Array, :index_by, [Enumerable]) && LibraryTexts.answered_by?(Array, :each, [Array]) && LibraryTexts.answered_by?(Array, :block_given?, [Kernel]) } },
      "plain_lists" => -> { LibraryTexts.gate { LibraryTexts.lists? } },
      "library_digests" => -> { LibraryTexts.gate { LibraryTexts.digests? } },
      "library_json" => -> { LibraryTexts.gate { LibraryTexts.json? } },
      "library_base64" => -> { LibraryTexts.gate { LibraryTexts.base64? } },
      "library_plain_text" => -> { LibraryTexts.gate { LibraryTexts.plain_text? } },
      "library_rich_text" => -> { LibraryTexts.gate { LibraryTexts.plain_text? && LibraryTexts.rich_text? } },
      # A response makes its headers in initialize, which a subclass may
      # leave out or read before. The value is a gate.
      "whole_responses" => lambda do
        Subclasses.none?("ActionDispatch::Response", but: %w[ActionDispatch::TestResponse ActionController::Live::Response ActionController::LiveTestResponse], values: true) ? [{}] : [] #: Array[Hash[String, String]]
      end,
      # GitHubBub sends a request RETRIES times until one raises nothing,
      # and gives false, not a response, where that is no time at all. An
      # initializer may set the constant, so the booted app answers. The
      # value is a gate.
      "retried_requests" => lambda do
        next [] unless Object.const_defined?("GitHubBub::Request::RETRIES")

        tries = Object.const_get("GitHubBub::Request::RETRIES") #: untyped
        tries.instance_of?(Integer) && tries.positive? ? [{}] : [] #: Array[Hash[String, String]]
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # A signed id and a token are what the verifier of the record's class
      # gives, and an app can give a class any object for a verifier, and
      # Base64 another encoder. The value is a gate.
      "plain_verifiers" => lambda do
        Signing.verifiers? && Signing.definitions? && Signing.encoders? ? [{}] : [] #: Array[Hash[String, String]]
      end,
      # The models, where each one's tokens are read by Active Record's own
      # definition of a token.
      "token_models" => lambda do
        none = [] #: Array[Hash[String, String]]
        Signing.definitions? ? EXPANSIONS.fetch("models").call : none
      end,
      # The models that a password can be asked of (Passwords.models).
      "password_models" => -> { Passwords.models },
      # The passwords whose reset a model's token allows, for each model
      # that has_secure_password gave the finder of one.
      "password_tokens" => -> { Passwords.tokens },
      # Where some template does not end with the buffer, a render still
      # gives the String body in each controller whose renders reach none
      # of them, with a template named by a literal that holds no `/`
      # (PlainTemplates.controllers).
      "controller_renders" => lambda do
        next [] unless Object.const_defined?(:ActionController)

        controller = Object.const_get(:ActionController) #: untyped
        next [] unless controller.const_defined?(:Renderers)

        %i[Base API].each { controller.const_get(_1) if controller.const_defined?(_1) }
        added = controller.const_get(:Renderers).const_get(:RENDERERS).map(&:to_s) #: Array[String]
        (added & RENDER_KEYS).empty? ? PlainTemplates.controllers : [] #: Array[Hash[String, String]]
      rescue NameError
        [] #: Array[Hash[String, String]]
      end,
      # The controllers whose `helpers` gives a view of their own class
      # (ControllerHelpers.names).
      "controller_helpers" => -> { ControllerHelpers.names },
      # The keys of attachment_reflections that any object of the booted
      # app may give: the name of each has_one_attached and
      # has_many_attached of every Active Record class, as Active Storage
      # merges it into the class attribute (Attachments.names). One value
      # where every reader of the name is the class attribute's own, none
      # where not.
      "attachment_names" => lambda do
        names = Attachments.names
        names ? [{ "names" => names.map { %("#{_1}") }.join(" | ") }] : [] #: Array[Hash[String, String]]
      end
    }.freeze #: Hash[String, ^() -> Array[Hash[String, String]]]

    # Which controllers answer `helpers`, on the class and on an object,
    # with a view that holds what the views of the controller answer. A def
    # of the controller may run on an object of a class below it, whose view
    # mixes in more, so a controller is left out where a class below answers
    # a name of its views with another method.
    module ControllerHelpers
      METHOD_OWNERS = {
        [true, :helpers] => "ActionController::Helpers::ClassMethods", [false, :helpers] => "ActionController::Helpers",
        [false, :view_context] => "ActionView::Rendering", [false, :view_context_class] => "ActionView::Rendering",
        [true, :view_context_class] => "ActionView::Rendering::ClassMethods", [true, :build_view_context_class] => "ActionView::Rendering::ClassMethods"
      }.freeze #: Hash[[bool, Symbol], String]

      #: () -> Array[Hash[String, String]]
      def self.names
        return [] unless Object.const_defined?(:ActionController) && Object.const_defined?(:ActionView)

        classes = Object.const_get(:ActionController).const_get(:Base).descendants #: Array[untyped]
        stands = classes.to_h { [_1, plain?(_1)] }.compare_by_identity
        # A class may define a `name` of its own, so Module's answers.
        classes.filter_map do |klass|
          name = Module.instance_method(:name).bind_call(klass)
          next unless name.is_a?(String) && name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)

          below = klass.descendants #: Array[untyped]
          next unless [klass, *below].all? { stands.fetch(_1, false) }

          held = klass._helpers.ancestors #: Array[untyped]
          names = [*held, *Object.const_get(:ActionView).const_get(:Base).ancestors].flat_map { own_names(_1) }.to_set
          { "controller" => name } if below.all? { |each| (each._helpers.ancestors - held).none? { own_names(_1).any? { |own| names.include?(own) } } }
        end.sort_by { _1.fetch("controller") }
      rescue StandardError, ScriptError
        [] #: Array[Hash[String, String]]
      end

      # Whether each method that makes the view is Rails' own. Rails writes
      # `_helpers` on each class that has a module of its own, so the file
      # says whose def it is.
      # @rbs klass: untyped
      #: (untyped) -> bool
      def self.plain?(klass)
        own = Object.const_get(:AbstractController).const_get(:Helpers).instance_method(:_helpers).source_location&.first
        METHOD_OWNERS.all? { |(singleton, name), owner| (singleton ? klass.singleton_class : klass).instance_method(name).owner.to_s == owner } &&
          klass.singleton_class.instance_method(:_helpers).source_location&.first == own
      end

      # @rbs mod: untyped
      #: (untyped) -> Array[Symbol]
      def self.own_names(mod) = mod.instance_methods(false) + mod.private_instance_methods(false)
    end

    # The names of the methods by which Ruby asks an object for another form
    # of it, where it takes a text, a name, a path, a list, or a number.
    CONVERSIONS = %w[to_str to_sym to_path to_open to_io to_ary to_a to_hash to_h to_proc to_int to_i to_f to_r to_c to_regexp to_s coerce].freeze #: Array[String]

    # Whether a record's method_missing gives Rails' own each name that Ruby
    # asks for, and what Rails' own hands them to does not answer: each other
    # one, in front of it or behind it on Object, hands them on (PassesOn), as
    # that of a gem which answers `is_admin?` does.
    # @rbs klass: untyped
    #: (untyped) -> bool
    def self.missing_to_rails?(klass)
      require_relative "booted/passes_on"
      method = Reflect.ask(klass, :instance_method, :method_missing) #: untyped
      rails = false
      until method.owner == BasicObject
        if [ActiveRecord::AttributeMethods, ActiveModel::AttributeMethods].include?(method.owner)
          rails = true
          method = method.super_method or return false
          next
        end
        file, line = method.source_location
        path = file && real(file)
        # Under another first name the def's text is another method's.
        return false unless path && method.original_name == :method_missing && PassesOn.all?(Inputs.text(path), line, CONVERSIONS)

        method = method.super_method or return false
      end
      rails
    end

    # The methods that decide what a record of Devise stands for
    # (RecordMails::OF_THE_RECORD and OF_ITS_TEXT).
    RECORD_ASKED = %i[devise_mailer method_missing attribute_missing to_str to_sym to_path to_s to_ary].freeze #: Array[Symbol]

    # The last names of the modules that change none of the asked methods on a
    # record that code mixes them into, among the names that a text of the app
    # spells: first those that only add their methods, then those that also
    # run code of their own then (`included do`), which the caller reads where
    # the app wrote it. A name that another module has too counts for neither.
    # @rbs records: Array[untyped]
    # @rbs asked: Array[Symbol]
    #: (Array[untyped], Array[Symbol]) -> [String, String]
    def self.harmless(records, asked)
      # What the app carries under vendor/ and loads by itself mixes modules in too.
      carried = Dir.glob("vendor/*/**/*.rb", base: Rails.root.to_s).reject { _1.start_with?("vendor/bundle/", "vendor/cache/") }.map { Inputs.text(File.join(Rails.root.to_s, _1)) }
      spelled = (Subclasses.texts + carried).each_with_object(Set.new) { |text, found| found.merge(text.scan(/\b[A-Z]\w*/).filter_map { _1 if _1.is_a?(String) }) } #: Set[String]
      held = records.map(&:ancestors).inject(:&) || []
      kinds = {} #: Hash[String, Symbol]
      ObjectSpace.each_object(Module) do |each|
        next if Class === each || Reflect.ask(each, :singleton_class?)

        name = Module.instance_method(:name).bind_call(each)&.split("::")&.last
        next unless name && spelled.include?(name)

        kind =
          if held.any? { Reflect.same?(_1, each) } then :apart
          elsif asked.any? { |one| Reflect.ask(each, :method_defined?, one) || Reflect.ask(each, :private_method_defined?, one) } then :answers
          else hooked?(each) ? :hooked : :apart
          end
        kinds[name] = [kinds[name], kind].compact.max_by { %i[apart hooked answers].index(_1) || 0 } || kind
      end
      [kinds.select { _2 == :apart }.keys.sort.join(" "), kinds.select { _2 == :hooked }.keys.sort.join(" ")]
    end

    # Whether the module runs code of its own when it is mixed in.
    # @rbs mod: untyped
    #: (untyped) -> bool
    def self.hooked?(mod)
      concern = defined?(ActiveSupport::Concern) ? ActiveSupport::Concern : nil
      written = %i[included extended prepended append_features prepend_features extend_object].any? do |name|
        ![Module, concern].include?(mod.singleton_class.instance_method(name).owner)
      end
      written || %i[@_included_block @_prepended_block].any? { mod.instance_variable_defined?(_1) } ||
        mod.instance_variable_defined?(:@_dependencies) && mod.instance_variable_get(:@_dependencies).any?
    end

    # writes names what makes a helper method of a mailer.
    # @rbs mailer: untyped
    #: (untyped) -> bool
    def self.helped?(mailer)
      apart = %w[actionpack actionview actionmailer activesupport].filter_map { Gem.loaded_specs[_1]&.full_gem_path } + [Rails.root.to_s]
      methods = (mailer.singleton_class.instance_methods + mailer.singleton_class.private_instance_methods).filter_map { mailer.singleton_class.instance_method(_1).source_location&.first }
      methods.uniq.any? do |path|
        next false if path.start_with?("<") || apart.any? { path.start_with?("#{_1}/") }

        !File.file?(path) || File.binread(path).match?(/\bhelper_method\b|\bhelper_attr\b|_helpers\b/n)
      end
    end

    # Whether a model is a concrete class with a table in the app's
    # database. A model whose table cannot be asked about has none.
    # @rbs klass: untyped
    #: (untyped) -> bool
    def self.tabled?(klass)
      !klass.abstract_class? && klass.table_exists?
    rescue StandardError
      false
    end

    # The names of the attachments every Active Record class of the booted
    # app declares, as attachment_reflections holds them: Active Storage's
    # add_attachment_reflection merges each name, made a String, into the
    # class attribute of the class that ran has_one_attached or
    # has_many_attached, and a subclass starts from its parent's hash. So
    # what attachment_reflections gives on any class or record is a hash
    # whose keys are among these, where the reader that answers it is the
    # class attribute's own on every class and module the process holds:
    # one a class or a module defines, or one a singleton holds, may give
    # any hash. nil where that is not so, where a key is no plain name,
    # and where no class declares an attachment.
    module Attachments
      NAME = /\A[a-z_]\w*\z/ #: Regexp

      #: () -> Array[String]?
      def self.names
        return nil unless Object.const_defined?(:ActiveRecord) && ActiveRecord.const_defined?(:Base)

        base = ActiveRecord::Base #: untyped
        return nil unless base.respond_to?(:attachment_reflections) && own?(base)

        classes = [base, *base.descendants] #: Array[untyped]
        names = classes.flat_map { _1.attachment_reflections.keys }.uniq
        return nil if names.empty? || !names.all? { _1.is_a?(String) && _1.match?(NAME) }

        names.sort
      rescue NameError, NoMethodError
        nil
      end

      # Whether every reader of attachment_reflections in the process is
      # the one class_attribute wrote on Active Record's base class: the
      # instance reader there, and the class reader on its singleton. A
      # module that defines another, as the method cache Active Support
      # builds the reader in, counts only where some class or object mixes
      # it in. Ancestors are compared by identity, since a module such as
      # XPath answers == with a value of its own.
      # @rbs base: untyped
      #: (untyped) -> bool
      def self.own?(base)
        instance = base.instance_method(:attachment_reflections).owner
        singleton = base.method(:attachment_reflections).owner
        return false unless Reflect.same?(instance, base) && Reflect.same?(singleton, base.singleton_class)

        others = [] #: Array[Module]
        Reflect.modules.each do |mod|
          next unless %i[method_defined? private_method_defined?].any? { Reflect.ask(mod, _1, :attachment_reflections) }

          owner = Reflect.ask(mod, :instance_method, :attachment_reflections).owner
          others << owner unless Reflect.same?(owner, instance) || Reflect.same?(owner, singleton)
        end
        others.uniq!
        return true if others.empty?
        return false if others.any? { _1.is_a?(Class) }

        Reflect.modules.none? { |mod| others.any? { |other| !Reflect.same?(other, mod) && Reflect.ancestors_of(mod).any? { Reflect.same?(_1, other) } } }
      end
    end

    # Whether every template a controller's render can reach ends its
    # compiled method with Action View's buffer, which Template#render
    # makes a String: each file under each view path of every controller
    # class the app holds has a handler of Action View's own that ends
    # with the buffer (ERB, Builder, Raw), and its compiled Ruby holds no
    # `return` outside a def or a lambda, which would end the method with
    # another value, and no write of the buffer or of a variable by a name
    # it does not spell. A view path that is no folder of files holds
    # templates nobody can list, so it does not hold there.
    module PlainTemplates
      # The handlers whose compiled method ends with the buffer, by the
      # extension Action View registers each under.
      HANDLERS = { "erb" => "ERB", "builder" => "Builder", "raw" => "Raw" }.freeze #: Hash[String, String]
      # Calls that may write the buffer, or run code the text does not
      # spell, so a template that names one is not read as ending with it.
      UNSPELLED = %w[output_buffer= instance_variable_set eval instance_eval instance_exec class_eval module_eval binding send public_send __send__ define_method].freeze #: Array[String]

      # A literal that names a template or a partial in a render, as the
      # literal types of RBS write it: a name of word characters only.
      NAME = /\A[a-z_]\w*\z/ #: Regexp
      # The templates a layout can be: Action View looks a layout up under
      # `layouts/` unless its name matches this, and then by that name
      # alone (Layouts#_normalize_layout, Layouts#_write_layout_method).
      LAYOUTS = /\blayouts/ #: Regexp

      #: () -> bool
      def self.hold?
        return false unless ready? && !moved?(Rails.root.to_s) && buffer_kept?

        base = Object.const_get(:ActionController).const_get(:Base) #: untyped
        files([base, *base.descendants]).values.all? { _1&.values&.all? }
      rescue StandardError, ScriptError
        false
      end

      # Each named controller class whose renders reach only templates
      # that end with the buffer, where some template under the view
      # paths does not (where every one does, the gate of hold? types
      # every render): with the names a render may give a template or a
      # partial by, as unions of literal types, or `bot` for none.
      # A render on an object of the class runs on an object of the class
      # or of a subclass, and looks a template it names without a `/` up
      # under that class's prefixes (Rendering#_normalize_args,
      # Rendering#_process_render_template_options,
      # PartialRenderer#find_template), and its layout under a name that
      # LAYOUTS matches, so the class is listed where every file under
      # the prefixes of it and of each subclass, and every file whose path
      # LAYOUTS matches, ends with the buffer. A name with a `/` looks a
      # template up anywhere, so the names are literals without one, of
      # the files under those prefixes.
      #: () -> Array[Hash[String, String]]
      def self.controllers
        return [] unless ready? && !moved?(Rails.root.to_s) && buffer_kept?

        base = Object.const_get(:ActionController).const_get(:Base) #: untyped
        classes = base.descendants #: Array[untyped]
        table = files([base, *classes])
        return [] if table.values.all? { _1&.values&.all? }

        parser = ActionView::Resolver::PathParser.new
        local = classes.to_h { [_1, local_hold?(_1, table)] }
        classes.filter_map do |klass|
          name = klass.name
          next unless name.is_a?(String) && name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)

          family = [klass, *klass.descendants] #: Array[untyped]
          next unless family.all? { local.fetch(_1, false) }

          found = family.flat_map { named(_1, table, parser) }.uniq
          templates = found.flat_map { |file, partial| partial ? ["_#{file}"] : [file] }.uniq.grep(NAME).sort
          partials = found.filter_map { |file, partial| file if partial }.uniq.grep(NAME).sort
          { "controller" => name, "templates" => union(templates), "partials" => union(partials) }
        end.sort_by { _1.fetch("controller") }
      rescue StandardError, ScriptError
        [] #: Array[Hash[String, String]]
      end

      #: () -> bool
      def self.ready?
        !!(defined?(ActionView::Template) && defined?(ActionView::Resolver::PathParser) && defined?(ActionView::FileSystemResolver))
      end

      # Each file under each view path of the controllers, by its path
      # inside the view path, with whether it ends with the buffer (a file
      # with no handler is no template); nil for a view path that is no
      # folder of files, which holds templates nobody can list.
      # @rbs controllers: Array[untyped]
      #: (Array[untyped]) -> Hash[untyped, Hash[String, bool]?]
      def self.files(controllers)
        parser = ActionView::Resolver::PathParser.new
        resolver_class = Object.const_get(:ActionView).const_get(:FileSystemResolver) #: untyped
        controllers.flat_map { _1.view_paths.to_a }.uniq.to_h do |resolver|
          next [resolver, nil] unless resolver.is_a?(resolver_class)

          root = resolver.path.to_s
          read = Dir.glob("**/*", base: root).filter_map do |inside|
            file = File.join(root, inside)
            next unless File.file?(file)

            parsed = parser.parse(inside)
            handler_name = parsed.details.handler
            [inside, handler_name.nil? || plain?(file, parsed, handler_name)]
          end
          [resolver, read.to_h]
        end
      end

      # Whether every file a render on an object of the class itself can
      # reach ends with the buffer: under its prefixes, or a layout.
      # @rbs klass: untyped
      # @rbs table: Hash[untyped, Hash[String, bool]?]
      #: (untyped, Hash[untyped, Hash[String, bool]?]) -> bool
      def self.local_hold?(klass, table)
        prefixes = klass._prefixes.map { "#{_1}/" } #: Array[String]
        klass.view_paths.to_a.all? do |resolver|
          read = table[resolver] or next false
          read.all? { |inside, plain| plain || !(inside.match?(LAYOUTS) || prefixes.any? { inside.start_with?(_1) }) }
        end
      end

      # The name of each file right under one of the class's prefixes,
      # with whether it is a partial.
      # @rbs klass: untyped
      # @rbs table: Hash[untyped, Hash[String, bool]?]
      # @rbs parser: untyped
      #: (untyped, Hash[untyped, Hash[String, bool]?], untyped) -> Array[[String, bool]]
      def self.named(klass, table, parser)
        prefixes = klass._prefixes #: Array[String]
        klass.view_paths.to_a.flat_map do |resolver|
          (table[resolver] || {}).keys.filter_map do |inside|
            folder, _, rest = inside.rpartition("/")
            next unless prefixes.include?(folder) && !rest.empty?

            path = parser.parse(inside).path
            [path.name.to_s, path.partial? ? true : false]
          end
        end
      end

      # The literal types of the names, as a union, or `bot` for none.
      # @rbs names: Array[String]
      #: (Array[String]) -> String
      def self.union(names)
        names.empty? ? "bot" : names.flat_map { [":#{_1}", "\"#{_1}\""] }.join(" | ")
      end

      # @rbs file: String
      # @rbs parsed: untyped
      # @rbs handler_name: Symbol
      #: (String, untyped, Symbol) -> bool
      def self.plain?(file, parsed, handler_name)
        owner = HANDLERS[handler_name.to_s] or return false
        handler = ActionView::Template.handler_for_extension(handler_name)
        handlers = Object.const_get(:ActionView).const_get(:Template).const_get(:Handlers) #: untyped
        return false unless handler.instance_of?(handlers.const_get(owner))
        # ERB compiles through the engine its class attribute names.
        return false if owner == "ERB" && !handler.class.erb_implementation.equal?(handlers.const_get(:ERB).const_get(:Erubi))

        source = File.binread(file).force_encoding(Encoding::UTF_8)
        return false unless source.valid_encoding?

        template = ActionView::Template.new(source.dup, file, handler, locals: [], format: parsed.details.format, variant: parsed.details.variant, virtual_path: parsed.path.virtual)
        # The compiled Ruby is the body of a method (Template#compile), so
        # it is read as one: a `yield` there is no error.
        tree = Ripper.sexp("def __template\n#{handler.call(template, source.dup)}\nend")
        body = tree&.dig(1, 0, 3)
        !body.nil? && ends_with_buffer?(body)
      end

      # Action View's lookup details that the lookup context also answers
      # through ViewPaths (its delegate line). They pick among the files of
      # a name by format and locale, and every file under a prefix is read
      # whatever its format or locale, so they move nothing the gates read;
      # `locale` is also I18n's, which most apps call.
      DETAILS = %w[template_exists? any_templates? formats formats= locale locale=].freeze #: Array[String]
      # The lookup context itself, which holds the view paths every lookup
      # reads and the prefixes a partial reads (PartialRenderer#find_template),
      # the variable ViewPaths#lookup_context keeps it in, and the methods
      # and variables of LookupContext that move them, since a send of a
      # computed name with no argument may hand the lookup context on, as
      # `send(k).prepend_view_paths(path)` does. Its other methods (find,
      # exists?, any?, the details) move nothing, and are names apps call.
      LOOKUP = %w[lookup_context @_lookup_context prefixes prefixes= append_view_paths prepend_view_paths @view_paths @prefixes].freeze #: Array[String]
      # Calls that run a method, or code, by a name or a text the call
      # computes: such a call may run any method of ViewPaths.
      SENDS = %w[send public_send __send__ try try! method public_method instance_method define_method alias_method
                 instance_variable_set eval instance_eval class_eval module_eval].freeze #: Array[String]
      # Of SENDS, the ones that run a text as code: any argument is one.
      # Of SENDS, the ones that call the name they compute with the rest of
      # their arguments. Every method of ViewPaths that moves the lookup
      # takes an argument (view_paths=, prepend_view_path, append_view_path,
      # _view_paths=), so such a send moves it only with an argument after
      # the name, as ClosedWorld reads a send that may be a mixer: `send(k)`
      # on a record reads a value. One with none may give the lookup
      # context, and LOOKUP names each way to move it.
      CALLERS = %w[send public_send __send__ try try!].freeze #: Array[String]
      EVALS = %w[eval instance_eval class_eval module_eval].freeze #: Array[String]
      # The methods of SENDS that count where a symbol or a string names
      # one, since whatever calls it may hand it a computed name. `method`
      # is left out: it is a key of forms and requests, and what it gives
      # is only called through a name read here.
      HANDED = (SENDS - %w[method]).freeze #: Array[String]
      # What hands a render the variables of its view: Action View writes
      # each pair of `render(assigns: hash)` and of a call of `assign`.
      # `view_assigns` gives the pairs of a controller, and a def of it
      # may give others.
      ASSIGNED = %w[assign assigns view_assigns].freeze #: Array[String]
      # The view's buffer: its variable, its writer, its text, its class,
      # and the methods named after it. A template ends by reading
      # `@output_buffer`, so a helper it calls that writes one of them, as
      # `@output_buffer = ["x"]`, makes the render give what it wrote.
      BUFFER = /output_buffer|raw_buffer|OutputBuffer/ #: Regexp
      # Folders of the app's root that hold no code of the app's own.
      UNREAD = %w[vendor node_modules tmp log storage .git].freeze #: Array[String]

      # The names that may move where a render looks a template up after
      # the boot read the view paths and the prefixes: every method of
      # ActionView::ViewPaths and of its ClassMethods but the DETAILS, as
      # the booted app defines them (view_paths=, prepend_view_path,
      # append_view_path, _prefixes, ...), a writer also by its name
      # without `=`, as an assignment spells it, and the LOOKUP. An
      # allowlist: the gates hold only where the app's own code names none
      # of them, so a method a later Action View adds counts at once.
      #: () -> Array[String]
      def self.lookup_names
        view_paths = Object.const_get(:ActionView).const_get(:ViewPaths) #: untyped
        owners = [view_paths, view_paths.const_get(:ClassMethods)] #: Array[untyped]
        own = owners.flat_map { _1.instance_methods(false) + _1.private_instance_methods(false) }.map(&:to_s) - DETAILS
        (own + own.map { _1.delete_suffix("=") } + LOOKUP).uniq.sort
      end

      # Whether no file of a gem that defines a method a view of the app's
      # controllers answers names the BUFFER, Action View's own and Ruby's
      # apart. The files of the methods the helper modules answer
      # themselves count too, since a helper may call one. moved? reads the
      # app's own files. A gem's helper that writes the buffer by a name it
      # computes, the contract takes for untrue.
      #: () -> bool
      def self.buffer_kept?
        base = Object.const_get(:ActionController).const_get(:Base) #: untyped
        view = Object.const_get(:ActionView).const_get(:Base) #: untyped
        helpers = [base, *base.descendants].flat_map { _1._helpers.ancestors }.uniq #: Array[untyped]
        modules = (helpers + view.ancestors + (helpers - view.ancestors).flat_map { _1.singleton_class.ancestors }).uniq
        # This code runs in the app's process, so it is no gem of the app's.
        apart = ["#{File.dirname(view.instance_method(:assign).source_location.first, 2)}/", "#{RbConfig::CONFIG["rubylibdir"]}/", "#{__dir__}/"]
        files = modules.flat_map do |mod|
          (mod.instance_methods(false) + mod.private_instance_methods(false)).filter_map { mod.instance_method(_1).source_location&.first }
        end
        files.uniq.none? { |file| File.file?(file) && apart.none? { file.start_with?(_1) } && names_buffer?(Inputs.text(file)) }
      end

      # Whether a Ruby text names the BUFFER outside its comments. One that
      # does not parse counts where its characters do.
      # @rbs text: String
      #: (String) -> bool
      def self.names_buffer?(text)
        return false unless text.b.match?(BUFFER)

        tree = Ripper.sexp(text)
        tree.nil? || tree.flatten.grep(String).any? { _1.b.match?(BUFFER) }
      end

      # Whether a Ruby or Rake file of the app's own may move where a
      # render looks a template up after boot, or write the view's buffer:
      # it names one of the lookup_names or the BUFFER anywhere, as a call, a symbol, a string, or a
      # variable, or it may send a name it computes (computed_first?). A call a class body runs while it loads
      # counts too: an allowlist reads no order of runs. What a gem calls
      # is assumed. A file that does not parse counts.
      # @rbs root: String
      #: (String) -> bool
      def self.moved?(root)
        names = lookup_names
        pattern = Regexp.union(names + SENDS + ASSIGNED + [BUFFER])
        Dir.glob("**/*.{rb,rake}", base: root).any? do |inside|
          next false if UNREAD.include?(inside.split("/").first)

          text = Inputs.text(File.join(root, inside))
          next false unless text.b.match?(pattern)

          tree = Ripper.sexp(text)
          tree.nil? || lookup_moved?(tree, names)
        end
      rescue SystemCallError, NameError
        true
      end

      # Whether a Ripper tree names one of the names or the BUFFER, or sends a computed
      # one.
      # @rbs node: untyped
      # @rbs names: Array[String]
      #: (untyped, Array[String]) -> bool
      def self.lookup_moved?(node, names)
        return false unless node.is_a?(Array)

        case node.first
        when :@ident, :@ivar, :@tstring_content
          return true if node.first == :@tstring_content && (HANDED.include?(node[1]) || ASSIGNED.include?(node[1]))

          return names.include?(node[1]) || node[1].b.match?(BUFFER)
        when :def
          return true if overrides_assigns?(node[1])
        when :defs
          return true if overrides_assigns?(node[3])
        when :@const
          return node[1].match?(BUFFER)
        when :@label
          return ASSIGNED.include?(node[1].delete_suffix(":"))
        when :symbol, :symbol_literal
          return true if handed_send?(node[1])
        when :method_add_arg
          return true if sent?(node[1]) && computed_first?(node[2], node[1].first == :fcall ? node[1][1] : node[1][3], names)
          return true if node[1].is_a?(Array) && assigns_computed?(node[1].first == :fcall ? node[1][1] : node[1][3], node[2])
        when :command
          return true if send_name?(node[1]) && computed_first?(node[2], node[1], names)
          return true if assigns_computed?(node[1], node[2])
        when :command_call
          return true if send_name?(node[3]) && computed_first?(node[4], node[3], names)
          return true if assigns_computed?(node[3], node[4])
        end
        node.any? { lookup_moved?(_1, names) }
      end

      # Whether the name of a def is the method whose hash a controller
      # hands its view. A call of it reads a new hash and changes nothing:
      # a controller spec asks `controller.view_assigns["story"]`.
      # @rbs name: untyped
      #: (untyped) -> bool
      def self.overrides_assigns?(name) = name.is_a?(Array) && name[1] == "view_assigns"

      # Whether a symbol names a method of HANDED or a key of ASSIGNED:
      # `send(:instance_variable_set, "@#{n}", v)` and
      # `method(:instance_variable_set)` run one with a name that no call of
      # it spells.
      # @rbs name: untyped
      #: (untyped) -> bool
      def self.handed_send?(name)
        name.is_a?(Array) && name.first == :@ident && (HANDED.include?(name[1]) || ASSIGNED.include?(name[1]))
      end

      # Whether a call named `assign` may write an instance variable of the
      # view whose name its text does not give. Action View's takes one hash
      # and writes a variable per key, so a hash whose every key is a plain
      # literal is read as the tokens it holds. A Symbol or a String before
      # another argument is the `assign(:user, user)` of a view spec.
      # @rbs name: untyped
      # @rbs args: untyped
      #: (untyped, untyped) -> bool
      def self.assigns_computed?(name, args)
        return false unless name.is_a?(Array) && name.first == :@ident && name[1] == "assign"

        args = args[1] if args.is_a?(Array) && args.first == :arg_paren
        args = args[1] if args.is_a?(Array) && args.first == :args_add_block
        return false if args.nil?
        return true if args.first.is_a?(Symbol)

        first = args.first
        return !literal?(first) if args.length > 1

        pairs = case first.first
                when :bare_assoc_hash then first[1]
                when :hash then first.dig(1, 1)
                else return true
                end
        !(pairs || []).all? { |pair| pair.first == :assoc_new && (pair[1].first == :@label || literal?(pair[1])) }
      end

      # Whether the head of a call with parentheses names one of SENDS.
      # @rbs head: untyped
      #: (untyped) -> bool
      def self.sent?(head)
        return false unless head.is_a?(Array)

        case head.first
        when :fcall then send_name?(head[1])
        when :call then send_name?(head[3])
        else false
        end
      end

      # @rbs name: untyped
      #: (untyped) -> bool
      def self.send_name?(name)
        name.is_a?(Array) && name.first == :@ident && SENDS.include?(name[1])
      end

      # Whether a call of one of SENDS may run a name it computes: its first
      # argument is no plain Symbol or String literal, whose name
      # lookup_moved? reads as a token, and, for one of CALLERS, an
      # argument follows it. A call with none sends nothing
      # (`request.method`, `class_eval do`); one of EVALS with any runs code
      # the tree does not hold.
      # @rbs args: untyped
      # @rbs name: untyped
      #: (untyped, untyped, Array[String]) -> bool
      def self.computed_first?(args, name, names)
        args = args[1] if args.is_a?(Array) && args.first == :arg_paren
        args = args[1] if args.is_a?(Array) && args.first == :args_add_block
        return false unless args.is_a?(Array)
        # A splat or a forwarded list: Ripper heads it with its own name.
        return true if args.first.is_a?(Symbol)

        first = args.first
        return false unless first.is_a?(Array)
        return true if EVALS.include?(name[1])
        return false if CALLERS.include?(name[1]) && args.length < 2

        # Ripper keeps escapes as written. Only use plain fragments, and
        # keep a name that can hand the next argument to another send.
        if CALLERS.include?(name[1]) && %i[string_literal dyna_symbol].include?(first.first) && first[1].is_a?(Array) && first[1].first == :string_content
          parts = first[1].drop(1)
          if parts.any? { _1.first == :string_embexpr }
            left = parts.first
            right = parts.last
            prefix = left.first == :@tstring_content ? left[1] : ""
            suffix = right.first == :@tstring_content ? right[1] : ""
            if /\A[a-zA-Z0-9_!?=]*\z/.match?(prefix + suffix) && !(prefix.empty? && suffix.empty?)
              return [*names, *SENDS, *ASSIGNED, "output_buffer=", "raw_buffer="].any? { _1.start_with?(prefix) && _1.end_with?(suffix) }
            end
          end
        end
        !literal?(first)
      end

      # Whether an argument is a Symbol or a String with nothing put in it.
      # @rbs node: untyped
      #: (untyped) -> bool
      def self.literal?(node)
        return true if node.first == :symbol_literal
        return false unless node.first == :string_literal

        content = node[1]
        content.is_a?(Array) && content.drop(1).all? { _1.is_a?(Array) && _1.first == :@tstring_content }
      end

      # Whether a Ripper tree holds none of what may end the method with
      # another value. A def and a lambda are methods and blocks of their
      # own, where a `return` ends only them (inner); a write of the
      # buffer in one still writes the template's buffer when it runs.
      # @rbs node: untyped
      # @rbs inner: bool
      #: (untyped, ?bool) -> bool
      def self.ends_with_buffer?(node, inner = false)
        return true unless node.is_a?(Array)

        case node.first
        when :def, :defs, :lambda then return node.all? { ends_with_buffer?(_1, true) }
        when :return, :return0 then return inner
        when :var_field
          target = node[1]
          return false if target.is_a?(Array) && ((target.first == :@ivar && target[1] == "@output_buffer") || (target.first == :@ident && target[1] == "output_buffer"))
        when :field
          name = node[3]
          return false if name.is_a?(Array) && name[1] == "output_buffer"
        when :@ident
          return false if UNSPELLED.include?(node[1])
        end
        node.all? { ends_with_buffer?(_1, inner) }
      end
    end

    # The fixture sets of an app, as `fixtures :all` names them, each with
    # the name a test reads it by and, where the text settles them, its
    # model and the names of its fixtures. It reads each file as text and
    # never as YAML or ERB: a fixture file may run the app's code.
    module FixtureSets
      # A fixture's name in the forms a test passes it, `:one` and "one".
      NAME = /\A[a-z_]\w*\z/ #: Regexp

      # Each set under the root's test/fixtures, sorted by its name. A set
      # with its model and names fills "fixture_sets"; one that the text
      # does not settle fills "unsettled_fixture_sets" with its name alone,
      # so its reader is still declared, untyped.
      # @rbs root: String
      #: (String) -> Array[Hash[String, String]]
      def self.read(root)
        folder = File.join(root, "test", "fixtures")
        return [] unless File.directory?(folder)

        Dir.glob("{**,*}/*.yml", base: folder).uniq.sort.filter_map do |file|
          # rails/test_help.rb makes test/fixtures/files the folder of
          # file fixtures, which `fixtures :all` leaves out.
          next if file.start_with?("files/")

          set = file.delete_suffix(".yml")
          accessor = set.tr("/", "_")
          next unless accessor.match?(NAME)

          # FixtureSet reads a folder of the set's name too.
          own = File.directory?(File.join(folder, set)) ? nil : names(Inputs.text(File.join(folder, file)))
          model = own && model(set)
          next { "accessor" => accessor } unless own && model && !own.empty?

          { "accessor" => accessor, "model" => model, "names" => label_types(own) }
        end
      end

      # access_fixture pops a trailing :reload before counting records.
      # A second label that might be that flag cannot promise an array.
      # The string "reload" still names a row in every position.
      # @rbs labels: Array[String]
      #: (Array[String]) -> String
      def self.label_types(labels)
        labels.flat_map { |label| label == "reload" ? ['"reload"'] : [":#{label}", %("#{label}")] }.join(" | ")
      end

      # The names of a fixture file's fixtures, nil where the text does not
      # settle them: ERB that writes at the start of a line can make a key,
      # a key may be in no form a test can name, and `_fixture` can name
      # the class or fixtures to ignore. A line that is one ERB tag that
      # writes nothing, as `<% digest = ... %>`, makes no key. A key under
      # an ERB condition may not be there, and reading it then raises,
      # which is no other type. DEFAULTS is never a fixture.
      # @rbs text: String
      #: (String) -> Array[String]?
      def self.names(text)
        keys = [] #: Array[String]
        text.each_line do |line|
          next if line.match?(/\A\s*(#|\z)/) || line.start_with?(" ", "\t") || line.match?(/\A<%(?![=%])[^%]*%>\s*\z/)
          return nil if line.start_with?("<%", "-", "?", "{", "[", "&", "*", "!", "%", "'", "\"")

          key = line[/\A([^:\s]+):(?:\s|\z)/, 1] or return nil
          return nil if key == "_fixture"
          next if key == "DEFAULTS"
          return nil unless key.match?(NAME)
          # YAML reads some words as no String, as `yes` and `null`, and
          # the fixture then has another name.
          return nil unless YAML.safe_load("#{key}: 0").keys == [key]

          keys << key
        end
        keys.uniq
      end

      # The class Active Record gives the set when the file names none:
      # its name, singular where the tables are plural, when that is a
      # model. Fixture#find raises for a set with no model.
      # @rbs set: String
      #: (String) -> String?
      def self.model(set)
        base = ActiveRecord::Base #: untyped
        text = set #: untyped
        name = base.pluralize_table_names ? text.singularize.camelize : text.camelize #: String
        typed = name #: untyped
        found = typed.safe_constantize #: untyped
        found.is_a?(Class) && found < base && found.name == name ? name : nil
      end
    end

    # The keys a controller's params reads as text: a key that every route
    # reaching each read of it gives as a required segment of its path,
    # which the router puts into the path parameters as a String, merged
    # over the body and the query (the route parameters contract). Each
    # value names the controller whose params holds the keys, the keys in
    # the forms a read passes them, and the class Signatures declares for
    # that params. RouteReach decides which reads hold, from the app's
    # files under app/ and the routes the booted app draws.
    module RouteSegments
      # Where Signatures declares the params of each controller.
      PARAMETERS = "Sigfactory::RouteParameters" #: String
      KEY = /\A[a-z_][a-z0-9_]*\z/ #: Regexp

      # @rbs root: String
      #: (String) -> Array[Hash[String, String]]
      def self.read(root)
        return [] unless defined?(Rails) && defined?(ActionController::Base)

        require_relative "route_reach"
        app = Rails.application #: untyped
        # Rails 8 draws the routes of an app that loads lazily, as the
        # test environment does, at the first request.
        app.reload_routes_unless_loaded if app.respond_to?(:reload_routes_unless_loaded)
        found = routes(app.routes, [], root)
        return [] if found.fetch("handed")

        dispatched = found.fetch("routes").map { _1.fetch("class") }.uniq.sort.to_h { [_1, dispatch(_1, root)] }
        owners = dispatched.values.flat_map { _1.fetch("ancestors") }.uniq
        observed = found.merge("classes" => dispatched, "hooks" => hooks(owners, root))
        texts = Dir.glob("app/**/*.rb", base: root).sort.to_h { [_1, Inputs.text(File.join(root, _1))] }
        views = Dir.glob("app/{views,helpers}/**/*.*", base: root).sort.select { File.file?(File.join(root, _1)) }
          .to_h { [_1, Inputs.text(File.join(root, _1))] }
        views = views.merge(elsewhere(dispatched.keys, root)).to_h { |path, text| compiled(path, text) }
        summary = RouteReach.summary(texts)
        # Code under lib/ may run an action outside the router, or be
        # handed a controller, too.
        libraries = Dir.glob("lib/**/*.rb", base: root).sort.to_h { [_1, Inputs.text(File.join(root, _1))] }
        # So may code under config/, which also gives every controller and
        # view methods of its own (`ActiveSupport.on_load(:action_view)`).
        settings = Dir.glob("config/**/*.rb", base: root).sort.to_h { [_1, Inputs.text(File.join(root, _1))] }
        libraries = libraries.merge(settings)
        direct = RouteReach.runs_actions?(texts) || RouteReach.runs_actions?(libraries)
        calls = RouteReach.controller_calls(views.merge(settings))
        # Who writes the parameters is asked of every text of the app on each
        # run, key by key (RequestWrites), so it is not asked here.
        none = [] #: Array[String]
        summary = summary.transform_values { |rows| rows.transform_values { _1.merge("writes" => none) } }
        # Whether a text hands a shared module to another object is asked of
        # every text of the app on each run (Workspace#handed_concerns), since
        # tests and pages are no input of the facts.
        observed = observed.merge("shared" => shared(dispatched, root))
        reading = summary.fetch("modules").slice(*observed.fetch("shared").keys).values.flat_map { |entry| entry.fetch("reads").filter_map { _1.fetch("method") } }.uniq #: Array[String]
        separate = separate_callbacks(reading, summary.fetch("modules"), observed.fetch("shared"), dispatched)
        unless separate.empty?
          paths = dispatched.values.flat_map { |info| info.fetch("ancestors") + info.fetch("modules") }
          files = summary.values.flat_map { |entries| entries.slice(*paths).values.flat_map { _1.fetch("paths") } }.uniq
          separate.clear if files.any? { RouteReach.indirect_callback?(texts.fetch(_1)) }
        end
        observed = observed.merge("by_callback" => RouteReach.by_callback(reading, texts.values, [*libraries.values, *views.values], separate: separate))
        reads = RouteReach.held(summary, observed, calls.merge("writes" => false), direct:)
        reads = reads.transform_values { |list| list.map { (_1.fetch("key") || "").match?(KEY) || _1["reason"] ? _1 : _1.merge("reason" => "the key is no plain name") } }
        parents = owners.to_h { [_1, parent(_1, root)] } #: Hash[String, String?]
        classes = summary.fetch("classes")
        # A class that defines params itself keeps its own.
        writable = parents.keys.reject { classes.dig(_1, "methods")&.key?("params") || classes.dig(_1, "methods")&.key?("params=") }
        # Any controller may hold a shared module, so one controller or one
        # module with params of its own keeps them all as they are.
        own = [*classes.slice(*parents.keys).values, *summary.fetch("modules").values].any? { |entry| %w[params params=].any? { entry.fetch("methods").key?(_1) } }
        writable += observed.fetch("shared").keys unless own
        # A block outside app/ may run on any controller, as one of on_load
        # does, and any text may read the params of a controller it holds.
        loose = libraries.values.flat_map { RouteReach.loose_keys(_1) } + [*texts.values, *libraries.values, *views.values].flat_map { RouteReach.outside_keys(_1) }
        typed = RouteReach.typed(reads, parents, writable, above: above(owners, observed.fetch("shared").keys)).transform_values { loose.include?(nil) ? [] : _1 - loose }
        typed.select { _2.any? }.sort.map do |owner, keys|
          { "controller" => owner, "names" => keys.sort.flat_map { [":#{_1}", "\"#{_1}\""] }.join(" | "),
            "parameters" => "#{PARAMETERS}::#{owner.gsub("::", "_")}" }
        end
      rescue StandardError, ScriptError
        []
      end

      # Whether a file is the app's own.
      # @rbs path: String
      # @rbs root: String
      #: (String, String) -> bool
      def self.within?(path, root) = File.expand_path(path).then { _1.start_with?(File.join(root, "")) && !_1.include?("/bundle/") }

      # The files that define a method of one of the classes' ancestors.
      # A method made from a text names the file in "(eval at FILE:LINE)".
      # @rbs classes: Array[untyped]
      #: (Array[untyped]) -> Array[String]
      def self.method_files(classes)
        classes.flat_map(&:ancestors).uniq.flat_map do |mod|
          names = Module.instance_method(:instance_methods).bind_call(mod, false) + Module.instance_method(:private_instance_methods).bind_call(mod, false)
          names.filter_map { mod.instance_method(_1).source_location&.first }.uniq.map { _1[/\A\(eval at (.+):\d+\)\z/, 1] || _1 }
        end.uniq
      end

      # A template whose text RouteReach does not read, as one of Slim, as
      # the Ruby its handler compiles it to, under its path with `.rb`
      # added. It runs in a method, so a yield may stand in it. A text with
      # no handler, or one that its handler refuses, stays as it is.
      # @rbs path: String
      # @rbs text: String
      #: (String, String) -> [String, String]
      def self.compiled(path, text)
        extension = File.extname(path)
        return [path, text] if extension == ".erb" || RouteReach::RUBY_TEMPLATES.include?(extension) || !defined?(ActionView::Template)

        handler = ActionView::Template.registered_template_handler(extension.delete_prefix("."))
        return [path, text] unless handler

        template = ActionView::Template.new(text.dup, path, handler, locals: [], format: :html, variant: nil, virtual_path: path)
        ["#{path}.rb", "def template\n#{handler.call(template, text.dup)}\nend"]
      rescue StandardError, ScriptError
        [path, text]
      end

      # The files that the views of the dispatched controllers run besides
      # those under app/views and app/helpers, by their paths: the app's
      # modules that `helper` takes from another folder, the templates of a
      # view path the app adds, and each file outside app/ that gives a view
      # or a controller a method, as a block of on_load may.
      # @rbs names: Array[String]
      # @rbs root: String
      #: (Array[String], String) -> Hash[String, String]
      def self.elsewhere(names, root)
        classes = names.map { Object.const_get(_1) } #: Array[untyped]
        modules = classes.flat_map { _1.respond_to?(:_helpers) ? _1._helpers.ancestors : [] }.uniq
        files = modules.filter_map do |mod|
          name = Module.instance_method(:name).bind_call(mod) #: String?
          name && Object.const_source_location(name)&.first
        rescue NameError
          nil
        end
        controllers = method_files(classes).reject { _1.start_with?(File.join(root, "app", "")) }
        files += controllers + method_files([Object.const_get("ActionView::Base"), *classes.filter_map { _1.respond_to?(:view_context_class) ? _1.view_context_class : nil }])
        folders = classes.flat_map { _1.respond_to?(:view_paths) ? _1.view_paths.map(&:to_s) : [] }.uniq
        files += folders.flat_map { |folder| Dir.glob("**/*.*", base: folder).map { File.join(folder, _1) } }
        found = files.map { File.expand_path(_1) }.uniq.select { within?(_1, root) && File.file?(_1) }
        found.sort.to_h { [_1.delete_prefix(File.join(root, "")), Inputs.text(_1)] }
      end

      # The segments that a path of the route always holds, but for one whose
      # own requirement takes an empty text, as `constraints: { id: /.*/ }`
      # does: a segment is a text of at least one character for whoever
      # reads the signatures (ReaderTests).
      # @rbs route: untyped
      #: (untyped) -> Array[String]
      def self.filled_parts(route)
        own = route.path.requirements
        route.required_parts.reject { |part| (one = own[part.to_sym]).is_a?(Regexp) && /\A(?:#{one})\z/.match?("") }.map(&:to_s).sort
      end

      # Each route that dispatches to a controller, in this route set and
      # in the route set of each engine it mounts; whether a route takes
      # its controller or action from the path; and how many run a block,
      # a method, or a controller's action that the routes do not name.
      # Any other Rack application runs no controller of the app. And whether
      # a constraint takes two arguments, since the first is then the Hash
      # that the router wrote, which it may change under any name.
      # @rbs set: untyped
      # @rbs seen: Array[untyped]
      # @rbs root: String
      #: (untyped, Array[untyped], String) -> Hash[String, untyped]
      def self.routes(set, seen, root)
        rows = [] #: Array[Hash[String, untyped]]
        dynamic = false
        blocks = 0
        handed = false
        set.routes.each do |route|
          app = route.app
          handed ||= constraints(app).any? { takes_parameters?(_1) }
          inner = app.respond_to?(:app) ? app.app : app #: untyped
          if route.dispatcher?
            defaults = route.defaults
            names = route.path.names
            dynamic ||= names.include?("controller") || names.include?("action")
            controller = defaults[:controller]
            action = defaults[:action]
            unless controller && action
              dynamic = true
              next
            end
            klass = begin
              Object.const_get("#{controller.camelize}Controller")
            rescue NameError
              nil
            end #: untyped
            # A controller that does not load runs no request either.
            next unless klass.is_a?(Class)

            rows << { "class" => klass.name, "action" => action.to_s, "required" => filled_parts(route) }
          elsif (inner.is_a?(Class) && inner < Rails::Engine) || inner.is_a?(Rails::Engine)
            engine = inner.is_a?(Class) ? inner.public_send(:instance) : inner
            next if seen.include?(engine)

            nested = routes(engine.routes, [*seen, engine], root)
            rows.concat(nested.fetch("routes"))
            dynamic ||= nested.fetch("dynamic")
            blocks += nested.fetch("blocks")
            handed ||= nested.fetch("handed")
          elsif inner.is_a?(ActionDispatch::Routing::Redirect)
            next
          elsif inner.is_a?(Proc) || inner.is_a?(Method) || (inner.is_a?(Class) && inner < Object.const_get("ActionController::Metal"))
            blocks += 1
          end
        end
        { "routes" => rows.uniq, "dynamic" => dynamic, "blocks" => blocks, "handed" => handed }
      end

      # The constraints around the endpoint of a route.
      # @rbs app: untyped
      #: (untyped) -> Array[untyped]
      def self.constraints(app) = app.respond_to?(:constraints) ? [*app.constraints, *constraints(app.app)] : []

      # Whether Rails hands the constraint the parameters of the path, as
      # Constraints#constraint_args does.
      # @rbs constraint: untyped
      #: (untyped) -> bool
      def self.takes_parameters?(constraint)
        return false unless constraint.respond_to?(:call)

        (constraint.respond_to?(:arity) ? constraint.arity : constraint.method(:call).arity) > 1
      end

      # @rbs mod: untyped
      # @rbs root: String
      #: (untyped, String) -> bool
      def self.own?(mod, root)
        name = Module.instance_method(:name).bind_call(mod)
        return false unless name

        path = Object.const_source_location(name)&.first
        !!path&.start_with?(File.join(root, "app", ""))
      rescue NameError
        false
      end

      # The classes and modules of the app among a dispatched class's
      # ancestors, the key params wrapping writes for it, and the methods that
      # its callbacks run by name, each with its actions.
      # @rbs name: String
      # @rbs root: String
      #: (String, String) -> Hash[String, untyped]
      def self.dispatch(name, root)
        klass = Object.const_get(name) #: untyped
        ancestors = Reflect.ancestors_of(klass).select { _1.is_a?(Class) && own?(_1, root) }.map(&:name)
        modules = Reflect.ancestors_of(klass).select { !_1.is_a?(Class) && own?(_1, root) }.map(&:name).sort
        options = klass.respond_to?(:_wrapper_options) ? klass._wrapper_options : nil #: untyped
        wrapper = options && options.format.any? ? options.name&.to_s : nil
        helpers = klass.respond_to?(:_helper_methods) ? klass._helper_methods : [] #: untyped
        callbacks = %i[before after around].flat_map { |kind| Reflect.action_callbacks(klass, kind) }.filter_map { _1.values_at(:method, :only, :except) if _1[:method] }
        { "ancestors" => ancestors, "modules" => modules, "wrapper" => wrapper, "helpers" => helpers.map(&:to_s), "callbacks" => callbacks, "acts" => acts(klass, root) }
      end

      # What Rails calls between the route and the action, with the action's
      # name, and what gives that name.
      ACTS = %i[dispatch process process_action method_for_action send_action action_name].freeze #: Array[Symbol]

      # Where the app defines one of them for the class in a way that may run
      # another action than the route's, nil where it does not.
      # @rbs klass: untyped
      # @rbs root: String
      #: (untyped, String) -> String?
      def self.acts(klass, root)
        ACTS.each do |name|
          method = Reflect.ask(klass, :instance_method, name) #: untyped
          while method
            path, line = method.source_location
            path = path[/\A\(eval at (.+):\d+\)\z/, 1] || path if path
            return "#{Reflect.ask(method.owner, :name)}##{name}" if path && within?(path, root) && !(File.file?(path) && RouteReach.hands_action_on?(Inputs.text(path), line))

            method = method.super_method
          end
        rescue NameError
          next
        end
        nil
      end

      # The modules of the app that the dispatched controllers include and
      # that nothing but a controller holds, each with the methods of it that
      # a library ancestor of a controller defines too, which a library may
      # call by name.
      # @rbs dispatched: Hash[String, Hash[String, untyped]]
      # @rbs root: String
      #: (Hash[String, Hash[String, untyped]], String) -> Hash[String, Array[String]]
      def self.shared(dispatched, root)
        metal = Object.const_get("ActionController::Metal") #: untyped
        everything = ObjectSpace.each_object(Class).to_a #: Array[untyped]
        owners = dispatched.values.flat_map { _1.fetch("ancestors") }.to_set
        dispatched.values.flat_map { _1.fetch("modules") }.uniq.sort.filter_map do |name|
          mod = Object.const_get(name) #: untyped
          holders = everything.select { |klass| Reflect.ancestors_of(klass).include?(mod) }
          # A controller that no route names has reads that no route settles.
          next unless holders.all? { |klass| Reflect.ancestors_of(klass).include?(metal) && (!own?(klass, root) || owners.include?(Reflect.ask(klass, :name))) }

          defined = Reflect.ask(mod, :instance_methods, false) + Reflect.ask(mod, :private_instance_methods, false)
          library = holders.flat_map { Reflect.ancestors_of(_1) }.uniq.reject { own?(_1, root) }
          [name, defined.select { |method| library.any? { Reflect.ask(_1, :method_defined?, method, false) || Reflect.ask(_1, :private_method_defined?, method, false) } }.map(&:to_s).sort]
        end.to_h
      end

      # RouteReach asks each concern only about the routes of controllers
      # that include it. Two callbacks of the same name can therefore be
      # read independently if no controller can reach both, and each runs
      # the private method defined by its own concern.
      #: (Array[String], Hash[String, untyped], Hash[String, Array[String]], Hash[String, untyped]) -> Hash[String, Integer]
      def self.separate_callbacks(names, modules, shared, dispatched)
        counts = {} #: Hash[String, Integer]
        names.each do |name|
          owners = modules.keys.select { |key| modules.fetch(key).fetch("methods").key?(name) }
          next unless owners.size > 1 && owners.all? { |key| shared.key?(key) && !shared.fetch(key).include?(name) }

          seen = Set.new #: Set[String]
          safe = dispatched.all? do |controller, info|
            matches = owners & info.fetch("modules")
            next true if matches.empty?
            next false unless matches.one? && info.fetch("callbacks").any? { |row| row.first == name }

            owner = matches.fetch(0)
            seen << owner
            klass = Object.const_get(controller)
            Reflect.ask(klass, :private_method_defined?, name) &&
              Reflect.ask(klass, :instance_method, name).owner.equal?(Object.const_get(owner))
          end
          counts[name] = owners.size if safe && seen.size == owners.size
        end
        counts
      end

      # Where Ruby looks for a method after each of the app's controllers and
      # of the modules they share, among those. A module's code runs on a
      # controller, so the classes that all of its controllers have stand
      # above it.
      # @rbs owners: Array[String]
      # @rbs shared: Array[String]
      #: (Array[String], Array[String]) -> Hash[String, Array[String]]
      def self.above(owners, shared)
        known = owners.to_set | shared
        lines = owners.to_h do |name|
          klass = Object.const_get(name) #: untyped
          [name, Reflect.ancestors_of(klass).filter_map { |one| Reflect.ask(one, :name) if known.include?(Reflect.ask(one, :name)) }]
        end #: Hash[String, Array[String]]
        modules = shared.to_h do |name|
          after = lines.values.select { _1.include?(name) }.map { |line| line.drop(line.index(name).to_i + 1) }
          [name, after.reduce { |common, line| common & line } || []]
        end
        lines.transform_values { _1.drop(1) }.merge(modules)
      end

      # The methods each class of the app defines that a library ancestor
      # of it defines too: a library may call one by its name.
      # @rbs names: Array[String]
      # @rbs root: String
      #: (Array[String], String) -> Hash[String, Array[String]]
      def self.hooks(names, root)
        names.sort.to_h do |name|
          klass = Object.const_get(name) #: untyped
          defined = Reflect.ask(klass, :instance_methods, false) + Reflect.ask(klass, :private_instance_methods, false)
          library = Reflect.ancestors_of(klass).drop(1).reject { own?(_1, root) }
          [name, defined.select { |method| library.any? { Reflect.ask(_1, :method_defined?, method, false) || Reflect.ask(_1, :private_method_defined?, method, false) } }.map(&:to_s).sort]
        end
      end

      # The superclass of an app class, where it is the app's too.
      # @rbs name: String
      # @rbs root: String
      #: (String, String) -> String?
      def self.parent(name, root)
        klass = Object.const_get(name) #: untyped
        superclass = Reflect.ask(klass, :superclass)
        superclass && own?(superclass, root) ? superclass.name : nil
      end
    end

    # What a record signs its ids and its tokens with, as the booted app
    # holds it, and whether a text of the app names a place where another can
    # come in.
    module Signing
      # Whether every class of Active Record signs with an object of Active
      # Support's own verifier that answers nothing by itself.
      #: () -> bool
      def self.verifiers?
        plain = Object.const_get("ActiveSupport::MessageVerifier") #: untyped
        held = classes.flat_map { [_1.signed_id_verifier, _1.generated_token_verifier] }
        held.uniq(&:__id__).all? { plain?(_1, plain) } && Subclasses.unspelled?(/(?:signed_id|token)_verifier|message_verifiers|verifier=/)
      rescue StandardError
        false
      end

      # Whether every token a class of Active Record declares is an object
      # of Active Record's own definition.
      #: () -> bool
      def self.definitions?
        plain = Object.const_get("ActiveRecord::TokenFor::TokenDefinition") #: untyped
        classes.flat_map { _1.token_definitions.values }.all? { plain?(_1, plain) } && Subclasses.unspelled?(/token_definitions|TokenDefinition/)
      rescue StandardError
        false
      end

      # Whether Base64 answers the encoders a verifier calls with the defs
      # of its gem. A def of the app's after the boot is the contract's to
      # ask of the texts too (kept_names).
      #: () -> bool
      def self.encoders?
        base = Object.const_get("Base64") #: untyped
        file = File.join(Gem.loaded_specs.fetch("base64").full_gem_path, "lib/base64.rb")
        base.instance_method(:strict_encode64).source_location&.first == file && base.instance_method(:urlsafe_encode64).source_location&.first == file && LibraryTexts.base64?
      rescue StandardError
        false
      end

      #: () -> Array[untyped]
      def self.classes
        base = Object.const_get("ActiveRecord::Base") #: untyped
        [base, *base.descendants]
      end

      # @rbs object: untyped
      # @rbs klass: untyped
      #: (untyped, untyped) -> bool
      def self.plain?(object, klass)
        klass.instance_method(:instance_of?).bind_call(object, klass) && Kernel.instance_method(:singleton_methods).bind_call(object).empty?
      end
    end

    # The models with a password, as the booted app answers the finders that
    # Active Record and has_secure_password give them.
    module Passwords
      FINDER = /\Afind_by_(\w+)_reset_token\z/ #: Regexp

      # The models that Active Record's own authenticate_by can find a record
      # of: each has an attribute that ends in _digest, and none of its
      # relation classes answers the name itself, so a relation runs the
      # model's.
      #: () -> Array[Hash[String, String]]
      def self.models
        finders = Object.const_get("ActiveRecord::SecurePassword::ClassMethods") #: untyped
        held = each_model.select do |model|
          [*model.attribute_types.keys, *model.attribute_aliases.keys].any? { _1.end_with?("_digest") } &&
            Reflect.same?(Object.instance_method(:method).bind_call(model, :authenticate_by).owner, finders) && forwarded?(model, :authenticate_by)
        end
        held.map { { "model" => _1.name } }
      rescue StandardError
        [] #: Array[Hash[String, String]]
      end

      # The names that has_secure_password made a finder by token for, on
      # each model's own object, where Active Record's own definitions make
      # and read the tokens.
      #: () -> Array[Hash[String, String]]
      def self.tokens
        none = [] #: Array[Hash[String, String]]
        return none unless Signing.definitions?

        each_model.flat_map do |model|
          made = Object.instance_method(:singleton_class).bind_call(model).instance_methods(false).grep(FINDER).sort
          made.select { forwarded?(model, _1) }.map { { "model" => model.name, "attribute" => _1.to_s[FINDER, 1].to_s } }
        end
      rescue StandardError
        [] #: Array[Hash[String, String]]
      end

      # Whether each relation class of the model hands the name to the
      # model. A call may have made the method that does, in a module of
      # Active Record's.
      # @rbs model: untyped
      # @rbs name: Symbol
      #: (untyped, Symbol) -> bool
      def self.forwarded?(model, name)
        generated = Object.const_get("ActiveRecord::Delegation::GeneratedRelationMethods") #: untyped
        %w[ActiveRecord::Relation ActiveRecord::AssociationRelation ActiveRecord::Associations::CollectionProxy].all? do |base|
          relation = model.relation_delegate_class(Object.const_get(base))
          !Reflect.ask(relation, :method_defined?, name) && !Reflect.ask(relation, :private_method_defined?, name) || generated === Reflect.ask(relation, :instance_method, name).owner
        end
      end

      #: () -> Array[untyped]
      def self.each_model = EXPANSIONS.fetch("models").call.map { Object.const_get(_1.fetch("model")) }
    end

    # What the booted app holds of the values that methods of Active Support
    # and Action Text read before they give a String or a list. Each question
    # lists the library's own answer, so whatever a gem or the app puts there
    # in its place is no.
    module LibraryTexts
      # What the name of a node's own rule starts with, which Action Text
      # calls by its name.
      NODE_RULE = /plain_text_for_/ #: Regexp
      # A transliteration rule written in a text, which may be a Proc.
      RULE = /\btransliterate["']?\s*(?::|=>)/ #: Regexp
      # A write in a text that may run after the boot: of the backend of
      # I18n, of the digest class, and of the encoder.
      BACKEND = /\bbackend=|\bI18n\s*(?:\.\s*config\s*)?\.\s*backend\s*=(?!=)/ #: Regexp
      # A write there of what I18n does with a locale that it cannot use: the
      # handler of its own errors, which gives the result, whether a locale
      # that no list names is refused, and the configuration that holds both.
      LOCALES = /\bexception_handler=|\bexception_handler\s*=(?![=~])|\benforce_available_locales=["':]?\W|\benforce_available_locales\s*=(?![=~])(?!\s*true\b)|\bI18n\s*\.\s*config\s*=(?!=)|\bI18n\s*::\s*Config\b|\bi18n_config\b|\bExceptionHandler\b|\bTransliterator\b/ #: Regexp
      DIGEST = /\bhash_digest_class=|:hash_digest_class\b|\bdef\b[^\n]*\bhash_digest_class\b|\bDigest\s*\.\s*hash_digest_class\s*=(?!=)/ #: Regexp
      ENCODER = /\bjson_encoder=|:json_encoder\b|\bdef\b[^\n]*\bjson_encoder\b|\bencode_without_(?:options|escape)\b|\bJSONGem(?:Coder)?Encoder\b|\.\s*json_encoder\s*=(?!=)/ #: Regexp

      # A text that may define an encoder of Base64 again: a call has its
      # name after a dot.
      BASE64 = /\bdef\b[^\n]*\b(?:strict|urlsafe)_encode64\b|[:"'](?:strict|urlsafe)_encode64\b/ #: Regexp

      # One empty value where the block says yes, none where it says no or
      # the library is not there.
      #: () { () -> boolish } -> Array[Hash[String, String]]
      def self.gate
        yield ? [{}] : []
      rescue StandardError, LoadError
        []
      end

      # Whether the method of the class, and of each class below it, is one
      # that the owners listed hold.
      # @rbs klass: Class
      # @rbs name: Symbol
      # @rbs owners: Array[untyped]
      #: (Class, Symbol, Array[untyped]) -> bool
      def self.answered_by?(klass, name, owners)
        ObjectSpace.each_object(klass.singleton_class).all? { |each| owners.include?(Module.instance_method(:instance_method).bind_call(each, name).owner) }
      end

      # Whether a copy, the text, and a part of each String are Strings: the
      # methods are Ruby's own, or SafeBuffer's, which are asked here, since
      # its gsub is made from a text and has no def to read.
      #: () -> bool
      def self.strings?
        buffer = Object.const_get("ActiveSupport::SafeBuffer") #: untyped
        made = [buffer.new("a b"), buffer.new("a b").tap { _1.gsub!(" ", "-") }] #: Array[untyped]
        %i[dup to_s to_str [] gsub].all? { answered_by?(String, _1, [String, Kernel, buffer]) } &&
          made.all? { |text| [text.dup, text.to_s, text.to_str, text[0, 1], text.gsub("a", "b")].all? { String === _1 } }
      end

      # The classes of the libraries with a reject of their own that gives a
      # hash of the class. The contract stands on the body of each.
      REJECTING = %w[ActiveSupport::HashWithIndifferentAccess ActiveSupport::OrderedHash Rack::Headers Hashie::Mash Sinatra::IndifferentHash].freeze #: Array[String]

      # Whether reject gives a list on each list and a hash on each hash: it
      # is Ruby's own, or that of a class of REJECTING. A class that answers
      # compact_blank itself is ahead of the type, which the answer for the
      # method says.
      #: () -> bool
      def self.lists?
        answered_by?(Array, :reject, [Array]) && answered_by?(Hash, :reject, [Hash, *REJECTING.filter_map { Object.const_get(_1) if Object.const_defined?(_1) }])
      end

      # Whether I18n's own transliterator answers with a table for each
      # locale. A rule that is a Proc gives any value, and so does another
      # handler of I18n's errors, which answers in place of the text. A
      # locale that no list names may have any rule, so I18n has to refuse
      # it.
      #: () -> bool
      def self.transliterated?
        i18n = Object.const_get(:I18n) #: untyped
        backend = i18n.config.backend
        return false unless Kernel.instance_method(:method).bind_call(backend, :transliterate).owner == Object.const_get("I18n::Backend::Transliterator")

        return false unless i18n.config.enforce_available_locales && Object.const_get("I18n::ExceptionHandler").equal?(i18n.config.exception_handler.class) &&
                            i18n.config.exception_handler.singleton_methods.empty?

        none = {} #: Hash[Symbol, untyped]
        tables = i18n.available_locales.all? do |locale|
          Hash === i18n.t(:"i18n.transliterate.rule", locale: locale, resolve: false, default: none)
        end
        tables && Subclasses.unspelled?(Regexp.union(RULE, BACKEND, LOCALES))
      end

      # Whether Base64 itself answers with the copy that module_function made
      # of each def the contract read: Ruby names the def's line for both.
      #: () -> bool
      def self.base64?
        base64 = Object.const_get(:Base64) #: untyped
        %i[strict_encode64 urlsafe_encode64].all? do |name|
          own = Kernel.instance_method(:method).bind_call(base64, name)
          own.owner.equal?(base64.singleton_class) && own.source_location && own.source_location == base64.instance_method(name).source_location
        end && Subclasses.unspelled?(BASE64) && Subclasses.texts.none? { hands_base?(_1) }
      end

      # Whether a text names Base64 for anything but a call on it or a
      # constant in it. A write, a symbol, a string, or an argument can put
      # another object, or other methods, in its place.
      # @rbs text: String
      #: (String) -> bool
      def self.hands_base?(text)
        return false unless text.b.include?("Base64")

        tokens = Ripper.lex(text).map { |_, kind, written| [kind, written] }
        tokens.each_with_index.any? do |(kind, written), at|
          case kind
          when :on_const then written == "Base64" && ![".", "::", "&."].include?(tokens.dig(at + 1, 1))
          when :on_tstring_content then written.to_s.match?(/\A(?:::)?(?:Object::)?Base64\z/)
          else false
          end
        end
      end

      # Whether the class that hashes a text is one of OpenSSL's or of
      # Ruby's own digests.
      #: () -> bool
      def self.digests?
        held = Object.const_get("ActiveSupport::Digest").hash_digest_class
        [Object.const_get("OpenSSL::Digest"), Object.const_get(:Digest)].any? do |library|
          library.constants(false).any? { Reflect.same?(library.const_get(_1), held) }
        end && Subclasses.unspelled?(DIGEST)
      end

      # Whether the encoder is one of Active Support's, the json gem's own
      # generator writes the text, and the encoder gives a String for a text
      # that it escapes.
      #: () -> bool
      def self.json?
        encoding = Object.const_get("ActiveSupport::JSON::Encoding") #: untyped
        json = Object.const_get(:JSON) #: untyped
        own = %i[JSONGemEncoder JSONGemCoderEncoder].filter_map { encoding.const_get(_1) if encoding.const_defined?(_1, false) }
        own.any? { _1.equal?(encoding.json_encoder) } && json.generator.equal?(json.const_get(:Ext).const_get(:Generator)) &&
          String === encoding.json_encoder.new.encode("<\u2028") && Subclasses.unspelled?(ENCODER)
      end

      # Whether each rule for a node is written in Action Text's own file:
      # the conversion calls `plain_text_for_<name>_node` where there is one.
      #: () -> bool
      def self.plain_text?
        conversion = Object.const_get("ActionText::PlainTextConversion") #: untyped
        file = conversion.instance_method(:node_to_plain_text).source_location&.first
        held = conversion.singleton_class.ancestors.take_while { _1 != Object }.reject { _1 == conversion || _1 == Module }
        names = conversion.instance_methods(false) + conversion.private_instance_methods(false)
        names.all? { conversion.instance_method(_1).source_location&.first == file } &&
          held.none? { |each| (each.instance_methods(false) + each.private_instance_methods(false)).any? { NODE_RULE.match?(_1) } } &&
          Subclasses.unspelled?(NODE_RULE)
      end

      # Whether the body of each rich text record is the column that Action
      # Text's content reads, with the reader that Active Record made for it.
      #: () -> bool
      def self.rich_text?
        record = Object.const_get("ActionText::RichText") #: untyped
        [record, *record.descendants].all? do |model|
          model.define_attribute_methods
          Reflect.rich_text?(model.type_for_attribute("body")) && Reflect.ask(model, :instance_method, :body).owner.name.to_s.end_with?("::GeneratedAttributeMethods")
        end
      end
    end

    # Whether nothing makes a subclass of a library's class but the library:
    # the booted app holds none, and no text of the app or its tests may
    # make one later.
    module Subclasses
      # @rbs self.@texts: Hash[String, Array[String]]?

      # @rbs name: String
      # @rbs but: Array[String]
      # @rbs values: bool
      # @rbs texts: Regexp?
      # but names the library's own subclasses. values true refuses each
      # text that hands the class on as a value too, or calls anything but
      # new and create on it. texts is what no text may hold.
      #: (String, ?but: Array[String], ?values: bool, ?texts: Regexp?) -> bool
      def self.none?(name, but: [], values: false, texts: nil)
        return false unless defined?(Rails.root)

        below = [Object.const_get(name)] #: Array[untyped]
        while (klass = below.shift)
          made = klass.subclasses #: Array[untyped]
          return false unless made.all? { but.include?(Module.instance_method(:name).bind_call(_1)) }

          below.concat(made)
        end
        self.texts.none? { |text| (texts && text.b.match?(texts)) || makes?(text, [name, *but], values:) }
      rescue StandardError, ScriptError
        false
      end

      # What a move of a Time or a Date by the calendar runs on it, beside
      # the methods of DateAndTime::Calculations.
      MOVES = %w[+ - acts_like? advance ago change since in to_date day month year wday beginning_of_day middle_of_day end_of_day beginning_of_hour end_of_hour
                 beginning_of_minute end_of_minute midnight at_midnight at_beginning_of_day midday noon at_midday at_noon at_middle_of_day at_end_of_day at_beginning_of_hour
                 at_end_of_hour at_beginning_of_minute at_end_of_minute prev_day next_day prev_month next_month prev_year next_year
                 seconds_since_midnight seconds_until_end_of_day].freeze #: Array[String]

      # Whether each class below Time and Date moves as the library's own
      # does: none in the booted app answers a move itself, as Zip::DOSTime
      # does not, and no text of the app makes another class, which may be
      # loaded after the boot. A text that gives one of these classes another
      # name counts as one that makes it.
      #: () -> bool
      def self.plain_moves?
        return false unless defined?(Rails.root)

        names = below(%w[Time Date DateTime].map { Object.const_get(_1) }, MOVES.map(&:to_sym) | Object.const_get("DateAndTime::Calculations").instance_methods(false)) or return false
        lasts = names.map { Regexp.escape(_1.split("::").last.to_s) }.join("|")
        texts.none? { |text| text.b.match?(/[A-Z]\w*\s*=\s*(?:\w*::)*(?:#{lasts})\b(?!\s*[.:(])/n) || makes?(text, names) }
      rescue StandardError, ScriptError
        false
      end

      # The names of the classes and of each one below them, or nil where one
      # below them answers one of the methods itself.
      # @rbs bases: Array[untyped]
      # @rbs methods: Array[Symbol]
      #: (Array[untyped], Array[Symbol]) -> Array[String]?
      def self.below(bases, methods)
        names = [] #: Array[String]
        left = bases.dup #: Array[untyped]
        while (klass = left.shift)
          left.concat(klass.subclasses - bases)
          base = klass.ancestors.find { bases.include?(_1) } #: untyped
          return unless methods.all? { answered_by(klass, _1) == answered_by(base, _1) }

          names << Module.instance_method(:name).bind_call(klass).to_s
        end
        names - [""]
      end

      # The class or module that answers the name on an object of the class.
      # @rbs klass: untyped
      # @rbs name: Symbol
      #: (untyped, Symbol) -> untyped
      def self.answered_by(klass, name) = (Module.instance_method(:instance_method).bind_call(klass, name).owner if klass.method_defined?(name) || klass.private_method_defined?(name))

      # Whether no text of the app holds what the pattern matches.
      # With comments false, a comment may hold it.
      # @rbs pattern: Regexp
      # @rbs comments: bool
      #: (Regexp, ?comments: bool) -> bool
      def self.unspelled?(pattern, comments: true)
        return false unless defined?(Rails.root)

        texts.none? { |text| text.b.match?(pattern) && (comments || code(text).b.match?(pattern)) }
      rescue StandardError
        false
      end

      # The text with its comments left out, or as it is where it does not
      # parse.
      # @rbs text: String
      #: (String) -> String
      def self.code(text)
        require "prism"
        parsed = Trees.parse(text)
        return text unless parsed.success?

        kept = text.b
        parsed.comments.reverse_each { kept[_1.location.start_offset...(_1.location.end_offset)] = "" }
        kept
      end

      # The folders at the top of an app that hold no code of its own: what
      # tools write, and the gems it carries.
      NOT_OWN = %w[tmp log storage public coverage vendor sig].freeze #: Array[String]

      # The app's Ruby texts: every Ruby file under its root, in packs/ and
      # script/ as in app/, since any of them may be autoloaded or loaded.
      #: () -> Array[String]
      def self.texts
        root = Rails.root.to_s #: String
        read = (@texts ||= {}) #: Hash[String, Array[String]]
        read[root] ||= ruby_files(root).map { Inputs.text(_1) }
      end

      # @rbs root: String
      #: (String) -> Array[String]
      def self.ruby_files(root)
        found = [] #: Array[String]
        seen = Set.new #: Set[String]
        folders = [root] #: Array[String]
        while (folder = folders.shift)
          next unless seen.add?(File.realpath(folder))

          Dir.children(folder).sort.each do |name|
            next if name.start_with?(".") || name == "node_modules" || (folder == root && NOT_OWN.include?(name))

            path = File.join(folder, name)
            if File.directory?(path) then folders << path
            elsif File.file?(path) && ruby_file?(path) then found << path
            end
          end
        end
        found
      end

      # Whether Ruby reads the file: by its ending, by the name a tool
      # reads it under, or by its first line.
      # @rbs path: String
      #: (String) -> bool
      def self.ruby_file?(path)
        return true if %w[.rb .rake .ru].include?(File.extname(path)) || File.basename(path) == "Rakefile"

        File.extname(path).empty? && File.binread(path, 100).to_s.match?(/\A#!.*ruby/n)
      end

      # Whether a text may make a subclass of one of the classes: one is
      # named in what a class inherits from or in what Class.new is given,
      # or Class.new is given what names no constant.
      # @rbs text: String
      # @rbs names: Array[String]
      # @rbs values: bool
      #: (String, Array[String], ?values: bool) -> bool
      def self.makes?(text, names, values: false)
        lasts = names.map { _1.split("::").last.to_s }
        return false unless text.b.match?(/\\|Class\s*\.\s*new|#{lasts.join("|")}/)

        require "prism"
        stack = [Trees.parse(text).value] #: Array[Prism::Node]
        while (node = stack.pop)
          case node
          when Prism::ClassNode
            return true if node.superclass && within(node.superclass).any? { names?(_1, names) }
            return true if values && names?(node.constant_path, names)
          when Prism::CallNode
            if values && node.receiver && names?(node.receiver, names)
              return true unless %i[new create].include?(node.name)

              stack.concat(node.compact_child_nodes - [node.receiver])
              next
            end
            first = node.arguments&.arguments&.first
            return true if values && first.is_a?(Prism::StringNode) && node.name == :const_get && lasts.include?(first.unescaped)

            if first && node.name == :new && %w[Class ::Class].include?(node.receiver&.slice)
              inside = within(first)
              return true if inside.any? { names?(_1, names) } || inside.none? { _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }
            end
          when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::SymbolNode, Prism::StringNode
            return true if values && names?(node, names)
          end
          stack.concat(node.compact_child_nodes)
        end
        false
      end

      # @rbs node: Prism::Node
      #: (Prism::Node) -> Array[Prism::Node]
      def self.within(node) = [node, *node.compact_child_nodes.flat_map { within(_1) }]

      # Whether the node is one of the classes by a name that may be it:
      # its last name alone, or under a module that holds it or a value; or
      # that name as a symbol, or as a string with the module in it.
      # @rbs node: Prism::Node
      # @rbs names: Array[String]
      #: (Prism::Node, Array[String]) -> bool
      def self.names?(node, names)
        split = names.map { _1.split("::") }
        case node
        when Prism::ConstantReadNode then split.any? { _1.last == node.name.to_s }
        when Prism::ConstantPathNode
          held = split.select { _1.last == node.name.to_s }
          case (parent = node.parent)
          when Prism::ConstantReadNode, Prism::ConstantPathNode then held.any? { _1[-2] == parent.name.to_s }
          else held.any?
          end
        when Prism::SymbolNode, Prism::StringNode
          return false unless node.unescaped.valid_encoding?

          written = node.unescaped.delete_prefix("::").split("::")
          (written.size > 1 || (written.any? && node.is_a?(Prism::SymbolNode))) && split.any? { |parts| parts.last(written.size) == written }
        else false
        end
      end
    end

    # The methods of Action View's tag builder that take what an element
    # takes. Which of them return an element is for the contract to say, by
    # the compiled code of each (Definitions.compiled?): these are names.
    module TagElements
      BUILDER = "ActionView::Helpers::TagHelper::TagBuilder" #: String

      # The public methods the builder itself has whose parameters are of
      # the kinds given, each under the key a template names it by.
      # @rbs key: String
      # @rbs kinds: Array[Symbol]
      #: (String, Array[Symbol]) -> Array[Hash[String, String]]
      def self.read(key, kinds)
        return [] unless Object.const_defined?(:ActionView)

        builder = Object.const_get(BUILDER) #: untyped
        Module.instance_method(:public_instance_methods).bind_call(builder, false).select do |name|
          Module.instance_method(:instance_method).bind_call(builder, name).parameters.map(&:first) == kinds
        end.map { { key => _1.to_s } }
      rescue NameError
        [] #: Array[Hash[String, String]]
      end
    end

    # Whether the count of rows that update_all and delete_all give is
    # SQLite3's adapter's own. A model may run on any database
    # configuration of any environment (connected_to), and on the one its
    # own class names, so the class of its connection is settled only
    # where all of them name SQLite3's adapter class itself, not a
    # subclass a gem makes. That class must also answer each method a
    # statement goes through with the module the shipped contract read,
    # since a module the app or a gem prepends could give another count.
    # The configurations are read as the app gives them; none is
    # connected to.
    module Counted
      ADAPTER = "ActiveRecord::ConnectionAdapters::SQLite3Adapter" #: String
      # Each method on the way, with the module that answers it in
      # Active Record: update and delete are the ones the query cache
      # writes on the abstract adapter.
      OWNERS = {
        update: "ActiveRecord::ConnectionAdapters::AbstractAdapter", delete: "ActiveRecord::ConnectionAdapters::AbstractAdapter",
        perform_query: "ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements",
        affected_rows: "ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements"
      }.freeze #: Hash[Symbol, String]

      # The methods between them: Rails 8.2 hands a statement over as a
      # QueryIntent, and the versions before it do not have that class.
      EXECUTED = {
        exec_update: "ActiveRecord::ConnectionAdapters::DatabaseStatements", exec_delete: "ActiveRecord::ConnectionAdapters::DatabaseStatements",
        internal_execute: "ActiveRecord::ConnectionAdapters::DatabaseStatements", raw_execute: "ActiveRecord::ConnectionAdapters::DatabaseStatements",
        log: "ActiveRecord::ConnectionAdapters::AbstractAdapter", with_raw_connection: "ActiveRecord::ConnectionAdapters::AbstractAdapter"
      }.freeze #: Hash[Symbol, String]
      # The body of exec_update and of exec_delete. A premise on them would
      # refuse Rails 8.2, which keeps both, deprecated and called by no
      # update or delete, so their text is held here, where the path the
      # app has is known.
      COUNTING = "affected_rows(internal_execute(sql, name, binds))" #: String
      INTENDED = {
        execute_intent: "ActiveRecord::ConnectionAdapters::DatabaseStatements", perform_sync_attempt: "ActiveRecord::ConnectionAdapters::DatabaseStatements"
      }.freeze #: Hash[Symbol, String]
      # The methods of a QueryIntent on the way, which its own class answers.
      INTENT = "ActiveRecord::ConnectionAdapters::QueryIntent" #: String
      INTENT_METHODS = %i[execute! run_query! write_query? deliver_result ensure_result affected_rows].freeze #: Array[Symbol]

      #: () -> bool
      def self.sqlite?
        base = Object.const_get("ActiveRecord::Base") #: untyped
        configured = base.configurations.configurations.map(&:adapter_class)
        own = base.descendants.select { Reflect.tabled?(_1) }.map { _1.connection_db_config.adapter_class }
        adapters = (configured + own).uniq
        adapter = adapters.first #: untyped
        return false unless adapters.one? && adapter.is_a?(Class) && Module.instance_method(:name).bind_call(adapter) == ADAPTER

        intent = Object.const_get("ActiveRecord::ConnectionAdapters").const_defined?(:QueryIntent) ? Object.const_get(INTENT) : nil #: untyped
        return false if intent && INTENT_METHODS.any? { answerer(intent, _1) != INTENT }

        return false unless intent || %i[exec_update exec_delete].all? { counting?(adapter.instance_method(_1)) }

        OWNERS.merge(intent ? INTENDED : EXECUTED).all? { |name, owner| answerer(adapter, name) == owner }
      rescue StandardError, ScriptError
        false
      end

      # Whether a def of the running app is the one line COUNTING.
      # @rbs method: UnboundMethod
      #: (UnboundMethod) -> bool
      def self.counting?(method)
        file, line = method.source_location
        return false unless file && line

        File.readlines(file)[line, 2].to_a.map(&:strip) == [COUNTING, "end"]
      end

      # The name of the module whose def answers a method on the objects of
      # a class, nil where none does.
      # @rbs klass: untyped
      # @rbs name: Symbol
      #: (untyped, Symbol) -> String?
      def self.answerer(klass, name)
        return unless klass.method_defined?(name) || klass.private_method_defined?(name)

        Module.instance_method(:name).bind_call(klass.instance_method(name).owner)
      end
    end

    # Whether every connection of the app is of one adapter class.
    module Connections
      # The adapter classes of Active Record's own, by the gem whose
      # version each one's file asks Bundler for before it defines the
      # class.
      DRIVERS = {
        "sqlite3" => "ActiveRecord::ConnectionAdapters::SQLite3Adapter", "pg" => "ActiveRecord::ConnectionAdapters::PostgreSQLAdapter",
        "mysql2" => "ActiveRecord::ConnectionAdapters::Mysql2Adapter", "trilogy" => "ActiveRecord::ConnectionAdapters::TrilogyAdapter"
      }.freeze #: Hash[String, String]

      # Whether no configuration at all can give a connection of another
      # class. Active Record finds the class by a name in its table of
      # adapters (ConnectionAdapters.resolve), and the file of each of its
      # own first asks Bundler for the driver's gem, which refuses one the
      # lock does not hold. So the lock holds the one driver, the table
      # names no class but Active Record's own and this one, and neither
      # the app nor a gem built on Active Record adds to it later. A gem
      # built on it that this process did not load is not there to be read.
      # @rbs adapter: String
      # @rbs texts: Array[String]
      #: (String, Array[String]) -> bool
      def self.only_driver?(adapter, texts)
        return false unless Object.const_defined?(:Bundler)
        return false if texts.any? { _1.include?("ConnectionAdapters") && _1.match?(/register|@adapters|\\[xu0-7]/) }

        locked = Object.const_get(:Bundler).locked_gems&.specs.to_a.to_h { |spec| [spec.name.to_s, spec.dependencies.map(&:name)] } #: Hash[String, Array[String]]
        return false unless DRIVERS.slice(*locked.keys).values == [adapter]

        table = Object.const_get("ActiveRecord::ConnectionAdapters").instance_variable_get(:@adapters) #: untyped
        return false unless table.is_a?(Hash) && table.values.all? { |given| [adapter, *DRIVERS.values].include?(Array(given).first) }

        locked.all? do |gem, needs|
          next true if %w[activerecord rails].include?(gem) || !needs.intersect?(%w[activerecord rails])

          spec = Gem.loaded_specs[gem] or next false
          Dir.glob("**/*.rb", base: spec.full_gem_path).none? { File.binread(File.join(spec.full_gem_path, _1)).match?(/ConnectionAdapters(?:\.|::)register|connection_adapters\/\w+_adapter\b/) }
        end
      end
    end

    # What a migration's connection is, where the booted app settles it.
    # A migration answers a name it does not define through method_missing,
    # which sends it to the execution strategy, and Rails's own strategy
    # (Migration::DefaultStrategy) sends it to the connection of the
    # database being migrated. That can be any database configuration of
    # any environment, so the connection's class is settled only where
    # every configuration names one adapter class, and the strategy is
    # Rails's own: elsewhere both lists are empty. The configurations are
    # read as the app gives them; none is connected to.
    module Migrations
      # The modules of Active Record whose create_table_definition and
      # update_table_definition the shipped contract read: the abstract
      # adapter's and each adapter's own. An adapter whose methods another
      # module answers, as one a gem ships, makes tables no one read, and
      # its tables are not settled.
      TABLE_MAKERS = %w[
        ActiveRecord::ConnectionAdapters::SchemaStatements ActiveRecord::ConnectionAdapters::SQLite3::SchemaStatements
        ActiveRecord::ConnectionAdapters::PostgreSQL::SchemaStatements ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements
      ].freeze #: Array[String]

      # Each public method of the adapter that ActiveRecord::Migration
      # does not hold itself, as the value of "migration_statements".
      #: () -> Array[Hash[String, String]]
      def self.statements
        adapter = self.adapter or return []

        migration = Object.const_get("ActiveRecord::Migration") #: untyped
        names = adapter.public_instance_methods.reject { migration.method_defined?(_1) || migration.private_method_defined?(_1) }
        names.map(&:to_s).sort.map { { "statement" => _1 } }
      end

      # The classes of what the adapter's create_table and change_table
      # yield, as the value of "migration_tables": the adapter makes them
      # in create_table_definition and update_table_definition, which only
      # build the object, so they are called on an adapter that was never
      # connected.
      #: () -> Array[Hash[String, String]]
      def self.tables
        adapter = self.adapter or return []
        return [] unless %i[create_table_definition update_table_definition].all? { TABLE_MAKERS.include?(Module.instance_method(:name).bind_call(adapter.instance_method(_1).owner)) }

        unconnected = adapter.allocate #: untyped
        definition = Module.instance_method(:name).bind_call(unconnected.__send__(:create_table_definition, "sigfactory").class)
        table = Module.instance_method(:name).bind_call(unconnected.__send__(:update_table_definition, "sigfactory", nil).class)
        definition && table ? [{ "definition" => definition, "table" => table }] : []
      rescue StandardError, ScriptError
        []
      end

      # The one adapter class of every database configuration, nil where
      # there are several or none, where the strategy a migration runs with
      # is another, or where the adapter picks another compatibility
      # behavior.
      #: () -> Class?
      def self.adapter
        return nil unless defined?(ActiveRecord::Migration::DefaultStrategy)

        base = Object.const_get("ActiveRecord::Base") #: untyped
        adapters = base.configurations.configurations.map(&:adapter_class).uniq
        adapter = adapters.first #: untyped
        return nil unless adapters.one? && adapter.is_a?(Class)

        # A migration runs with the adapter's own strategy where the
        # adapter names one, and with Active Record's otherwise.
        active_record = Object.const_get(:ActiveRecord) #: untyped
        held = adapter #: untyped
        own = held.respond_to?(:migration_strategy) ? held.migration_strategy : nil
        return nil unless (own || active_record.migration_strategy).equal?(Object.const_get("ActiveRecord::Migration::DefaultStrategy"))
        return nil unless plain_behavior?(adapter) && Connections.only_driver?(Module.instance_method(:name).bind_call(adapter), Subclasses.texts)

        adapter
      rescue StandardError, ScriptError
        nil
      end

      # Whether the adapter picks Active Record's own compatibility
      # behavior for Migration::Current and each Compatibility class, whose
      # method_missing hands every name back to the migration. A behavior
      # of an adapter's own answers some names itself first. An adapter
      # with no compatibility_behavior_for picks none.
      # @rbs adapter: untyped
      #: (untyped) -> bool
      def self.plain_behavior?(adapter)
        return true unless adapter.method_defined?(:compatibility_behavior_for)

        behavior = Object.const_get("ActiveRecord::Migration::CompatibilityBehavior")
        compatibility = Object.const_get("ActiveRecord::Migration::Compatibility") #: untyped
        classes = [Object.const_get("ActiveRecord::Migration::Current"), *compatibility.version_classes]
        unconnected = adapter.allocate #: untyped
        classes.all? { unconnected.compatibility_behavior_for(_1).equal?(behavior) }
      end
    end

    # The names a FactoryBot definition file may call on the definition
    # proxy, which answers each name it does not define in method_missing.
    # It reads each file as text and never loads it: loading would run the
    # app's test code. Every name a file calls with no receiver counts,
    # wherever the call is, so the list can be wider than the calls that
    # reach the proxy, and a wider list is still true of the proxy: it
    # answers any name. A name the proxy answers with a def, its own or an
    # ancestor's as the booted app holds it, is left out.
    # What FactoryBot's strategy methods give for each factory the booted
    # app defines, by the strategy's name. The build of a factory is
    # `instance_exec` of its constructor, and FactoryBot's own constructor
    # (`initialize_with { new }` in Configuration#initialize) calls the
    # build class's `new`; the create strategy then calls the factory's
    # to_create, and FactoryBot's own is `to_create(&:save!)`. So a
    # factory is typed only where Ruby says that its compiled constructor
    # is that block (Proc#== holds for a proc of the same block, also
    # where a method passed it on as a block), written in the gem's
    # configuration.rb, and that its build class answers `new` with
    # Active Record's own. Its create gives a saved record only where its
    # compiled to_create is the proc `&:save!` makes, by Proc#== again, and
    # no callback runs after the record is saved. A trait can change all
    # of these. So a call with any traits gives what the trait that changes
    # most leaves, and a call that names by a literal only traits that
    # change less has a value of its own, with those traits. A strategy is typed only where
    # its name still finds FactoryBot's own class. Anything else, or any
    # error while asking, leaves the factory untyped. Nothing is
    # compared as text.
    module FactoryStrategies
      # @rbs self.@read: Hash[String, Array[Hash[String, String]]]?

      # The strategies typed, with the class each name must find, and
      # whether its result is saved by to_create.
      OWN = { "build" => ["Build", false], "create" => ["Create", true], "build_stubbed" => ["Stub", false] }.freeze #: Hash[String, [String, bool]]
      # The callbacks that run after the create strategy saved the
      # record. They get the saved record; a factory with one is told
      # apart, since only an assumption about what the callback does keeps
      # the record's columns as the save wrote them.
      LATE = %w[after_create after_all].freeze #: Array[String]
      # How far each outcome is from a saved record: a call with traits
      # gives the farthest of its factory's and its traits' outcomes.
      RANK = { saved: 0, called_back: 1, unsaved: 2 }.freeze #: Hash[Symbol, Integer]
      # The expansion each outcome of create fills.
      KIND = { saved: "factory_saved", called_back: "factory_called_back", unsaved: "factory_unsaved" }.freeze #: Hash[Symbol, String]
      # The name a factory is called by, as a Symbol and as a String,
      # which FactoryBot's registry reads alike.
      NAME = /\A[a-z_]\w*\z/ #: Regexp

      # The values of each expansion, read once.
      # @rbs kind: String
      #: (String) -> Array[Hash[String, String]]
      def self.read(kind)
        (@read ||= values).fetch(kind, [])
      end

      # The values by expansion: saved and unsaved, for calls with and
      # without traits.
      #: () -> Hash[String, Array[Hash[String, String]]]
      def self.values
        found = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[Hash[String, String]]]
        bot = factory_bot or return found

        internal = bot.const_get(:Internal, false) #: untyped
        constructor = own_constructor(bot, internal) or return found
        save = :save!.to_proc
        strategies = OWN.select { |name, (klass, _)| strategy(bot, internal, name, klass) }
        return found if strategies.empty?

        globals = internal.traits.to_a #: Array[untyped]
        internal.factories.each do |factory|
          read = factory_values(factory, constructor, save, globals) or next
          model, names, plain, traits = read
          strategies.each do |name, (_, saves)|
            value = { "strategy" => name, "names" => names, "model" => model }
            found[saves ? KIND.fetch(plain) : "factory_unsaved"] << value
            outcomes = saves ? traits : traits.transform_values { _1 && :unsaved }
            traited(saves ? plain : :unsaved, outcomes).each { |outcome, listed| found["#{KIND.fetch(outcome)}_traited"] << value.merge("traits" => listed) }
          end
        end
        found
      rescue StandardError, ScriptError
        Hash.new { |hash, key| hash[key] = [] }
      end

      # FactoryBot, where the app has loaded it with its strategies.
      #: () -> untyped
      def self.factory_bot
        return nil unless Object.const_defined?(:FactoryBot, false)

        bot = Object.const_get(:FactoryBot, false) #: untyped
        bot.is_a?(Module) && bot.const_defined?(:Internal, false) && bot.const_defined?(:Strategy, false) ? bot : nil
      end

      # The constructor FactoryBot's configuration holds, where it is the
      # block written in the gem's own configuration.rb.
      # @rbs bot: untyped
      # @rbs internal: untyped
      #: (untyped, untyped) -> Proc?
      def self.own_constructor(bot, internal)
        spec = Gem.loaded_specs["factory_bot"] or return nil
        block = internal.configuration.constructor
        file, = block.is_a?(Proc) ? block.source_location : nil
        return nil unless file && File.file?(file)

        own = File.join(File.realpath(spec.full_gem_path), "lib", "factory_bot", "configuration.rb")
        File.realpath(file) == own && bot.const_defined?(:Configuration, false) ? block : nil
      end

      # Whether the strategy's name finds FactoryBot's own class.
      # @rbs bot: untyped
      # @rbs internal: untyped
      # @rbs name: String
      # @rbs klass: String
      #: (untyped, untyped, String, String) -> bool
      def self.strategy(bot, internal, name, klass)
        own = bot.const_get(:Strategy, false).const_get(klass, false)
        internal.strategy_by_name(name.to_sym).equal?(own)
      rescue StandardError
        false
      end

      # What a call with traits gives, each outcome with the traits it is
      # for: "untyped" for any, else the ones that change no more than the
      # outcome allows, each as a Symbol and as a String. Such traits
      # together change no more than one of them does: the to_create and the
      # constructor are the last ones a trait set, else the factory's, and
      # each callback was a trait's or the factory's. The same overload
      # takes a call with no trait, so the factory alone must allow the
      # outcome too. A trait that names another trait is in no list: which
      # one of that name it finds, FactoryBot decides by the factory that
      # ran first with it, and the tests may run in another order.
      # @rbs plain: Symbol
      # @rbs traits: Hash[[String, bool], Symbol?]
      #: (Symbol, Hash[[String, bool], Symbol?]) -> Array[[Symbol, String]]
      def self.traited(plain, traits)
        outcomes = [plain, *traits.values]
        farthest = outcomes.include?(nil) ? nil : outcomes.compact.max_by { RANK.fetch(_1) }
        found = [] #: Array[[Symbol, String]]
        before = [] #: Array[String]
        RANK.each do |outcome, rank|
          return found << [outcome, "untyped"] if outcome == farthest
          next if RANK.fetch(plain) > rank

          listed = traits.select { |(name, alone), given| alone && given && RANK.fetch(given) <= rank && NAME.match?(name) }.keys.map(&:first)
          found << [outcome, "(#{literals(listed)})"] unless listed == before
          before = listed
        end
        found
      end

      # Each name as a Symbol and as a String, as a union of RBS.
      # @rbs names: Array[String]
      #: (Array[String]) -> String
      def self.literals(names) = names.flat_map { [":#{_1}", "\"#{_1}\""] }.join(" | ")

      # The model, the names, what a call without traits gives, :saved,
      # :called_back, or :unsaved, and what a call with each trait alone
      # gives, nil for untyped, by the trait's name and whether it names no
      # other trait.
      # @rbs factory: untyped
      # @rbs constructor: Proc
      # @rbs save: Proc
      # @rbs globals: Array[untyped]
      #: (untyped, Proc, Proc, Array[untyped]) -> [String, String, Symbol, Hash[[String, bool], Symbol?]]?
      def self.factory_values(factory, constructor, save, globals)
        factory.compile
        klass = factory.build_class
        return nil unless klass.is_a?(Class) && defined?(ActiveRecord::Base) && Reflect.ask(klass, :<, ActiveRecord::Base) && Reflect.tabled?(klass)

        subclasses = klass.__send__(:descendants) #: Array[untyped]
        model = Module.instance_method(:name).bind_call(klass) #: String?
        # Active Record's new can give a subclass, whose own new then runs,
        # and calls on to Ruby's.
        return nil unless model && [klass, *subclasses].all? { own_new?(_1) }

        called = factory.names.map(&:to_s).grep(NAME)
        return nil if called.empty?

        plain = outcome(factory, constructor, save) or return nil
        traits = {} #: Hash[[String, bool], Symbol?]
        [*factory.defined_traits, *globals].uniq(&:name).each do |trait|
          given = outcome(factory.with_traits([trait.name]), constructor, save)
          traits[[trait.name, alone?(trait)]] = given
        end
        # A trait of no factory finds the traits it names in the factory that
        # ran first with it, and keeps them, so what it gives here says
        # nothing of another run. Any trait that names one may reach it.
        if globals.any? { !alone?(_1) }
          plain = :unsaved unless plain_names?(factory)
          traits.each { |key, given| traits[key] = :unsaved if given && !key.last }
        end
        [model, literals(called), plain, traits]
      rescue StandardError, ScriptError
        nil
      end

      # Whether a trait that ran once names no other trait. FactoryBot puts
      # the names it met in the trait's definition when it compiles it.
      # @rbs trait: untyped
      #: (untyped) -> bool
      def self.alone?(trait)
        definition = trait.definition
        [:@base_traits, :@additional_traits].all? { definition.instance_variable_get(_1).empty? }
      rescue StandardError
        false
      end

      # Whether neither the factory nor a parent of it names a trait.
      # @rbs factory: untyped
      #: (untyped) -> bool
      def self.plain_names?(factory)
        until factory.is_a?(Object.const_get(:FactoryBot, false).const_get(:NullFactory, false))
          return false unless alone?(factory)

          factory = factory.send(:parent)
        end
        true
      rescue StandardError
        false
      end

      # Whether the class answers `new` with Active Record's, which calls
      # Ruby's own.
      # @rbs klass: untyped
      #: (untyped) -> bool
      def self.own_new?(klass)
        found = Reflect.ask(klass, :method, :new)
        Reflect.same?(found.owner, ActiveRecord::Inheritance::ClassMethods) && Reflect.same?(found.super_method&.owner, Class)
      end

      # What one factory, with the traits it was given, gives.
      # @rbs factory: untyped
      # @rbs constructor: Proc
      # @rbs save: Proc
      #: (untyped, Proc, Proc) -> Symbol?
      def self.outcome(factory, constructor, save)
        factory.compile
        return nil unless factory.send(:compiled_constructor) == constructor

        return :unsaved unless factory.send(:compiled_to_create) == save

        factory.send(:callbacks).any? { LATE.include?(_1.name.to_s) } ? :called_back : :saved
      rescue StandardError, ScriptError
        nil
      end
    end

    module FactoryAttributes
      # The paths FactoryBot reads definitions from where the app sets none:
      # each as a folder and as one file with .rb added.
      PATHS = %w[factories test/factories spec/factories].freeze #: Array[String]

      # Each name, as the value of the expansion "factory_attributes".
      # @rbs root: String
      #: (String) -> Array[Hash[String, String]]
      def self.read(root)
        proxy = self.proxy or return []

        require "prism"
        names = files(root).flat_map { calls(Trees.parse(Inputs.text(_1)).value) }.uniq
        names.reject { proxy.method_defined?(_1) || proxy.private_method_defined?(_1) }.sort.map { { "accessor" => _1 } }
      end

      # FactoryBot's definition proxy, where the app has loaded it.
      #: () -> Module?
      def self.proxy
        return nil unless Object.const_defined?(:FactoryBot, false)

        factory_bot = Object.const_get(:FactoryBot, false) #: untyped
        return nil unless factory_bot.is_a?(Module) && factory_bot.const_defined?(:DefinitionProxy, false)

        found = factory_bot.const_get(:DefinitionProxy, false) #: untyped
        found.is_a?(Class) ? found : nil
      end

      # The glob patterns of the definition files under the root, from the
      # paths FactoryBot reads (definition_file_paths) where it is loaded,
      # else none: the facts read these files, so a change to one reads the
      # app again.
      # @rbs root: String
      #: (String) -> Array[String]
      def self.patterns(root)
        return [] unless proxy

        factory_bot = Object.const_get(:FactoryBot, false) #: untyped
        paths = factory_bot.respond_to?(:definition_file_paths) ? Array(factory_bot.definition_file_paths) : PATHS #: Array[untyped]
        paths.filter_map do |path|
          full = File.expand_path(path.to_s, root)
          full.start_with?("#{root}/") ? full.delete_prefix("#{root}/") : nil
        end.flat_map { ["#{_1}.rb", "#{_1}/**/*.rb"] }
      end

      # The definition files under the root, sorted.
      # @rbs root: String
      #: (String) -> Array[String]
      def self.files(root) = patterns(root).flat_map { Dir.glob(_1, base: root) }.uniq.sort.map { File.join(root, _1) }.select { File.file?(_1) }

      # The name of each call with no receiver in the tree.
      # @rbs node: untyped
      #: (untyped) -> Array[String]
      def self.calls(node)
        found = node.is_a?(Prism::CallNode) && node.receiver.nil? ? [node.name.to_s] : [] #: Array[String]
        found + node.compact_child_nodes.flat_map { calls(_1) }
      end
    end

    # The values of each expansion a row of the request names, or the
    # request names alone, as it does for a name a library answers in
    # method_missing, which has no def to ask about; nil when it names
    # none. A value that does not fit the forms is left out: no name or
    # type can be made of it.
    # @rbs request: Array[Hash[String, untyped]]?
    # @rbs named: Array[String]?
    #: (Array[Hash[String, untyped]]?, ?Array[String]?) -> Hash[String, Array[Hash[String, String]]]?
    def self.expansions(request, named = nil)
      names = ((request || []).filter_map { _1["expands"] } + (named || [])).uniq.sort
      return nil if names.empty?

      names.to_h do |name|
        reader = EXPANSIONS.fetch(name, nil)
        values = reader ? reader.call : [] #: Array[Hash[String, String]]
        fills = EXPANSION_FILLS.fetch(name, [])
        fit = values.select { |value| value.keys.sort == fills && value.all? { |key, text| text.match?(EXPANSION_FORMS.fetch(key)) } }
        [name, fit.uniq.sort_by { _1.values }]
      end
    end

    # Whether sigfactory declares the statements a migration calls: the app
    # settles what answers them, and no other signature declares the
    # migration, as an RBS collection's of Active Record does. Elsewhere
    # each statement of db/ is a finding that says nothing of the app, so
    # db/ is read only where the app asks for it.
    # @rbs declared: Set[String]?
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Set[String]?, Hash[String, Array[Hash[String, String]]]?) -> bool
    def self.migrations_typed?(declared, expansions)
      return false if declared.nil? || declared.include?("ActiveRecord::Migration")

      %w[migration_statements migration_tables].all? { expansions&.fetch(_1, nil)&.any? }
    end

    # The classes the shipped contracts' types name, but for one that
    # answers any call through method_missing: a skeleton of it would refuse
    # calls that work, so the type that names it stays unwritten.
    # @rbs names: Array[String]?
    #: (Array[String]?) -> Array[String]
    def self.named_classes(names) = (names || []).reject { !NAMED_CALLS.include?(_1) && answers_any?(_1) }

    # The classes an expansion's values name that a filled type returns or
    # yields, as the app's own subclass of Rails::Application or the table
    # definition of the database's adapter: the app has to
    # describe each, as any class outside its code that it leans on. A
    # model is the app's own, and is read with the models.
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Hash[String, Array[Hash[String, String]]]?) -> Array[String]
    def self.expanded_classes(expansions)
      (expansions || {}).values.flatten.flat_map { _1.values_at("application", "definition", "table", "routes", "connection").compact }.uniq - [APPLICATION_OBJECT]
    end

    # Looking up a name inside a reopened test class also loads the
    # enclosing class, even if the name itself belongs to a library.
    # @rbs reference: Hash[String, untyped]
    # @rbs deferred: Array[String]
    #: (Hash[String, untyped], Array[String]) -> bool
    def self.test_reference?(reference, deferred)
      deferred.include?(reference.fetch("path").delete_prefix("::")) ||
        reference.fetch("nesting").any? { |name| deferred.include?(name.delete_prefix("::")) }
    end

    # The class each `Path[number]` the checked code writes gives, as an
    # ActiveRecord::Migration[8.0] superclass gives a class of
    # Migration::Compatibility, by the path with its class or module
    # resolved, as Signatures resolves it. A call that gives no named
    # class, as ActiveRecord::Schema[8.1] gives a class of its own with no
    # name, is left out, and the superclass stays unwritten.
    # @rbs reader: Namespaces
    # @rbs referenced: Array[Hash[String, untyped]]
    #: (Namespaces, Array[Hash[String, untyped]]) -> Hash[String, String]
    def self.indexed(reader, referenced)
      found = {} #: Hash[String, String]
      referenced.each do |reference|
        written = reference.fetch("path").match(/\A(?<path>.+)(?<index>\[[^\]]+\])\z/) or next
        base = reader.resolve(written[:path], reference.fetch("nesting")) or next
        given = reader.resolve(reference.fetch("path"), reference.fetch("nesting")) or next
        found["#{base}#{written[:index]}"] = given
      end
      found
    end

    # The superclasses, nearest first, of each library class that a class
    # of the app inherits from, so a reader of two families of the app's
    # classes knows that no class of the app stands above that class. A
    # superclass never changes, so what the boot shows holds on. A class
    # with no name is left out: no text names it. The boot loads no test, so
    # a class that the checked code names counts too, where each place that
    # writes its path means that class: a test inherits from
    # ActionDispatch::IntegrationTest, and with no word of what stands above
    # it, a variable of a test could be one of a controller.
    # @rbs namespaces: Array[Hash[Symbol, untyped]]
    # @rbs reader: Namespaces
    # @rbs referenced: Array[Hash[String, untyped]]
    #: (Array[Hash[Symbol, untyped]], Namespaces, Array[Hash[String, untyped]]) -> Hash[String, Array[String]]
    def self.lineages(namespaces, reader, referenced)
      own = namespaces.to_set { _1.fetch(:name).to_s.delete_prefix("::") } #: Set[String]
      written = referenced.group_by { _1.fetch("path").to_s.delete_prefix("::") }.filter_map do |path, places|
        path if places.all? { reader.resolve(_1.fetch("path"), _1.fetch("nesting")) == path } && Class === Object.const_get(path)
      end #: Array[String]
      above = (namespaces.filter_map { _1[:superclass]&.to_s&.delete_prefix("::") } | written) - own.to_a - %w[Object BasicObject] #: Array[String]
      above.sort.to_h do |name|
        [name, ancestors_of(Object.const_get(name)).grep(Class).drop(1).filter_map { Namespaces::MODULE_NAME.bind_call(_1) }]
      end
    end

    # The name Signatures gives the singleton class of Rails.application
    # where the object answers methods of its own (Facts::APPLICATION_OBJECT).
    APPLICATION_OBJECT = "Sigfactory::ApplicationObject" #: String

    # The object Rails.application holds where it answers methods of its
    # own, as `class << Rails.application` gives it: the named class it is
    # an instance of, and the public methods the object answers ahead of
    # that class, with their parameters. nil for an object with none, or
    # one of a class with no name.
    #: () -> Hash[Symbol, untyped]?
    def self.application_object
      return nil unless Object.const_defined?(:Rails)

      rails = Object.const_get(:Rails) #: untyped
      application = rails.respond_to?(:application) ? rails.application : nil
      return nil if application.nil?

      names = application.singleton_methods.select { application.singleton_class.public_method_defined?(_1) }.sort #: Array[Symbol]
      return nil if names.empty?

      superclass = Module.instance_method(:name).bind_call(application.class) or return nil
      { superclass: superclass, methods: names.map { method_fact(_1, false, "public", application.method(_1)) } }
    end

    # The request's rows with each template filled by the values of its
    # expansion: one row for each value, none where the app gave none. A
    # name with no template, such as a method a guard calls, is asked once.
    # @rbs request: Array[Hash[String, untyped]]?
    # @rbs expansions: Hash[String, Array[Hash[String, String]]]?
    #: (Array[Hash[String, untyped]]?, Hash[String, Array[Hash[String, String]]]?) -> Array[Hash[String, untyped]]?
    def self.filled(request, expansions)
      return nil unless request

      rows = request.flat_map do |row|
        name = row["expands"] or next [row]
        (expansions&.fetch(name, nil) || []).map do |value|
          fill = value.to_h { [_1.to_sym, _2] }
          row.reject { |key, _| key == "expands" }.merge("owner" => format(row.fetch("owner"), **fill), "name" => format(row.fetch("name"), **fill))
        end
      end #: Array[Hash[String, untyped]]
      rows.uniq
    end

    # What the app holds of each method of a library that a shipped
    # contract stands on, nil when the request names none. Definitions is
    # loaded here and not at the top: it needs Prism, and an app that no
    # contract speaks of is read without it.
    # @rbs request: Array[Hash[String, untyped]]?
    # @rbs root: String
    #: (Array[Hash[String, untyped]]?, String) -> Array[Hash[Symbol, untyped]]?
    def self.bodies(request, root)
      return nil unless request

      require_relative "definitions"
      Definitions.read(request, root)
    end

    # What the app holds of each method a shipped contract types, nil when
    # the request names none.
    # @rbs request: Array[Hash[String, untyped]]?
    # @rbs root: String
    #: (Array[Hash[String, untyped]]?, String) -> Array[Hash[Symbol, untyped]]?
    def self.typed_methods(request, root)
      return nil unless request

      require_relative "definitions"
      who, what = request.partition { _1["core"] }
      Definitions.typed(what, root) + Definitions.answering(who, root)
    end

    # Each name ActiveSupport.on_load has run blocks for, with the one named
    # class or module it ran them on: a block the app hands it runs with that
    # one as self. The base is nil for a name with several, such as
    # :action_controller for both kinds of controller, and for an object.
    #: () -> Array[Hash[Symbol, String?]]
    def self.load_hooks
      loaded = ActiveSupport.instance_variable_get(:@loaded) || {} #: Hash[Symbol, Array[untyped]]
      loaded.filter_map do |name, bases|
        # An app's class may have an `eql?` of its own.
        apart = bases.uniq(&:__id__)
        only = apart.first if apart.size == 1
        { name: name.to_s, base: (Namespaces::MODULE_NAME.bind_call(only) if Module === only) } unless bases.empty?
      end.sort_by { _1[:name].to_s }
    end

    # A load hook that the checked code gives a block, as sigfactory asks
    # about it: `::<on_load:active_record>`.
    HOOKED = /\A::<on_load:(\w+)>\z/ #: Regexp

    # The references with the class or module of each asked load hook in its
    # place, since the code that gives the hook a block need not name it. A
    # hook with no such class says nothing.
    # @rbs referenced: Array[Hash[String, untyped]]
    #: (Array[Hash[String, untyped]]) -> Array[Hash[String, untyped]]
    def self.hooked(referenced)
      asked, named = referenced.partition { HOOKED.match?(_1.fetch("path")) }
      return referenced if asked.empty?

      bases = load_hooks.to_h { [_1[:name], _1[:base]] }
      top = [] #: Array[String]
      named | asked.filter_map { |one| (base = bases[one.fetch("path")[HOOKED, 1]]) && { "path" => "::#{base}", "nesting" => top } }
    end

    # The name of each public method that nil answers in the booted app,
    # with `method_missing` where something other than Ruby's own answers
    # it. Every name is listed, Ruby's too: a library may define one on nil
    # in C, where nothing tells it from Ruby's.
    #: () -> Array[String]
    def self.nil_answers
      names = ask(NilClass, :public_instance_methods) #: Array[Symbol]
      missing = ask(NilClass, :instance_method, :method_missing) #: untyped
      names |= [:method_missing] unless Reflect.same?(missing.owner, BasicObject) && missing.source_location.nil?
      names.map(&:to_s).sort
    end

    # The classes of literals can gain public methods at boot. A custom
    # method_missing can handle a name even when the class does not list it.
    #: () -> Hash[String, Array[String]]
    def self.literal_answers
      type = Kernel.instance_method(:class)
      { "::Integer" => 0, "::Float" => 0.0, "::Symbol" => :x, "::String" => "" }.to_h do |name, literal|
        klass = type.bind_call(literal)
        names = ask(klass, :public_instance_methods) #: Array[Symbol]
        missing = ask(klass, :instance_method, :method_missing) #: untyped
        names |= [:method_missing] unless Reflect.same?(missing.owner, BasicObject) && missing.source_location.nil?
        [name, names.map(&:to_s).sort]
      end
    rescue NameError
      {}
    end

    # The name of every public method that any class answers, and
    # method_missing where a library gives classes one. A class of the app
    # answers its own beside them, and any other name raises.
    #: () -> Array[String]
    def self.class_answers
      names = ask(Class, :public_instance_methods) #: Array[Symbol]
      missing = ask(Class, :instance_method, :method_missing) #: untyped
      names |= [:method_missing] unless Reflect.same?(missing.owner, BasicObject) && missing.source_location.nil?
      names.map(&:to_s).sort
    end

    # Which classes of the app give their objects another raise or fail than
    # Kernel's, as `Shop::Job#raise`, and which classes and modules answer
    # another one themselves, as `Shop::Job.raise`. Each is written with
    # `raise` for both names. A member of a Struct whose names a call
    # computes, or a method that is undefined, shows in no text.
    # @rbs namespaces: Array[Hash[Symbol, untyped]]
    #: (Array[Hash[Symbol, untyped]]) -> Array[String]
    def self.other_raises(namespaces)
      namespaces.flat_map do |space|
        mod = Object.const_get(space[:name])
        next [] unless Module === mod

        asked = { "." => ask(mod, :singleton_class) } #: Hash[String, untyped]
        asked["#"] = mod if Class === mod
        asked.reject { |_, on| %i[raise fail].all? { kernels?(on, _1) } }.keys.map { "#{space[:name]}#{_1}raise" }
      rescue NameError
        # Nobody could ask it, so its raise may be any.
        %w[. #].map { "#{space[:name]}#{_1}raise" }
      end.sort
    end

    # Whether the class gives its objects Kernel's method of the name.
    # @rbs on: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def self.kernels?(on, name)
      Reflect.same?(ask(on, :instance_method, name).owner, Kernel)
    rescue NameError
      false
    end

    # What `x.nil?` and its like give for any object of the booted app, by
    # the name (EveryAnswer). It is loaded here, since it needs Prism, and
    # after every class of Rails is.
    # @rbs root: String
    # @rbs models: Array[untyped]
    # @rbs cache: String
    #: (String, Array[untyped], String) -> Hash[String, Hash[Symbol, untyped]]
    def self.every_answers(root, models, cache)
      require_relative "every_answer"
      columns = {} #: Hash[String, String]
      models.each do |klass|
        (klass.attribute_names + klass.attribute_aliases.keys).each { |name| columns[name.to_s] ||= klass.name.to_s }
      rescue StandardError
        # A model with no table has no column to ask of.
        next
      end
      gems = Gem.loaded_specs.values.filter_map { |spec| (dir = real(spec.full_gem_path)) && ["#{dir}/", spec.name] }
      own = "#{real(root)}/"
      shown = lambda do |file|
        dir, name = gems.select { file.start_with?(_1.first) }.max_by { _1.first.size }
        next "#{name} #{file.delete_prefix(dir.to_s)}" if dir && !file.start_with?(own)

        file.start_with?(own) ? file.delete_prefix(own) : File.basename(file)
      end
      # sigfactory's own classes leave with this process.
      modules = self.modules.reject { ask(_1, :name).to_s.start_with?("Sigfactory::") } #: Array[Module]
      EveryAnswer.new(modules, columns: columns, files: files_to_come(root), own: ->(path) { (file = real(path)) ? file.start_with?(own) && gems.none? { file.start_with?(_1.first) && _1.first != own } : false }, cache: LibraryCache.new(cache)) { |path| shown.call(real(path) || path) }.answers.transform_values(&:to_h)
    end

    # The Ruby files of the libraries that this process has not loaded and
    # that a require, or the autoloader of an engine, may load by their
    # names: the ones below the load path or an engine's app/. Another file
    # of a gem, such as an example, runs only where something spells its
    # path.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.files_to_come(root)
      loaded = $LOADED_FEATURES.to_set { real(_1) || _1 }
      files_that_run(root).reject { loaded.include?(_1) }
    end

    # The Ruby files of the libraries that a process may load by their names,
    # loaded or not.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.files_that_run(root)
      folders = Gem.loaded_specs.values.flat_map { |spec| [*spec.full_require_paths, File.join(spec.full_gem_path, "app")] }
      folders = (folders + $LOAD_PATH.map(&:to_s)).filter_map { |dir| (path = real(dir)) && "#{path}/" }.uniq
      bundled(root).filter_map { |file, runs| file if runs && file.start_with?(*folders) }
    end

    # The methods of the libraries that define a method by a name they are
    # handed, which may be one of the asked ones (NameDefiners).
    # @rbs root: String
    # @rbs asked: Array[String]
    # @rbs cache: String
    #: (String, Array[String], String) -> Array[Hash[Symbol, untyped]]
    def self.name_definers(root, asked, cache)
      require_relative "name_definers"
      gems = Gem.loaded_specs.values.filter_map { |spec| (dir = real(spec.full_gem_path)) && ["#{dir}/", spec.name] }
      own = "#{real(root)}/"
      modules = ObjectSpace.each_object(Module).reject { ask(_1, :singleton_class?) } #: Array[Module]
      mine = modules.select do |mod|
        name = ask(mod, :name) or next false
        file = Object.const_source_location(name)&.first
        file.is_a?(String) && file.start_with?(own) && gems.none? { file.start_with?(_1.first) && _1.first != own }
      rescue NameError
        false
      rescue StandardError, LoadError
        # The file that an autoload of the name runs raised, as Active
        # Storage's does in an app with no storage.yml, so whose class it is
        # stays unknown, and what stands above it counts.
        true
      end
      within = mine.grep(Class).flat_map { |mod| ask(mod, :ancestors) }.filter_map { ask(_1, :name) }.to_set
      plain = [Class, Module].flat_map { ask(_1, :ancestors) }
      extended = modules.flat_map { |mod| ask(ask(mod, :singleton_class), :ancestors) }.uniq.reject { ask(_1, :singleton_class?) || plain.include?(_1) }.filter_map { ask(_1, :name) }.to_set
      NameDefiners.new(files_that_run(root), asked, cache: LibraryCache.new(cache)) { |file| gems.select { file.start_with?(_1.first) }.max_by { _1.first.size }&.last || "ruby" }.definers(within, extended).map(&:to_h)
    end

    # The belongs_to associations of each model whose writer is Active
    # Record's own on the model and on every model below it, each with the
    # one class that all of them take: whatever the model is, that writer
    # raises for another value (AssociationWrites). A model below may
    # declare the name again, and a macro such as composed_of writes the
    # writer itself, which only the booted class shows.
    # @rbs models: Array[untyped]
    #: (Array[untyped]) -> Hash[String, Hash[String, String]]
    def self.association_targets(models)
      models.to_h do |klass|
        family = [klass, *klass.descendants]
        targets = klass.reflect_on_all_associations(:belongs_to).filter_map do |reflection|
          target = association_target(klass, reflection.name)
          name = target && Namespaces::MODULE_NAME.bind_call(target)
          [reflection.name.to_s, name] if name && family.all? { Reflect.same?(association_target(_1, reflection.name), target) }
        end
        [klass.name, targets.sort.to_h]
      end.reject { |_, targets| targets.empty? }
    end

    # The file that writes the writer of an association.
    WRITERS = "/active_record/associations/builder/association.rb" #: String

    # @rbs klass: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> untyped
    def self.association_target(klass, name)
      reflection = klass.reflect_on_association(name)
      return if reflection.nil? || reflection.macro != :belongs_to || reflection.polymorphic?

      file, = Reflect.ask(klass, :instance_method, :"#{name}=").source_location
      reflection.klass if file.to_s.end_with?(WRITERS)
    rescue NameError, ArgumentError
      # The class it names is not there, or is no model.
      nil
    end

    # The classes whose objects do not answer `is_a?` as Ruby's own objects
    # do, as a proxy that hands every call on: one may pass for an object of
    # another class. A delegator holds a copy of Ruby's method, in a module
    # with no name, and answers for itself. Rails loads most of its classes
    # when code names them, so each of its parts loads all of its own first,
    # as it does when an app boots in production.
    #: () -> Array[String]
    def self.stand_ins
      (Rails.application.config.eager_load_namespaces - [Rails.application]).each do |part|
        part.eager_load!
      rescue StandardError, ScriptError
        # A part can need a gem that the app does not have. What it holds
        # does not load for the app's code either.
        next
      end
      ObjectSpace.each_object(Class).filter_map do |klass|
        next if Reflect.ask(klass, :singleton_class?)

        method = begin
          Reflect.ask(klass, :instance_method, :is_a?)
        rescue NameError
          nil
        end
        next if method && (Reflect.same?(method.owner, Kernel) || (method.source_location.nil? && Namespaces::MODULE_NAME.bind_call(method.owner).nil?))

        name = Namespaces::MODULE_NAME.bind_call(klass)
        name unless name&.start_with?("Sigfactory::")
      end.uniq.sort
    end

    # What a test of a value's class may take for granted (ClassChecks), after
    # stand_ins has loaded the classes of Rails. apart holds the classes and
    # modules whose `===` is not Module's, as Time's, which takes a
    # TimeWithZone, and those that nil, true, false, or every object is one
    # of. nils holds the classes whose objects answer `nil?` themselves, but
    # for a library's DelegateClass, whose object holds one of a class that
    # the library names, as a Tempfile holds its File. And
    # shadowed holds each name of a constant at the top that another module
    # above a class of the app, or around it, holds too: a method of the
    # class finds that one first. inside holds the same of every module, by
    # the full name there, since code run later may mix one in.
    # @rbs own: Set[String] -- the app's classes and modules
    #: (Set[String]) -> Hash[Symbol, Array[String]]
    def self.class_checks(own)
      name = ->(mod) { Namespaces::MODULE_NAME.bind_call(mod) } #: ^(untyped) -> String?
      method = Kernel.instance_method(:method)
      all = modules.select { |mod| (named = name.call(mod)) && !named.start_with?("Sigfactory::") }
      apart = all.reject do |mod|
        answer = method.bind_call(mod, :===)
        same?(answer.owner, Module) && answer.source_location.nil?
      rescue NameError
        false
      end
      values = [NilClass, TrueClass, FalseClass, Object].flat_map { ancestors_of(_1) }
      nils = all.select do |mod|
        next false if !(Class === mod) || same?(mod, NilClass)
        next false if (above = ancestors_of(mod)).any? { name.call(_1) == "Delegator" } && above.none? { name.call(_1) == "SimpleDelegator" } && !own.include?(name.call(mod))

        !same?(ask(mod, :instance_method, :nil?).owner, Kernel)
      rescue NameError
        true
      end
      { apart: (apart + values).filter_map(&name).uniq.sort, inside: inside(all.grep_v(Class)), shadowed: shadowed(own, all.select { own.include?(name.call(_1)) }), nils: nils.filter_map(&name).uniq.sort }
    end

    # Whether two values are one object. A class of the app may have an
    # `equal?`, an `eql?`, or a `hash` of its own, so none of them is asked.
    # @rbs one: untyped
    # @rbs other: untyped
    #: (untyped, untyped) -> bool
    def self.same?(one, other) = BasicObject.instance_method(:equal?).bind_call(one, other)

    # @rbs mods: Array[untyped]
    #: (Array[untyped]) -> Array[String]
    def self.inside(mods)
      mods.flat_map do |mod|
        named = Namespaces::MODULE_NAME.bind_call(mod)
        ask(mod, :constants).filter_map { |each| "#{named}::#{each}" if Object.const_defined?(each, false) && other_constant?(mod, each) }
      end.uniq.sort
    end

    # Whether a module holds another value than the top under a name. One
    # that neither has loaded may be another.
    # @rbs mod: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def self.other_constant?(mod, name)
      return true if ask(mod, :autoload?, name) || Object.autoload?(name, false)

      !same?(ask(mod, :const_get, name), Object.const_get(name, false))
    end

    # @rbs own: Set[String]
    # @rbs mods: Array[untyped]
    #: (Set[String], Array[untyped]) -> Array[String]
    def self.shadowed(own, mods)
      name = Namespaces::MODULE_NAME
      each_once = ->(all) { all.each_with_object(Set.new.compare_by_identity) { |mod, found| found << mod }.reject { |mod| [Object, Kernel, BasicObject].any? { same?(_1, mod) } } } #: ^(Array[untyped]) -> Array[untyped]
      # The app's own class inside its own module is found by its full name.
      around = mods.flat_map do |mod|
        parts = name.bind_call(mod).split("::")
        parts.each_index.filter_map { |at| (full = parts.take(at + 1).join("::")) && Object.const_defined?(full) ? Object.const_get(full) : nil }
      end
      above = mods.flat_map { |mod| ancestors_of(mod).reject { same?(_1, mod) } }
      among = lambda do |holders, inside|
        holders.grep(Module).flat_map do |holder|
          ask(holder, :constants, false).filter_map do |each|
            next unless Object.const_defined?(each, false)
            next if inside && own.include?("#{name.bind_call(holder)}::#{each}")
            next each.to_s if ask(holder, :autoload?, each, false) || Object.autoload?(each, false)

            each.to_s unless same?(ask(holder, :const_get, each, false), Object.const_get(each, false))
          end
        end
      end #: ^(Array[untyped], bool) -> Array[String]
      (among.call(each_once.call(around), true) + among.call(each_once.call(above), false)).uniq.sort
    end

    # The methods of Rails that hand their argument to an object which an
    # app can put another in the place of, where some class of the app holds
    # one that is not Rails' own: the sanitizer of a view, and the verifier
    # of the signed ids of a model. What Rails' object asks of the argument
    # says nothing of that one. Each class can hold its own.
    #: () -> Array[String]
    def self.other_holders
      found = [] #: Array[String]
      if defined?(ActionView::Helpers::SanitizeHelper)
        own = ->(sanitizer) { sanitizer.method(:sanitize).owner.name == "Rails::HTML::Concern::ComposedSanitize" } #: ^(untyped) -> bool
        views = ObjectSpace.each_object(Class).select { Module.instance_method(:<=).bind_call(_1, ActionView::Helpers::SanitizeHelper) }
        found << "::ActionView::Helpers::SanitizeHelper#sanitize" unless own_holders?(views) { |view| own.call(view.safe_list_sanitizer) }
      end
      if defined?(ActiveRecord::SignedId)
        models = ObjectSpace.each_object(Class).select { Module.instance_method(:<=).bind_call(_1, ActiveRecord::Base) }
        blobs = blob_class&.singleton_class
        ours = own_holders?(models) do |model|
          kept = [model._signed_id_verifier, model.instance_variable_get(:@signed_id_verifier)].compact
          # Active Storage's blobs read a verifier of their own, by a reader
          # that may run before it is made.
          reader = model.method(:signed_id_verifier).owner
          kept << model.signed_id_verifier if blobs&.equal?(reader)
          (Reflect.same?(reader, ActiveRecord::SignedId::ClassMethods) || blobs&.equal?(reader)) && kept.all? { _1.instance_of?(ActiveSupport::MessageVerifier) }
        end
        table = ActiveRecord.message_verifiers if ActiveRecord.respond_to?(:message_verifiers)
        ours &&= table.nil? || table.instance_of?(ActiveSupport::MessageVerifiers)
        found << "::ActiveRecord::SignedId::ClassMethods#find_signed!" unless ours
      end
      found << "::ActionDispatch::Http::Parameters#parameters" if defined?(ActionDispatch::Request) && !plain_requests?
      found.concat(changed_conversions) if defined?(ActionDispatch::Request)
      found.sort
    end

    # The keys that a route gives a default of a class that no request holds,
    # as `format: :json` does: the router puts it among the parameters as it
    # is. Nil where a constraint takes the parameters of the path and may
    # change them, or where a route cannot be read.
    #: () -> Array[String]?
    def self.odd_defaults
      return [] unless defined?(ActionDispatch::Routing::RouteSet) && defined?(Rails)

      app = Object.const_get(:Rails).application #: untyped
      app.reload_routes_unless_loaded if app.respond_to?(:reload_routes_unless_loaded)
      sets = [app.routes] #: Array[untyped]
      found = [] #: Array[String]
      kind = Object.const_get("ActionDispatch::Routing::RouteSet") #: untyped
      engine = Object.const_get("Rails::Engine") #: untyped
      sets.each do |set|
        set.routes.each do |route|
          return nil if RouteSegments.constraints(route.app).any? { RouteSegments.takes_parameters?(_1) }

          found.concat(route.defaults.filter_map { |key, value| key.to_s unless plain_default?(value) })
          to = route.app
          # An endpoint of Rails, such as a redirect, answers itself.
          to = to.app while to.respond_to?(:app) && !to.is_a?(kind) && !(to.is_a?(Class) && to < engine) && !to.is_a?(engine) && !to.app.equal?(to)
          to = to.public_send(:instance) if to.is_a?(Class) && to < engine
          to = to.routes if to.is_a?(engine)
          sets << to if to.is_a?(kind) && sets.none? { _1.equal?(to) }
        end
      end
      found.uniq.sort
    rescue StandardError, LoadError
      nil
    end

    # The keys of a request's parameters that a library's method on a
    # controller may write, as rails_param's `param! :day, Date` does, each
    # with the place: "*" stands for a key that the text does not spell. It
    # asks the files of each module and class of a gem among the ancestors of
    # every controller, and of the controller's own class, but Rails' own. Nil
    # where one cannot be read.
    #: () -> Hash[String, String]?
    def self.library_writes
      return {} unless defined?(ActionController::Metal)

      require_relative "request_writes"
      metal = Object.const_get("ActionController::Metal") #: untyped
      gems = Gem.loaded_specs.values.filter_map { |spec| (dir = real(spec.full_gem_path)) && ["#{dir}/", spec.name] } #: Array[[String, String]]
      controllers = ObjectSpace.each_object(Class).select { ancestors_of(_1).include?(metal) }
      # What every object answers is no method of a controller.
      above = controllers.flat_map { ancestors_of(_1) + ancestors_of(_1.singleton_class) }.uniq - ancestors_of(Object) - ancestors_of(Object.singleton_class)
      files = above.flat_map do |mod|
        made = ask(mod, :instance_methods, false) + ask(mod, :private_instance_methods, false) #: Array[Symbol]
        name = ask(mod, :name)
        [*made.map { |method| ask(mod, :instance_method, method).source_location&.first }, *(Object.const_source_location(name)&.first if name)]
      end
      found = {} #: Hash[String, String]
      files.compact.uniq.sort.each do |file|
        path = real(file) or next
        dir, gem = gems.select { path.start_with?(_1.first) }.max_by { _1.first.size }
        next if dir.nil? || gem.nil? || RAILS_GEMS.include?(gem)

        written = RequestWrites.every(Inputs.text(path), "#{gem} #{path.delete_prefix(dir)}") do |name|
          Dir.glob("#{dir}{app,lib}/**/*.rb").filter_map { |one| Inputs.text(one).then { _1 if _1.match?(/\bclass\s+(?:\w+::)*#{name}\b/) } }
        end
        written.each { |key, place| found[key] ||= place }
      end
      found.sort.to_h
    rescue StandardError, LoadError
      nil
    end

    # Whether a default of a route is of a class that a request can hold.
    # @rbs value: untyped
    #: (untyped) -> bool
    def self.plain_default?(value)
      case value
      when nil, true, false then true
      when Array then value.instance_of?(Array)
      when Hash then value.instance_of?(Hash)
      else [String, Integer, Float].any? { value.instance_of?(_1) }
      end
    end

    # Whether Rails' own code alone makes the values of a request: the one
    # parser of a body is the one of Rails for JSON, which gives no times and
    # stands on the json gem, and the builder of the parameters is Rails'.
    #: () -> bool
    def self.plain_requests?
      dispatch = Object.const_get(:ActionDispatch) #: untyped
      support = Object.const_get(:ActiveSupport) #: untyped
      parser = Object.const_get("JSON::Parser") #: untyped
      own = dispatch::Http::Parameters.instance_method(:parameters).source_location&.first
      parsers = dispatch::Request.parameter_parsers
      builder = dispatch::ParamBuilder
      json = ::JSON.method(:parse)
      request_kinds.all? { _1.instance_method(:presence).owner.equal?(::Object) } && parsers.keys == [:json] && !own.nil? && parsers[:json].source_location&.first == own && !support.parse_json_times &&
        builder.default.instance_of?(builder) && builder.default.singleton_methods.empty? &&
        json.owner.equal?(::JSON.singleton_class) && json.source_location&.first.to_s.end_with?("/json/common.rb") && parser.name.to_s.start_with?("JSON::Ext::")
    rescue StandardError, LoadError
      false
    end

    # The classes of what a request holds under a key.
    #: () -> Array[untyped]
    def self.request_kinds
      [::String, ::Integer, ::Float, ::Array, ::TrueClass, ::FalseClass, ::NilClass, Object.const_get("ActionDispatch::Http::UploadedFile"), Object.const_get("ActionController::Parameters")]
    end

    # The conversions of those classes that Ruby does not define itself. The
    # one that Rails writes, on Parameters, hands it on to its Hash. A
    # method_missing answers each that a class lacks, as Array lacks to_i.
    #: () -> Array[String]
    def self.changed_conversions
      hashes = [::Hash, Object.const_get("ActiveSupport::HashWithIndifferentAccess")] #: Array[untyped]
      changed = (request_kinds.product(%i[to_i to_f to_s method_missing]) + hashes.product(%i[to_s])).select { |kind, name| kind.method_defined?(name) || kind.private_method_defined?(name) }.filter_map do |kind, name|
        path = kind.instance_method(name).source_location&.first
        rails = name == :to_s && kind.name == "ActionController::Parameters" && path == kind.instance_method(:permit).source_location&.first
        "::#{kind.name}##{name}" unless path.nil? || path.start_with?("<internal:") || rails
      end
      changed.flat_map { |each| each.end_with?("#method_missing") ? %w[to_i to_f to_s].map { |name| each.sub(/method_missing\z/, name) } : [each] }.uniq
    rescue NameError
      %w[::Object#to_i ::Object#to_f ::Object#to_s]
    end

    # Active Storage's class of blobs. Asking whether it is defined loads it,
    # and its body raises where the app has no config/storage.yml. Such an
    # app gets no name for it, so a class that is half loaded counts as one
    # that is not Rails' own.
    #: () -> untyped
    def self.blob_class
      ActiveStorage::Blob if defined?(ActiveStorage::Blob)
    rescue ScriptError, StandardError
      nil
    end

    # Whether each of these classes holds an object of Rails' own. One that
    # cannot say counts as one that does not.
    # @rbs classes: Array[untyped]
    #: (Array[untyped]) { (untyped) -> boolish } -> bool
    def self.own_holders?(classes, &)
      classes.all?(&)
    rescue StandardError
      false
    end

    # Each of the methods of Ruby's own that something outside Ruby has
    # written again, on the class or on one below it, as SafeBuffer does
    # with String#+, with the names of what answers in its place. What is
    # known of Ruby's method says nothing of an object of such a class. It
    # is asked after stand_ins, which loads the classes of Rails. A function
    # of Kernel runs on self, whose class has a signature of its own, so
    # only Kernel's own is asked about.
    # @rbs methods: Array[String] -- as "::String#+" and "::File.open"
    #: (Array[String]) -> Hash[String, Array[String]]
    def self.replaced_core(methods)
      ruby = RbConfig::CONFIG.values_at("rubylibdir", "rubyarchdir").compact.filter_map { real(_1) }.map { "#{_1}/" }
      gems = real(Gem.default_dir)
      own = lambda do |method|
        path = method.source_location&.first
        next true if path.nil? || path.start_with?("<internal:")

        file = real(path) || path
        ruby.any? { file.start_with?(_1) } && !(gems && file.start_with?("#{gems}/"))
      end #: ^(UnboundMethod) -> bool
      lookup = Module.instance_method(:instance_method)
      under = Module.instance_method(:<=)
      modules = ObjectSpace.each_object(Module).to_a
      # Most of the methods belong to a few classes.
      below = {} #: Hash[Module, Array[Module]]
      below.compare_by_identity
      methods.sort.to_h do |key|
        path, kind, name = key.delete_prefix("::").partition(/[#.]/)
        owner = Object.const_get(path)
        owner = owner.singleton_class if kind == "."
        ours = lookup.bind_call(owner, name)
        holders = Reflect.same?(owner, Kernel) ? [owner] : (below[owner] ||= modules.select { under.bind_call(_1, owner) })
        answers = holders.filter_map do |holder|
          method = lookup.bind_call(holder, name)
          next if Reflect.same?(method.owner, ours.owner) && own.call(method)

          Namespaces::MODULE_NAME.bind_call(method.owner) || "(no name)"
        rescue NameError
          # The class took the method away.
          Namespaces::MODULE_NAME.bind_call(holder) || "(no name)"
        end
        [key, answers.uniq.sort]
      end.reject { |_, answers| answers.empty? }
    end

    # What each method that computes the name of an instance variable from
    # the name of its object's class writes, by the class (ClassNamed). A row
    # stands only where the app holds the very defs of the text and Ruby's
    # and Active Support's own methods for the calls, on every class there is;
    # a class with no name writes nothing, since its `#<Class:0x...>` makes
    # no name of a variable.
    # @rbs root: String
    #: (String) -> Array[Hash[Symbol, untyped]]
    def self.class_named(root)
      require_relative "class_named"
      real = File.realpath(root)
      found = Dir.glob("{app,lib}/**/*.rb", base: root).sort.flat_map do |path|
        ClassNamed.writes(Inputs.text(File.join(root, path))).map { [path, _1] }
      end #: Array[[String, ClassNamed::Write]]
      return [] if found.empty?

      support = Gem.loaded_specs["activesupport"]&.full_gem_path
      every = modules.grep(Class)
      found.group_by { |path, write| [path, write.owner, write.wording, write.through] }.each_value.filter_map do |group|
        path, write = group.first || next
        owner = write.owner
        mod = Object.const_get(owner)
        next unless write.calls.all? { |call| call == "name" || strings_own?(call, support) }

        file = File.realpath(File.join(real, path))
        hosts = every.select { ask(_1, :<=, mod) }
        held = hosts.all? do |host|
          defs = write.through.merge(group.to_h { |_, each| [each.method, each.defined] })
          defs.all? { |name, line| Reflect.same?((body = ask(host, :instance_method, name)).owner, mod) && body.source_location == [file, line] } &&
            Reflect.same?(ask(host, :instance_method, :class).owner, Kernel) && Reflect.same?((on = ask(host, :method, write.calls.first)).owner, Module) && on.source_location.nil?
        end
        next unless held

        names = hosts.filter_map { |host| Namespaces::MODULE_NAME.bind_call(host) }.sort.to_h { [_1, ClassNamed.variable(write, _1)] }
        { owner:, wording: write.wording, names: names.compact }
      rescue NameError, ArgumentError, TypeError
        nil
      end
    end

    # Whether a string answers the call with Ruby's own method or with
    # Active Support's.
    # @rbs call: String
    # @rbs support: String?
    #: (String, String?) -> bool
    def self.strings_own?(call, support)
      method = ask(String, :instance_method, call)
      at = method.source_location&.first
      Reflect.same?(method.owner, String) && (at.nil? || (!support.nil? && at.start_with?("#{support}/")))
    rescue NameError
      false
    end

    # The first place in the library files the app has loaded that may write
    # a local of any frame of the app's through its Binding (BindingUses), as
    # "gem path:line", and the first that needs a block of the frame, each
    # nil where there is none. A place of the second kind in a library that
    # names a TracePoint is of the first. A file that is loaded later is not
    # asked, and a compiled one cannot be.
    # @rbs root: String
    #: (String) -> { binding_writer: String?, block_binding_writer: String? }
    def self.binding_writers(root)
      require_relative "binding_uses"
      gems = Gem.loaded_specs.values.filter_map { |spec| (dir = real(spec.full_gem_path)) && ["#{dir}/", spec.name] }
      ruby = RbConfig::CONFIG.values_at("rubylibdir", "rubyarchdir").compact.filter_map { real(_1) }.map { "#{_1}/" }
      own = "#{File.realpath(__dir__ || ".")}/"
      # Where a library file is, or nil for one that is not asked: the app's
      # own, which FrameWrites reads, sigfactory's, and a prompt's.
      placed = lambda do |file|
        next if file.start_with?(own)

        dir, name = gems.select { file.start_with?(_1.first) }.max_by { _1.first.size }
        unless dir
          next if file.start_with?("#{root}/")

          dir = ruby.find { file.start_with?(_1) } || "#{File.dirname(file)}/"
          name = file.delete_prefix(dir).split("/").first.to_s.delete_suffix(".rb")
        end
        "#{name} #{file.delete_prefix(dir)}" unless BindingUses::PROMPTS.include?(name)
      end
      by_block = {} #: Hash[String, String]
      traced = Set.new #: Set[String]
      $LOADED_FEATURES.sort.each do |feature|
        next unless feature.end_with?(".rb") && (file = real(feature)) && (at = placed.call(file))

        text = Inputs.text(file)
        library = at.split.first.to_s
        traced << library if BindingUses.traces?(text)
        any, block = BindingUses.places(text, asserts: at == BindingUses::ASSERTIONS_FILE)
        return { binding_writer: "#{at}:#{any}", block_binding_writer: nil } if any

        by_block[library] ||= "#{at}:#{block}" if block
      end
      if (library, = by_block.find { |name, _| traced.include?(name) })
        return { binding_writer: by_block[library], block_binding_writer: nil }
      end

      proc_methods.each do |name, file, line|
        # A method of a string that names no file shows no text to read, so
        # it counts, unless the text that ran the string is not asked.
        ran = file[/\A\(eval at (.+):\d+\)\z/, 1]
        path = real(ran || file) or return { binding_writer: "#{name} #{file}", block_binding_writer: nil }
        at = placed.call(path) or next
        by_block[at] ||= "#{at}:#{line}" if ran || BindingUses.own?(Inputs.text(path), line)
      end
      { binding_writer: nil, block_binding_writer: by_block.values.first }
    end

    # What the calls in the files of the libraries pass that may reach each
    # asked method, given as `Box.load`, as `Box#load` for a private one of
    # the class's objects, with the classes above it where the app's texts
    # settle them, as `Crate?<Box#load`, or as `Box*load` for a method of
    # either (LibraryCalls, GivenNames.asked). The answers for one name hold
    # the calls of every method asked by it, so the last kind is read apart,
    # and widens no answer of the others.
    #
    # Reading the texts took 19 s on the shop, so the answers are kept under
    # all the texts, the asked methods, and sigfactory's own code. What they
    # take from the classes of the process stands beside them and is looked up
    # again: an app gains a class more often than one above an asked class.
    # @rbs asked: Array[String]
    # @rbs files: Array[String]
    # @rbs cache: LibraryCache
    #: (Array[String], Array[String], ?LibraryCache) -> Hash[String, Array[Array[String?]?]]
    def self.library_calls(asked, files, cache = LibraryCache.new)
      require_relative "library_calls"
      return {} if asked.empty?

      selves = Class.ancestors.filter_map { Namespaces::MODULE_NAME.bind_call(_1)&.split("::")&.last }.to_set
      # Many files of sigfactory read the texts, so each of them counts.
      key = LibraryCache.key(__FILE__)
      Dir[File.join(__dir__.to_s, "**/*.rb")].sort.each { LibraryCache.add(key, File.binread(_1)) }
      files.each { LibraryCache.add(key, File.binread(_1)) }
      of_texts = key.hexdigest
      LibraryCache.add(key, selves.sort.join(" "))
      texts = [] #: Array[String]
      shared = nil #: LibraryCalls::Shared?
      of_either, of_one = asked.partition { _1.include?("*") }
      { "library_calls" => of_one, "library_calls_of_either" => of_either }.reject { |_, methods| methods.empty? }.map do |name, methods|
        digest = key.dup
        methods.each { LibraryCache.add(digest, _1) }
        kept = cache.read(name, digest.hexdigest) #: [Hash[String, Hash[String, Array[String]]], Hash[String, Array[Array[String?]?]]]?
        if kept
          loaded = kept.first.empty? ? {} : superclasses #: Hash[String, Array[String]]
          next kept.last if kept.first.all? { |written, held| ClassesAbove.held(loaded, written) == held }
        end

        texts = files.map { Inputs.text(_1) } if texts.empty?
        classes = ClassesAbove.new(texts, superclasses)
        answers = calls_among(methods, texts, selves, classes, shared ||= shared_of(texts, of_texts, cache))
        cache.write(name, digest.hexdigest, [classes.looked_up, answers])
        answers
      end.reduce({}, :merge)
    end

    # What the texts say whatever methods are asked about. One run reads the
    # app up to three times, each time with more methods, and a change of the
    # app asks about others, while the texts stay the same.
    # @rbs texts: Array[String]
    # @rbs key: String
    # @rbs cache: LibraryCache
    #: (Array[String], String, LibraryCache) -> LibraryCalls::Shared
    def self.shared_of(texts, key, cache)
      kept = cache.read("library_texts", key) #: Hash[String, untyped]?
      return LibraryCalls::Shared.from(kept) if kept

      shared = LibraryCalls.shared(texts)
      cache.write("library_texts", key, shared.kept)
      shared
    end

    # The same for methods whose answers may widen one another, from the
    # texts.
    # @rbs methods: Array[String]
    # @rbs texts: Array[String]
    # @rbs selves: Set[String]
    # @rbs classes: ClassesAbove
    # @rbs shared: LibraryCalls::Shared
    #: (Array[String], Array[String], Set[String], ClassesAbove, LibraryCalls::Shared) -> Hash[String, Array[Array[String?]?]]
    def self.calls_among(methods, texts, selves, classes, shared)
      sends = LibraryCalls::SENDS | shared.renames
      names = {} #: Hash[String, Array[String]]
      lines = {} #: Hash[String, Array[Array[String]]]
      named = methods.to_h do |method|
        owner, kind, name = method.partition(/[.#*]/)
        names[name] = (names[name] || []) | { "." => [owner], "#" => [LibraryCalls::OBJECTS] }.fetch(kind, [owner, LibraryCalls::OBJECTS])
        (lines[name] ||= []) << owner.split("<") if kind == "#"
        [method, name]
      end
      found = names.transform_values { Set.new } #: Hash[String, Set[Array[String?]?]]
      values = LibraryValues.of(texts, names.keys)
      read = values.read
      spelling = LibraryCalls.spelling(values.names)
      open = shared.open.to_set
      about = [read, //] #: Array[Regexp]
      above = {} #: Hash[String, ClassesAbove::Related?]
      above = lines.transform_values { classes.related(_1) } if lines.each_value.any? { |each| each.all? { _1.size > 1 } }
      parts = SideBySide.read(texts.each_with_index.to_a) do |part|
        part = part.select { |text, index| open.include?(index) || (raw = text.b).match?(spelling) || raw.match?(read) }
        calls = part.map { |text, _| LibraryCalls.in(text, names, selves, sends, values, about, shared.tables, shared.injectors, above) }
        [calls, classes.looked_up] #: [Array[Hash[String, Array[LibraryCalls::passed]]], Hash[String, Hash[String, Array[String]]]]
      end
      parts.each do |read_calls, looked_up|
        # A class is looked up when a call asks for it, so in a child, while
        # the caller keeps the answers under all that was looked up.
        classes.looked_up.merge!(looked_up)
        read_calls.each { |calls| calls.each { |name, passed| found.fetch(name).merge(passed) } }
      end
      named.transform_values { |name| found.fetch(name).sort_by(&:to_json) }
    end

    # The methods of the app's own that take an argument and that code outside
    # the app may run, each as its name and what it takes: the public ones, and
    # a class's own private ones, since a library's module that goes into the
    # class, or its block of `included`, calls them on self.
    # @rbs namespaces: Array[Hash[Symbol, untyped]]
    #: (Array[Hash[Symbol, untyped]]) -> Array[[String, Array[[String, String?]]]]
    def self.taking(namespaces)
      methods = namespaces.flat_map { _1.fetch(:defined_methods) } #: Array[Hash[Symbol, untyped]]
      methods = methods.select { (_1.fetch(:visibility).to_s == "public" || (_1.fetch(:visibility).to_s == "private" && _1.fetch(:singleton))) && !_1.fetch(:parameters).empty? }
      rows = methods.map { |method| [method.fetch(:name).to_s, method.fetch(:parameters).map { |kind, name| [kind.to_s, name&.to_s] }] } #: Array[[String, Array[[String, String?]]]]
      rows.uniq
    end

    # The first place in the files of the libraries that may run each of the
    # methods with what it passes (LibraryNames), nil where none does.
    # @rbs methods: Array[[String, Array[[String, String?]]]]
    # What one method gets does not hang on the others, so each answer is kept
    # by the method, under all the texts in their order, and a boot after a
    # change of the app reads them for the methods that are new.
    # @rbs files: Array[String]
    # @rbs cache: LibraryCache
    #: (Array[[String, Array[[String, String?]]]], Array[String], LibraryCache) -> Array[Hash[Symbol, untyped]]
    def self.library_runs(methods, files, cache)
      require_relative "library_names"
      require_relative "booted/side_by_side"
      key = LibraryCache.key(File.join(__dir__.to_s, "library_names.rb"))
      LibraryCache.add(key, File.binread(File.join(__dir__.to_s, "closed_world.rb")))
      files.each do |file|
        LibraryCache.add(key, File.extname(file))
        LibraryCache.add(key, File.binread(file))
      end
      known = (cache.read("library_runs", key.hexdigest) || []).to_h #: Hash[[String, Array[[String, String?]]], [Integer, Integer]?]
      left = methods.reject { known.key?(_1) }.group_by(&:first).transform_values { |rows| rows.map(&:last) }
      unless left.empty?
        parts = SideBySide.read(files.each_with_index.to_a) do |part|
          asked = left.dup
          first = {} #: Hash[[String, Array[[String, String?]]], [Integer, Integer]]
          part.each do |file, index|
            LibraryNames.in(Inputs.text(file), File.extname(file), asked).each do |(name, parameters), line|
              first[[name, parameters]] = [index, line]
              asked[name] = asked.fetch(name) - [parameters]
              asked.delete(name) if asked.fetch(name).empty?
            end
            break if asked.empty?
          end
          first
        end
        parts.each { |first| known.merge!(first) { |_, one, other| [one, other].compact.min_by(&:first) } }
        cache.write("library_runs", key.hexdigest, methods.map { [_1, known[_1]] })
      end
      gems = Gem.loaded_specs.values.filter_map { |spec| (dir = real(spec.full_gem_path)) && ["#{dir}/", spec.name] }.sort_by { -_1.first.to_s.size } #: Array[[String, String]]
      gems += RbConfig::CONFIG.values_at("rubylibdir", "vendorlibdir", "sitelibdir").filter_map { real(_1.to_s) }.map { ["#{_1}/", "ruby"] }
      methods.sort_by(&:to_json).map do |name, parameters|
        index, line = known[[name, parameters]]
        file = files.fetch(index) if index
        home = gems.find { file.start_with?(_1.first) } || ["#{File.dirname(file)}/", "a library"] if file #: [String, String]?
        { name:, parameters: parameters.map(&:compact), place: ("#{home.last} #{file.delete_prefix(home.first)}#{":#{line}" if line.to_i.positive?}" if file && home) }
      end
    end

    # The files of the bundle and of Ruby that are not Ruby files and may
    # call a method: a template, a task, and a compiled library.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.other_library_files(root)
      own = own_folders
      library_folders(root).flat_map { |dir| Dir.glob("**/*.{erb,haml,slim,jbuilder,builder,ruby,rake,ru,so,bundle,dylib}", base: dir).map { "#{dir}/#{_1}" } }.uniq.reject { _1.start_with?(*own) || !File.file?(_1) }
    end

    # The classes that the process holds, each with the ones above it.
    #: () -> Hash[String, Array[String]]
    def self.superclasses
      found = {} #: Hash[String, Array[String]]
      ObjectSpace.each_object(Class) do |klass|
        next if klass.singleton_class? || (name = Namespaces::MODULE_NAME.bind_call(klass)).nil?

        found[name] = Module.instance_method(:ancestors).bind_call(klass).grep(Class).filter_map { Namespaces::MODULE_NAME.bind_call(_1) } - [name]
      end
      found
    end

    # The Ruby files that are neither the app's nor of the bundle: each that
    # the boot loaded or that the app requires, given as required, and each
    # that such a file requires by a path it writes, loaded or not.
    # @rbs root: String
    # @rbs required: Array[String]
    # @rbs bundled: Hash[String, bool]
    #: (String, Array[String], Hash[String, bool]) -> Array[String]
    def self.outside(root, required, bundled)
      require_relative "library_calls"
      queue = [*$LOADED_FEATURES.select { _1.end_with?(".rb") }, *required.map { File.expand_path(_1, root) }].filter_map { real(_1) }
      own = own_folders
      read = Set.new #: Set[String]
      while (file = queue.shift)
        next if bundled.key?(file) || file.start_with?(*own) || !read.add?(file)

        LibraryCalls.requires(Inputs.text(file)).each { |kind, path| queue.concat(required_files(kind, path, file, root)) }
      end
      read.reject { _1.start_with?("#{root}/") }
    end

    # The patterns of the files of the libraries that no lock pins: an
    # edit changes one with no version changed.
    # @rbs root: String
    # @rbs required: Array[String]
    # @rbs outside: Array[String]
    #: (String, Array[String], Array[String]) -> Array[String]
    def self.unpinned(root, required, outside)
      pinned = [*Gem.path, (Bundler.bundle_path.to_s if defined?(Bundler)), *RbConfig::CONFIG.values_at("rubylibdir", "vendorlibdir", "sitelibdir")].compact.filter_map { real(_1) }
      within = ->(path, folders) { folders.any? { |folder| "#{path}/".start_with?("#{folder}/") } } #: ^(String, Array[String]) -> bool
      spelled = ->(path) { path.gsub(/[\[\]{}*?\\]/) { "\\#{_1}" } } #: ^(String) -> String
      from = Pathname(root)
      name = ->(path) { spelled.(Pathname(path).relative_path_from(from).to_s.sub(%r{\A(?!\.\./)}, "./")) } #: ^(String) -> String
      loose = library_folders(root).reject { within.(_1, pinned) || "#{_1}/".start_with?(*own_folders) }
      required.map(&spelled) | loose.map { "#{name.(_1)}/**/*.rb" } | outside.reject { within.(_1, pinned) }.map(&name)
    end

    # The folders of sigfactory itself, which runs beside the app.
    #: () -> Array[String]
    def self.own_folders = [File.realpath("../..", __dir__ || "."), real(Gem.loaded_specs["sigfactory"]&.full_gem_path.to_s)].compact.map { "#{_1}/" }

    # The folders of the bundle's gems and of Ruby, the inner ones first. A
    # checkout of several gems is a gem's folder too.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.library_folders(root)
      gems = Gem.loaded_specs.values.reject { _1.name == "sigfactory" }.filter_map { real(_1.full_gem_path) } - [root]
      paths = [*RbConfig::CONFIG.values_at("rubylibdir", "vendorlibdir", "sitelibdir").compact, *$LOAD_PATH.map(&:to_s)].filter_map { real(_1) }
      (gems | paths.reject { |path| "#{path}/".start_with?("#{root}/") || path == "/" }).sort_by { -_1.size }
    end

    # Each Ruby file of the bundle and of Ruby, with whether a process that
    # runs the app may load it: a gem's own tests run in none. sigfactory
    # runs beside the app, whichever copy of it the bundle holds.
    # @rbs root: String
    #: (String) -> Hash[String, bool]
    def self.bundled(root)
      # The inner folder says what a file is.
      own = own_folders
      found = {} #: Hash[String, bool]
      library_folders(root).each do |dir|
        Dir.glob("**/*.rb", base: dir) do |path|
          found["#{dir}/#{path}"] = !path.match?(%r{\A(?:test|spec|features)/}) unless found.key?("#{dir}/#{path}")
        end
      end
      found.reject { |file, _| file.start_with?(*own) }
    end

    # The files that a require of a written path may run, among the ones
    # that are there.
    # @rbs kind: Symbol
    # @rbs path: String
    # @rbs file: String
    # @rbs root: String
    #: (Symbol, String, String, String) -> Array[String]
    def self.required_files(kind, path, file, root)
      from = kind == :require_relative ? [File.dirname(file)] : [root, *$LOAD_PATH.map(&:to_s)]
      from.flat_map { |dir| [path, "#{path}.rb"].map { File.expand_path(_1, dir) } }.uniq.select { File.file?(_1) && !_1.end_with?(".so") }.filter_map { real(_1) }
    end

    # Each method that a Proc, or an object of a class below it, answers and
    # that Ruby code wrote, a refinement's included, with its place. The
    # methods are asked and not the texts, since a text may open Proc under
    # any name, or from a string.
    #: () -> Array[[String, String, Integer]]
    def self.proc_methods
      owners = ObjectSpace.each_object(Proc.singleton_class).flat_map { Module.instance_method(:ancestors).bind_call(_1) }.uniq
      owners += ObjectSpace.each_object(Refinement).select { owners.include?(_1.target) }
      methods = owners.flat_map do |owner|
        names = %i[instance_methods private_instance_methods].flat_map { Module.instance_method(_1).bind_call(owner, false) }
        names.filter_map do |name|
          file, line = Module.instance_method(:instance_method).bind_call(owner, name).source_location
          next unless file && line && !file.start_with?("<internal:")

          place = [name.to_s, file, line] #: [String, String, Integer]
          place
        end
      end
      methods.uniq.sort
    end

    # Each module with no name that extends ActiveSupport::Concern and has
    # an included block in one of the app's files, with the classes that
    # include any module made with that block. Concern runs the block once
    # on each class that includes the module itself, so a subclass, which
    # only inherits what the block did, is no host. A module that includes it runs the block too, and a
    # class with no name cannot be written, so either leaves the hosts
    # unsettled. Reflect sees them only after the eager load.
    # @rbs root: String
    # @rbs inputs: Inputs
    #: (String, Inputs) -> Array[Hash[Symbol, untyped]]
    def self.anonymous_concerns(root, inputs)
      # By identity: a module of the app or a gem can define its own hash.
      concerns = {} #: Hash[Module, [String, Integer]]
      concerns.compare_by_identity
      Reflect.modules.each do |mod|
        next if Namespaces::MODULE_NAME.bind_call(mod) || !Reflect.ask(mod, :singleton_class).include?(ActiveSupport::Concern)

        block = mod.instance_variable_get(:@_included_block)
        file, line = block.source_location if block.is_a?(Proc)
        next unless file && line && File.file?(file)

        path = File.realpath(file).delete_prefix("#{root}/")
        concerns[mod] = [path, line] if inputs.files.key?(path)
      end
      return [] if concerns.empty?

      hosts = concerns.keys.to_h { [_1, []] }.compare_by_identity #: Hash[Module, Array[Module]]
      Reflect.modules.each do |mod|
        # Extending a module runs no included block.
        next if concerns.key?(mod) || ask(mod, :singleton_class?)

        inherited = ancestors_of((ask(mod, :superclass) if Class === mod)) #: Array[Module]
        ancestors_of(mod).each do |concern|
          hosts.fetch(concern) << mod if concerns.key?(concern) && inherited.none? { Reflect.same?(_1, concern) }
        end
      end
      # Each call of a method that makes the module makes another one with
      # the same block, so the hosts are those of all of them.
      concerns.keys.group_by { concerns.fetch(_1) }.map do |(path, line), mods|
        found = mods.flat_map { hosts.fetch(_1) }
        names = found.map { Namespaces::MODULE_NAME.bind_call(_1) }
        settled = found.all?(Class) && names.all?
        { path: path, line: line, hosts: settled ? names.uniq.sort : nil }
      end.sort_by { [_1[:path], _1[:line]] }
    end

    # A macro can install the same block on unrelated classes. Only the
    # methods Ruby still holds at the block's own line count, including
    # private ones. A second owner, even an anonymous one, rules it out.
    # @rbs root: String
    # @rbs inputs: Inputs
    #: (String, Inputs) -> Hash[String, String]
    def self.installations(root, inputs)
      names = Set.new #: Set[Symbol]
      sites = Set.new #: Set[String]
      inputs.files.each_key do |path|
        next unless path.end_with?(".rb") && inputs.autoloaded?(path)

        File.foreach(File.join(root, path), mode: "rb").with_index(1) do |line, number|
          name = line[/\A[ \t]*define_method[ \t]+:([a-zA-Z_]\w*[!?=]?)[ \t]+do\b/, 1] or next
          names << name.to_sym
          sites << "#{path}:#{number}:#{name}"
        end
      end
      return {} if names.empty?

      found = {} #: Hash[String, Array[Module]]
      Reflect.modules.each do |mod|
        methods = Module.instance_method(:instance_methods).bind_call(mod, false)
        methods.concat(Module.instance_method(:private_instance_methods).bind_call(mod, false))
        methods.each do |name|
          next unless names.include?(name)

          method = Module.instance_method(:instance_method).bind_call(mod, name)
          method = method.super_method while method && !Reflect.same?(method.owner, mod)
          next unless method

          at = place(method.source_location, root) or next
          next unless inputs.files.key?(at.fetch(:path))

          key = "#{at.fetch(:path)}:#{at.fetch(:line)}:#{name}"
          (found[key] ||= []) << mod if sites.include?(key)
        end
      end
      result = {} #: Hash[String, String]
      found.keys.sort.each do |key|
        owners = found.fetch(key)
        owner = owners.first
        next unless owners.one? && Class === owner && public_constant?(owner)
        next unless Reflect.same?(Module.instance_method(:instance_method).bind_call(owner.singleton_class, :define_method).owner, Module)

        name = Namespaces::MODULE_NAME.bind_call(owner)
        result[key] = name if name
      end
      result
    end

    # The line that opens a heredoc for a class to run as code, with the word
    # that closes it.
    EVALUATED = /\b(?:class_eval|module_eval)\b.*<<[~-]?(["'`]?)(\w+)\1/ #: Regexp

    # For each such string of the files that the app loads, by the line it
    # opens on, the classes that hold a method made on its lines. The place
    # of a method is the one the string is given (`__FILE__, __LINE__ + 1`),
    # or "(eval at file:line)". A string is left out where nothing it made is
    # left, or where a class with no name holds a method of it.
    # @rbs root: String
    # @rbs inputs: Inputs
    #: (String, Inputs) -> Hash[String, Array[String]]
    def self.evaluations(root, inputs)
      strings = {} #: Hash[String, Hash[Integer, Integer]]
      inputs.files.each_key do |path|
        next unless path.end_with?(".rb") && inputs.autoloaded?(path)

        lines = File.binread(File.join(root, path)).lines
        lines.each_with_index do |line, at|
          word = line[EVALUATED, 2] or next
          size = lines.drop(at + 1).index { _1.strip == word } or next
          size.succ.times { |each| (strings[path] ||= {})[at + 2 + each] = at + 1 }
        end
      end
      return {} if strings.empty?

      found = {} #: Hash[String, Array[String?]]
      Reflect.modules.each do |mod|
        methods = Module.instance_method(:instance_methods).bind_call(mod, false) + Module.instance_method(:private_instance_methods).bind_call(mod, false)
        methods.each do |name|
          method = Module.instance_method(:instance_method).bind_call(mod, name)
          file, line = method.source_location
          next unless file && line

          # Without a place of its own, the string's first line is 1.
          file, opened = $1, $2.to_i if file.match(/\A\(eval at (.+):(\d+)\)\z/)
          at = place([file, opened || line], root) or next
          opens = strings[at.fetch(:path)] or next
          opened ||= opens[line]
          next unless opened && opens.value?(opened)

          (found["#{at.fetch(:path)}:#{opened}"] ||= []) << holder(method.owner)
        end
      end
      found.reject { |_, owners| owners.include?(nil) }.transform_values { |owners| owners.compact.uniq.sort }.sort.to_h
    end

    # The class or module, with a dot after the name of the one whose own
    # object the methods are on, or nil where it has no name.
    # @rbs mod: Module
    #: (Module) -> String?
    def self.holder(mod)
      return Namespaces::MODULE_NAME.bind_call(mod) unless mod.singleton_class?

      object = (_ = mod).attached_object #: untyped
      name = Namespaces::MODULE_NAME.bind_call(object) if Module === object
      "#{name}." if name
    end

    # The options the app sets on Rails.application.config that no class
    # defines, such as `config.app_version = ...`: Rails keeps them in one
    # table and answers each by method_missing.
    #: () -> Array[String]
    def self.config_options
      Rails::Railtie::Configuration.class_variable_get(:@@options).keys.map(&:to_s).sort
    rescue StandardError
      []
    end

    # @rbs self.@stopped: Array[String]?

    # The files that raised as their constant was asked for, by real path.
    #: () -> Array[String]
    def self.stopped = (@stopped ||= [])

    # Whether the constant of a file or a folder that the autoloaders know
    # is there. eager_load loaded all that production loads, so one that
    # raises is under a directory that is only an autoload path, such as
    # `lib` with a script of a deploy tool in it. No process loads the file
    # until its constant is asked for, so it is left out, with a line that
    # says so, and read as source.
    # @rbs path: String
    # @rbs cpath: String
    #: (String, String) -> bool
    def self.loads?(path, cpath)
      Object.const_get(cpath)
      true
    rescue StandardError, ScriptError => e
      file = real(path) if File.file?(path)
      if file && !stopped.include?(file)
        stopped << file
        warn "sigfactory: #{file.delete_prefix("#{File.realpath(Rails.root.to_s)}/")} raises when it is loaded, so it is read as text: #{e.class}: #{e.message.lines.first&.strip}"
      end
      false
    end

    # The files under the autoloaded directories that the autoloaders
    # ignore, such as lib/ext with `autoload_lib(ignore: ...)`, and those
    # that raise. The app requires them itself, if at all, so sigfactory
    # reads them as source.
    # @rbs root: String
    # @rbs inputs: Inputs
    #: (String, Inputs) -> Array[String]
    def self.unloaded(root, inputs)
      expected = Rails.autoloaders.flat_map { _1.all_expected_cpaths.keys }.filter_map { real(_1) }.to_set - stopped
      inputs.files.keys.select do |path|
        path.end_with?(".rb") && inputs.autoloaded?(path) && !expected.include?(File.join(root, path))
      end
    end

    # A library may supply a working action without supplying its RBS.
    # Keep a missing action visible even on a controller from a library.
    # @rbs root: String
    # @rbs owner: String
    # @rbs action: String
    #: (String, String, String) -> bool
    def self.external_action?(root, owner, action)
      name = owner #: untyped
      klass = name.safe_constantize #: untyped
      return false unless defined?(AbstractController::Base) && klass.is_a?(Class) && klass < AbstractController::Base
      return false if own?(klass, root) || !klass.action_methods.include?(action)

      file, = Reflect.ask(klass, :instance_method, action).source_location
      !!file && !place([file, 1], root)
    end

    # What of a controller stands between a route and Rails' own answer to it,
    # where the app writes the method itself.
    ANSWERING = %i[initialize dispatch process _find_action_name method_for_action _prefixes lookup_context details_for_lookup].freeze #: Array[Symbol]
    MAKING = %i[new dispatch].freeze #: Array[Symbol]

    # Whether a file of the app defines one of the methods anywhere among the
    # ancestors of the class.
    # @rbs klass: Class
    # @rbs names: Array[Symbol]
    # @rbs root: String
    #: (Class, Array[Symbol], String) -> bool
    def self.writes?(klass, names, root)
      Reflect.ask(klass, :ancestors).any? do |above|
        names.any? do |name|
          next unless Reflect.ask(above, :method_defined?, name, false) || Reflect.ask(above, :private_method_defined?, name, false)

          place(Reflect.ask(above, :instance_method, name).source_location, root)
        end
      end
    end

    # What Rails itself runs for an action. An action may be a template alone,
    # so a missing method is no fault by itself. The asked object never ran
    # initialize, so the app's set-up does not run here, and nil says that it
    # may matter: the app writes a method on the way, also one that another
    # body calls with super, or the controller has a folder of templates that
    # is no gem's and that the inputs do not watch, so the answer could change
    # with no new read. The inputs do not look behind a link, and Action View
    # does, so a folder that is a link or holds one counts as unwatched.
    # The caller keeps `linked` for one reading of the routes, since listing a
    # folder of templates again for each route costs routes times templates.
    # It is no cache of the module: a later reading has to look again.
    # @rbs root: String
    # @rbs owner: String
    # @rbs action: String
    # @rbs linked: Hash[String, bool]
    #: (String, String, String, Hash[String, bool]) -> String?
    def self.route_answer(root, owner, action, linked)
      name = owner #: untyped
      klass = name.safe_constantize #: untyped
      return unless defined?(ActionController::Metal) && klass.is_a?(Class) && klass < ActionController::Metal
      return if writes?(klass, ANSWERING, root) || writes?(klass.singleton_class, MAKING, root)

      watched = view_roots(root).map { File.join(root, _1) }
      gems = gem_roots
      asked = klass #: untyped
      folders = asked.respond_to?(:view_paths) ? asked.view_paths.map(&:to_s) : [] #: Array[String]
      return unless folders.all? do |folder|
        real = real(folder) || folder
        gems.any? { real.start_with?("#{_1}/") } || (watched.include?(folder) && !linked.fetch(folder) { linked[folder] = holds_link?(folder) })
      end

      case klass.allocate.send(:method_for_action, action)
      when nil then "none"
      when action then "method"
      when "default_render" then "template"
      end
    rescue StandardError, ScriptError
      nil
    end

    # Whether anything below a folder is a link.
    # @rbs folder: String
    #: (String) -> bool
    def self.holds_link?(folder) = Dir.glob("**/*", base: folder).any? { File.symlink?(File.join(folder, _1)) }

    # Read the routes Rails expanded, never a request. A mount can have
    # several paths, so stop only a cycle in the current chain.
    # @rbs root: String
    # @rbs routes: untyped
    # @rbs parents: Array[untyped]
    # @rbs linked: Hash[String, bool]
    #: (String, ?untyped, ?Array[untyped], ?Hash[String, bool]) -> Array[Hash[Symbol, untyped]]
    def self.routes(root, routes = Rails.application.routes, parents = [], linked = {})
      return [] if parents.include?(routes)

      found = [] #: Array[Hash[Symbol, untyped]]
      routes.routes.each do |route|
        endpoint = route.app
        app = endpoint.is_a?(ActionDispatch::Routing::Mapper::Constraints) ? endpoint.app : endpoint
        if (app.is_a?(Class) && app < Rails::Engine) || app.is_a?(Rails::Engine)
          found.concat(self.routes(root, app.routes, parents + [routes], linked))
          next
        end
        next if app.is_a?(ActionDispatch::Routing::Redirect)
        next if defined?(ActionCable::Server::Base) && app.is_a?(ActionCable::Server::Base)
        next if !route.dispatcher? && library_endpoint?(app, root)

        file, _, number = route.source_location.to_s.rpartition(":")
        location = place([File.expand_path(file, root), number.to_i], root) if number.to_i.positive? && !file.empty?
        controller = route.defaults[:controller] if route.dispatcher? && !route.parts.include?(:controller)
        owner = controller ? "::#{controller.to_s.underscore.camelize}Controller" : "*"
        action = route.defaults[:action].to_s
        reason = if !route.dispatcher?
                   "a Rack endpoint chooses the destination"
                 elsif owner == "*"
                   "the controller is not fixed"
                 elsif route.parts.include?(:action) || action.empty?
                   "the action is not fixed"
                 elsif !location
                   "the route has no source location in the app"
                 elsif !owner.match?(/\A(?:::[A-Z]\w*)+\z/) || !action.match?(/\A[a-zA-Z_]\w*[!?]?\z/)
                   "the destination has no direct Ruby call"
                 elsif external_action?(root, owner, action)
                   "a library supplies the controller and action"
                 end
        lines = location ? File.foreach(File.join(root, location.fetch(:path))).count : 0
        found << { path: location&.fetch(:path), line: location&.fetch(:line), lines:, controller: owner, action:, reason:, answer: (route_answer(root, owner, action, linked) unless reason) }
      end
      found
    end

    # Whether a library defines the code a Rack endpoint runs, as
    # `mount Sidekiq::Web` gives: nothing hands that code the app's action
    # names, so it reaches no action of the app, and the route needs no
    # reason that holds every controller's names fixed. A Proc or a call
    # the app defines can reach any action, and so can one whose code has
    # no source location, so those keep the reason.
    # @rbs app: untyped
    # @rbs root: String
    #: (untyped, String) -> bool
    def self.library_endpoint?(app, root)
      code = app.is_a?(Proc) ? app : app.method(:call)
      file, = code.source_location
      !file.nil? && place([file, 1], root).nil?
    rescue NameError
      false
    end

    # The _path and _url helpers of the app's routes: one of each for every
    # named route, and the ones `direct` defines. Rails loads the routes on
    # first use, so they are loaded here first.
    #: () -> Array[String]
    def self.route_helpers
      app = Rails.application
      # Rails can draw the routes before the runner starts, with source
      # locations off outside development. Redraw only in that case.
      mapper = ActionDispatch::Routing::Mapper
      if mapper.route_source_locations
        app.reload_routes_unless_loaded if app.respond_to?(:reload_routes_unless_loaded)
      else
        mapper.route_source_locations = true
        app.reload_routes!
      end
      app.routes.named_routes.helper_names.map(&:to_s).uniq.sort
    end

    # The route helpers whose method Rails makes from a named route. One of
    # `direct` runs the app's own block on its arguments, so nothing is
    # known of what it asks of them. Both are blocks of Rails' own file, and
    # Rails says which is which nowhere in public, so each is told by the
    # def its block is written in, for the helper Ruby runs now.
    # @rbs names: Array[String]
    #: (Array[String]) -> Array[String]
    def self.named_route_helpers(names)
      named = Rails.application.routes.named_routes
      # Rails before the routes are drawn answers with a class below its own.
      own = named.method(:define_url_helper).owner
      defs = [*own.instance_methods(false), *own.private_instance_methods(false)].to_h { |name| [name, own.instance_method(name).source_location] }
      file, = defs[:define_url_helper]
      return [] if file.nil?

      lines = defs.filter_map { |name, place| [place.fetch(1), name] if place&.first == file }.sort_by(&:first)
      names.select do |name|
        [named.path_helpers_module, named.url_helpers_module].select { _1.method_defined?(name) }.then do |holders|
          !holders.empty? && holders.all? do |holder|
            path, line = holder.instance_method(name).source_location
            path == file && lines.reverse_each.find { |first, _| first <= line }&.last == :define_url_helper
          end
        end
      end
    end

    # The names of route helpers that a method of the process has besides
    # the ones a set of routes makes, each with the modules that hold it:
    # "" for one that a controller, a test, or any object has now. A class
    # that is above or below neither a controller nor a test never answers
    # for one, and neither does an object's own class. A module can be mixed
    # in later, so its name is kept for the texts to be asked.
    # @rbs names: Array[String]
    #: (Array[String]) -> Hash[String, Array[String]]
    def self.route_overrides(names)
      made = {} #: Hash[untyped, bool]
      made.compare_by_identity
      ObjectSpace.each_object(ActionDispatch::Routing::RouteSet) do |set|
        made[set.named_routes.path_helpers_module] = true
        made[set.named_routes.url_helpers_module] = true
      end
      wanted = names.map(&:to_sym)
      bases = [ActionController::Metal, ActiveSupport::TestCase]
      every = modules
      answering = {} #: Hash[untyped, bool]
      answering.compare_by_identity
      [*bases, *every.select { |mod| Class === mod && bases.any? { ask(mod, :<=, _1) } }].each { |klass| ancestors_of(klass).each { answering[_1] = true } }
      found = {} #: Hash[String, Array[String]]
      every.each do |mod|
        next if made.key?(mod) || (Class === mod && !answering.key?(mod))

        own = wanted & (ask(mod, :instance_methods, false) + ask(mod, :private_instance_methods, false))
        own.each { (found[_1.to_s] ||= []) << (answering.key?(mod) ? "" : Namespaces::MODULE_NAME.bind_call(mod).to_s) }
      end
      found.sort.to_h { |name, held| [name, held.uniq.sort] }
    end

    # Loads every class the app's autoloaders know, or, where one of the
    # gems' classes cannot load, the app's own.
    # @rbs root: String
    # @rbs roots: Array[String]
    #: (String, Array[String]) -> void
    def self.eager_load(root, roots)
      Rails.application.eager_load!
    rescue StandardError, ScriptError => e
      # A gem's class can need what only another environment configures,
      # such as a database the development environment does not name, and
      # Rails stops at the first such class. The app's own classes are what
      # sigfactory reads, so it loads those and leaves the rest to load when
      # asked for.
      warn "sigfactory: loading every class stopped at #{e.class}: #{e.message.lines.first&.strip}; sigfactory loads the app's own directories"
      dirs = roots.map { File.join(root, _1) }
      begin
        Rails.autoloaders.each do |loader|
          loader.dirs.filter_map { real(_1) }.select { dirs.include?(_1) }.each { loader.eager_load_dir(_1) }
        end
      rescue StandardError, ScriptError => again
        # Left to Ruby, the error prints with the first one as its cause,
        # whole backtrace and all, and where the app's own class stopped
        # both loads, the same error shows twice. The line above named the
        # first, so this one prints alone, as Ruby prints an error.
        backtrace = again.backtrace || []
        warn "#{backtrace.first}: #{again.message} (#{again.class})", *backtrace.drop(1).map { "\tfrom #{_1}" }
        exit 1
      end
    end

    # The files of the app that the boot required and no pattern covers,
    # such as a file under lib/ that an initializer requires: a change to
    # one can change what the boot defines. A file of a gem is not the
    # app's, even when the bundle sits under the root.
    # @rbs root: String
    # @rbs patterns: Array[String]
    #: (String, Array[String]) -> Array[String]
    def self.required(root, patterns)
      gems = gem_roots
      $LOADED_FEATURES.filter_map do |feature|
        path = real(feature)
        next unless path&.start_with?("#{root}/") && gems.none? { path.start_with?("#{_1}/") }

        relative = path.delete_prefix("#{root}/")
        next if relative.start_with?("vendor/") || patterns.any? { File.fnmatch?(_1, relative, File::FNM_PATHNAME | File::FNM_EXTGLOB) }

        relative
      end.uniq.sort
    end

    # The directories, relative to the root, that the app's autoloaders load
    # the app's own code from: those inside the root, except vendor/ and the
    # directories gems are installed in, so a vendored or bundled gem's app/
    # is not the app's. Tests, initializers, and files the app requires by
    # hand are not autoloaded, so they are not the app's own code here.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.autoload_roots(root)
      gems = gem_roots
      dirs = Rails.autoloaders.flat_map(&:dirs).filter_map { real(_1) } #: Array[String]
      dirs.filter_map do |dir|
        next unless dir.start_with?("#{root}/")
        next if gems.any? { dir == _1 || dir.start_with?("#{_1}/") }

        relative = dir.delete_prefix("#{root}/")
        relative unless relative == "vendor" || relative.start_with?("vendor/")
      end.uniq.sort
    end

    # Which of the standard libraries asked about the app can call: one
    # with a file among Ruby's own that the app has loaded, as tmpdir is
    # once anything requires it, and one that is a gem of the bundle, as
    # bigdecimal is, whether or not anything has required it yet. Reflect
    # cannot say which libraries have signatures, so it answers about the
    # names it is given: a feature's name is every folder above its file
    # and the file, joined as RBS joins them, so net/http/header.rb is
    # asked as net, net-http, and net-http-header.
    # @rbs request: Hash[String, untyped]?
    #: (Hash[String, untyped]?) -> Hash[Symbol, untyped]?
    def self.libraries(request)
      return nil unless request

      roots = RbConfig::CONFIG.values_at("rubylibdir", "rubyarchdir").compact.filter_map { real(_1) }.map { "#{_1}/" }
      features = $LOADED_FEATURES.flat_map do |feature|
        file = real(feature) or next []
        # The folder of compiled files is inside the library's.
        root = roots.select { file.start_with?(_1) }.max_by(&:size) or next []
        parts = file.delete_prefix(root).sub(/\.[^.\/]+\z/, "").split("/")
        names = (1..parts.size).map { parts.take(_1).join("-") }
        # RBS names the library of English.rb in small letters.
        names.include?("English") ? [*names, "english"] : names
      end
      loaded = features.to_set.merge(Gem.loaded_specs.keys)
      asked = request.fetch("asked") #: Array[String]
      read = request.fetch("read").to_set #: Set[String]
      # Of the ones read, only those the app can call: a library a
      # collection locks and the app never loads changes nothing here.
      can = asked.select { loaded.include?(_1) }
      { asked: asked, loaded: can, read: can.select { read.include?(_1) } }
    end

    # @rbs!
    #   self.@resolved: Hash[String, String]?

    # The real path of a file, nil where there is none. A path that
    # resolves is kept for the rest of the process: the methods of every
    # model and gem name the same few files, and asking the file system
    # again for each took a tenth of a boot's reading.
    # @rbs path: String
    #: (String) -> String?
    def self.real(path)
      resolved = (@resolved ||= {}) #: Hash[String, String]
      resolved[path] ||= File.realpath(path)
    rescue SystemCallError
      nil
    end

    # A class the app defines in its own files: under app/models, or
    # elsewhere under the root, such as a model in lib/ that extends a
    # library's namespace. vendor/ holds gems, whose models are the gems'.
    # @rbs klass: untyped
    # @rbs root: String
    #: (untyped, String) -> bool
    def self.own?(klass, root)
      return false unless klass.name

      file, = Object.const_source_location(klass.name)
      return false if file.nil?

      real = File.realpath(file)
      real.start_with?("#{root}/") && !real.start_with?(File.join(root, "vendor/"))
    rescue NameError, Errno::ENOENT
      false
    end

    # Where a model is defined: under the app's root, or under the gem that
    # defines it, which names no place on this machine.
    # @rbs file: String
    # @rbs root: String
    #: (String, String) -> String
    def self.model_path(file, root)
      return file.delete_prefix("#{root}/") if file.start_with?("#{root}/")

      spec = Gem.loaded_specs.each_value.find { file.start_with?("#{File.realpath(_1.full_gem_path)}/") }
      spec ? "#{spec.name}/#{file.delete_prefix("#{File.realpath(spec.full_gem_path)}/")}" : File.basename(file)
    rescue Errno::ENOENT
      File.basename(file)
    end

    # Whether the class is a model of a library that sigfactory writes as
    # one: not the app's own, not abstract, and with a table. The table is
    # what the signature is read from, and a library the app does not use
    # has none here.
    # @rbs klass: untyped
    # @rbs root: String
    # @rbs declared: Set[String]
    #: (untyped, String, Set[String]) -> bool
    def self.library_model?(klass, root, declared)
      name = Namespaces::MODULE_NAME.bind_call(klass)
      return false unless name && !own?(klass, root) && !klass.abstract_class?
      # The model of a join table that has_and_belongs_to_many makes, as
      # `Order::HABTM_Coupons`, says that it is HABTM_Coupons. No library
      # has it, and code reaches it through the association alone.
      return false unless klass.name == name
      # A library's signature that gives the model its relation types it as
      # a model. The app's own may give only some of its methods.
      return false if declared.include?("#{name}::ActiveRecord_Relation")

      klass.table_exists?
    rescue StandardError
      false
    end

    # A class may keep an old name after another class takes its constant.
    # Check the name used in the model facts without triggering an autoload.
    #: (String, Module) -> bool
    def self.names_model?(name, model)
      current = Object #: untyped
      name.delete_prefix("::").split("::", -1).each do |part|
        return false unless Module === current && Reflect.ask(current, :const_defined?, part, false)
        return false if Reflect.ask(current, :autoload?, part, false)

        current = Reflect.ask(current, :const_get, part, false)
      end
      Reflect.same?(current, model)
    rescue NameError
      false
    end

    # The nearest ancestor the signatures can name: ActiveRecord::Base, a
    # class of the app's own, or one a signature declares.
    # @rbs klass: untyped
    # @rbs own: Array[untyped]
    #: (untyped, Array[untyped]) -> String
    def self.superclass_of(klass, own)
      parent = Reflect.ask(klass, :superclass)
      # Both == and Array#include? can stop at an unrelated model when
      # a class redefines equality.
      while parent
        if Reflect.same?(parent, ActiveRecord::Base) || own.any? { Reflect.same?(_1, parent) }
          name = parent.name
          return name if String === name && names_model?(name, parent)
        end

        parent = Reflect.ask(parent, :superclass)
      end
      raise ArgumentError, "model has no Active Record ancestor"
    end

    # @rbs klass: untyped
    # @rbs root: String
    # @rbs own: Array[untyped]
    # @rbs models: Array[untyped]
    # @rbs dirs: Array[String]
    #: (untyped, String, Array[untyped], Array[untyped], Array[String]) -> Hash[Symbol, untyped]
    def self.model(klass, root, own, models, dirs)
      untyped = [] #: Array[Hash[Symbol, untyped]]
      keys = Array(klass.primary_key)
      if klass.primary_key.nil? || keys.size > 1
        reason = klass.primary_key.nil? ? "the table has no primary key" : "a composite primary key"
        untyped << { subject: "primary key", reason: reason, fix: nil }
      end
      columns = klass.columns.map(&:name)
      # An attribute with no column holds nil until something sets it.
      virtual = (klass.attribute_types.keys - columns).map { Virtual.new(name: _1, null: true) }
      file, = Object.const_source_location(klass.name)
      raise ArgumentError, "#{klass.name} has no source file" unless file

      named = klass.attribute_names + klass.attribute_aliases.keys
      made = klass.attribute_method_patterns.flat_map { |pattern| named.map { pattern.method_name(_1).to_s } }.tally
      enums = enums(klass, untyped)
      unshown, shown = unshown_scopes(klass, scopes(klass, enums), root, dirs)
      unshown.each { untyped << { subject: "scope #{_1}", reason: _2, fix: nil } }
      untyped.concat(grouping(klass, models, root, shown))
      relation_methods = delegated(klass, dirs, ActiveRecord::Relation)
      proxy_methods = delegated(klass, dirs, ActiveRecord::Associations::CollectionProxy)
      {
        name: klass.name,
        superclass: superclass_of(klass, own),
        table: klass.table_name,
        primary_key: keys.size == 1 ? keys.first : klass.primary_key,
        path: model_path(File.realpath(file), root),
        attributes: klass.columns.map { attribute(klass, _1, keys, untyped, made) },
        virtual_attributes: virtual.map { attribute(klass, _1, keys, untyped, made) },
        aliases: klass.attribute_aliases.sort.to_h,
        associations: associations(klass, models, untyped),
        enums: enums,
        scopes: scopes(klass, enums),
        scope_extensions: scope_extensions(klass),
        relation_methods: relation_methods,
        proxy_methods: proxy_methods,
        class_method_owners: class_method_owners(klass, (relation_methods + proxy_methods).map { _1.fetch(:name) }),
        generated_methods: model_generated(klass, dirs),
        accessors: accessors(klass, untyped),
        unsaved: { callbacks: callbacks(klass, root), defined: defined(klass, root), copiers: copiers(klass) },
        untyped: untyped,
        supers: supers(klass, root),
        replaced: replaced(klass, dirs, enums),
        takers: takers(klass),
        queries: replaced_queries(klass)
      }
    end

    # The methods Rails makes for an association, by its name, whose types
    # the signatures give.
    ASSOCIATION_METHODS = %w[%s %s= reload_%s reset_%s build_%s create_%s create_%s! %s_changed? %s_previously_changed?].freeze #: Array[String]
    # The methods that hand on the attributes a caller gives a record, up to
    # their writers, on the record and on its class.
    TAKERS = %i[initialize assign_attributes _assign_attributes _assign_attribute].freeze #: Array[Symbol]
    CLASS_TAKERS = %i[new create create!].freeze #: Array[Symbol]

    # The methods Rails makes for the model's columns, associations, and enums
    # that a record answers with another method: one of a module the model
    # includes or prepends, of a class above it, or that a library puts on
    # the model. Rails' type says nothing of it. A def of the app on the model
    # itself is left out, since the model's namespace has it.
    # @rbs klass: untyped
    # @rbs dirs: Array[String]
    # @rbs enums: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[String], Array[Hash[Symbol, untyped]]) -> Hash[String, String]
    def self.replaced(klass, dirs, enums)
      names = attribute_method_names(klass)
      klass.reflect_on_all_associations.each do |association|
        ASSOCIATION_METHODS.each { names << format(_1, association.name) }
        names.merge(["#{association.name.to_s.singularize}_ids", "#{association.name.to_s.singularize}_ids="])
      end
      # Check the very names the signatures will use. A model may inherit
      # the enum, or the prefix or suffix may have changed after Rails
      # defined the methods. In either case a concern can answer first.
      generated = Set.new #: Set[String]
      shared = {} #: Hash[String, String]
      enums.each do |enum|
        next unless enum[:instance_methods]

        enum_names(enum).zip(enum[:values]).each do |base, label|
          generated.merge(["#{base}?", "#{base}!"])
          shared.merge!(shared_enum_methods(klass, enum[:attribute], base, label)) if enum[:shared]
        end
      end
      held = shared.empty? ? {} : held_enum_methods(klass, enums, shared) #: Hash[String, String]
      # The generated column reader delegates to this method. A module
      # can replace it without replacing the column reader itself.
      names << "attribute_for_database" unless generated.empty?
      # An initializer can hide a predicate on a single record. Reflection
      # on the class still sees a public method, but an outside call can
      # then run the application's method_missing.
      fallback = if !generated.empty? && (Reflect.ask(klass, :private_method_defined?, :method_missing) ||
                                         Reflect.ask(klass, :method_defined?, :method_missing))
                   !records_own?(Reflect.ask(klass, :instance_method, :method_missing))
                 end
      names.merge(generated).sort.filter_map do |name|
        # Outside the model, a private, protected or undefined predicate
        # goes to method_missing even if Rails once defined it.
        if generated.include?(name) &&
           (!Reflect.ask(klass, :public_method_defined?, name) || (fallback && name.end_with?("?")))
          next [name, "method_missing"]
        end
        next unless Reflect.ask(klass, :method_defined?, name) || Reflect.ask(klass, :private_method_defined?, name)

        method = Reflect.ask(klass, :instance_method, name)
        # An alias of a different Rails method still has a Rails source
        # location, but it does not run the predicate.
        if records_own?(method)
          next unless generated.include?(name)
          own = method.original_name == method.name || shared[name] == method.original_name.to_s
          next [name, held.fetch(name)] if own && held.key?(name)
          next if own && method.source_location.first.end_with?("/active_record/enum.rb")
        elsif Reflect.same?(method.owner, klass) && !outside?(method, dirs)
          next
        end

        [name, definer(method.owner)]
      end.to_h
    end

    # The bodies of Active Record that write an enum's `?` and `!` under a
    # shared name, as someone read them: `?` gives
    # `self.<attribute>_for_database == value` and `!` gives what
    # `update!` gives. A later body calls other methods, so it is not
    # taken for this one.
    SHARED_ENUM_BODIES = {
      "ActiveRecord::Enum::EnumMethods#define_enum_methods@0" => "c68ab9d354e30367ee33d5f4f9cdb726e01efb78ee3a7a325f400422263e04df",
      "ActiveRecord::Enum::EnumMethods#define_enum_method@0" => "fc86474f0796257bf6694814651b6b837d64d849ee0a1bf04e54a91728ec07f3"
    }.freeze #: Hash[String, String]

    # The methods whose result is the result of `update!` on a record.
    SAVING = %w[update! with_transaction_returning_status save! raise_validation_error create_or_update _run_save_callbacks _run_save_callbacks! run_callbacks raise].freeze #: Array[String]

    # Whether the model's enum has the shared bodies that were read.
    # @rbs klass: untyped
    # @rbs enum: Hash[Symbol, untyped]
    #: (untyped, Hash[Symbol, untyped]) -> bool
    def self.shared_enum?(klass, enum)
      enum_names(enum).zip(enum[:values]).any? do |base, label|
        shared_enum_methods(klass, enum[:attribute], base, label).any? do |name, body|
          next false unless Reflect.ask(klass, :method_defined?, name) || Reflect.ask(klass, :private_method_defined?, name)

          method = Reflect.ask(klass, :instance_method, name) #: untyped
          method = method.super_method while method && method.original_name.to_s != body
          next false unless method && records_own?(method)

          path = real(method.source_location.first) or next false
          next false unless path.end_with?("/active_record/enum.rb")

          require_relative "bodies"
          text = Inputs.text(path)
          SHARED_ENUM_BODIES.all? { |key, digest| Bodies.digest(text, key)&.first == digest }
        end
      end
    end

    # The names under which a later Active Record keeps the body of an
    # enum's `?` and `!`, which every model with the same attribute and
    # value shares. Such a name spells the attribute, the value, and the
    # ending, so an alias of another enum method does not match it.
    # @rbs klass: untyped
    # @rbs attribute: String
    # @rbs base: String
    # @rbs label: String
    #: (untyped, String, String, String) -> Hash[String, String]
    def self.shared_enum_methods(klass, attribute, base, label)
      mapping = klass.defined_enums[attribute]
      return {} unless mapping&.key?(label)

      body = "__temp__#{"#{attribute}\0#{mapping[label].inspect}".unpack1("h*")}"
      { "#{base}?" => "#{body}?", "#{base}!" => "#{body}!" }
    end

    # What defines the first of the named methods that is not Rails' own on
    # one of the models, or nil. Active Support writes the methods that run
    # callbacks.
    # @rbs family: Array[untyped]
    # @rbs names: Array[String]
    # @rbs on_class: bool
    #: (Array[untyped], Array[String], ?on_class: bool) -> String?
    def self.other_definer(family, names, on_class: false)
      support = real(Gem.loaded_specs["activesupport"]&.full_gem_path.to_s)
      callbacks = support && File.join(support, "lib/active_support/callbacks.rb")
      family.each do |one|
        names.each do |name|
          next unless on_class || Reflect.ask(one, :method_defined?, name) || Reflect.ask(one, :private_method_defined?, name)

          method = on_class ? Reflect.ask(one, :method, name) : Reflect.ask(one, :instance_method, name) #: untyped
          while method
            file = method.source_location&.first
            # An alias of another method of Rails runs that one.
            same = method.original_name.to_s.delete_suffix("!") == name.delete_suffix("!")
            own = records_own?(method) || (file && callbacks && real(file) == callbacks) || (name == "raise" && file.nil?)
            return "#{definer(method.owner)}##{name}" unless same && own

            method = method.super_method
          end
        end
      end
      nil
    end

    # The shared enum methods whose body calls a method that is not Rails'
    # own, on the model or on a class below it, with what defines that one.
    # @rbs klass: untyped
    # @rbs enums: Array[Hash[Symbol, untyped]]
    # @rbs shared: Hash[String, String]
    #: (untyped, Array[Hash[Symbol, untyped]], Hash[String, String]) -> Hash[String, String]
    def self.held_enum_methods(klass, enums, shared)
      below = klass.descendants #: Array[untyped]
      family = [klass, *below] #: Array[untyped]
      saving = other_definer(family, SAVING) || other_definer(family, ["with_connection"], on_class: true)
      held = {} #: Hash[String, String]
      enums.each do |enum|
        next unless enum[:shared]

        attribute = enum[:attribute].to_s
        # `id_for_database` reads the primary key, whatever the column.
        reading = attribute == "id" ? "ActiveRecord::AttributeMethods::PrimaryKey" : other_definer(family, ["#{attribute}_for_database", "attribute_for_database"])
        enum_names(enum).each do |base|
          held["#{base}?"] = reading if reading && shared.key?("#{base}?")
          held["#{base}!"] = saving if saving && shared.key?("#{base}!")
        end
      end
      held
    end

    # The methods that Active Record gives a relation, an association's
    # collection, or a model's class, and that something else answers here:
    # a module that is mixed into `ActiveRecord::Relation`, say. Each query
    # runs many of the relation's methods, private ones too, and a replaced
    # `find_with_ids` changes what `find` gives. A method of the class is
    # named with `self.` in front. The app's own class methods are left out,
    # since the model's namespace has them, but for the ones that make the
    # records of every query. What a query is read from is named with its class.
    # @rbs klass: untyped
    #: (untyped) -> Hash[String, String]
    def self.replaced_queries(klass)
      look = Module.instance_method(:instance_method)
      found = {} #: Hash[String, String]
      query_names.each do |base, names|
        relation = base == ActiveRecord::Base ? klass.singleton_class : klass.relation_delegate_class(base)
        names.each do |name|
          method = look.bind_call(relation, name)
          next if records_own?(method) || method.source_location.nil?

          key = base == ActiveRecord::Base ? "self.#{name}" : name.to_s
          found[key] ||= definer(method.owner) unless key.start_with?("self.") && Reflect.same?(method.owner, relation) && !RECORD_MAKERS.include?(name)
        end
      end
      made = Reflect.ask(klass, :method, :allocate)
      found["self.allocate"] = definer(made.owner) if made.source_location
      found.merge(replaced_rows).sort.to_h
    end

    # The class methods of a model that every query's records come from: the
    # relation that each one starts from, and what makes a record of a row.
    RECORD_MAKERS = %i[relation find_by_sql _query_by_sql _load_from_sql instantiate instantiate_instance_of discriminate_class_for_record].freeze #: Array[Symbol]
    # What holds the rows that a query reads its records and values from.
    ROWS = %w[ActiveRecord::Result ActiveRecord::Result::IndexedRow ActiveModel::AttributeSet ActiveModel::AttributeSet::Builder ActiveModel::LazyAttributeSet].freeze #: Array[String]

    # @rbs self.@replaced_rows: Hash[String, String]?

    # The methods of those classes that something else answers.
    #: () -> Hash[String, String]
    def self.replaced_rows
      none = {} #: Hash[String, String]
      @replaced_rows ||= ROWS.each_with_object(none) do |path, found|
        base = Object.const_defined?(path) ? Object.const_get(path) : next #: untyped
        names = Module.instance_method(:instance_methods).bind_call(base) + Module.instance_method(:private_instance_methods).bind_call(base)
        names.each do |name|
          method = Module.instance_method(:instance_method).bind_call(base, name) #: untyped
          next if method.source_location.nil? || records_own?(method)

          below = method.super_method #: untyped
          below = below.super_method until below.nil? || records_own?(below)
          found["#{path}##{name}"] = definer(method.owner) if below
        end
      end
    end

    # @rbs self.@query_names: Hash[untyped, Array[Symbol]]?

    # The names whose first def on the class is Active Record's, or that
    # stand on one through super.
    #: () -> Hash[untyped, Array[Symbol]]
    def self.query_names
      @query_names ||= %w[ActiveRecord::Relation ActiveRecord::AssociationRelation ActiveRecord::Associations::CollectionProxy ActiveRecord::Base].to_h do |path|
        base = Object.const_get(path) #: untyped
        holder = base == ActiveRecord::Base ? base.singleton_class : base #: untyped
        names = Module.instance_method(:instance_methods).bind_call(holder) + Module.instance_method(:private_instance_methods).bind_call(holder)
        ours = names.select do |name|
          method = Module.instance_method(:instance_method).bind_call(holder, name) #: untyped
          method = method.super_method until method.nil? || records_own?(method)
          method
        end
        [base, ours]
      end
    end

    # The methods on the way of the attributes a caller gives that are not
    # Rails' and may change them (FirstSuper).
    # @rbs klass: untyped
    #: (untyped) -> Hash[String, String]
    def self.takers(klass)
      asked = TAKERS.to_h { [_1.to_s, Reflect.ask(klass, :instance_method, _1)] } #: Hash[String, untyped]
      CLASS_TAKERS.each { asked["self.#{_1}"] = Reflect.ask(klass, :method, _1) }
      asked.filter_map do |name, method|
        # Ruby's own, which has no file, ends the way: Rails may also put
        # Class#new on the model's class itself.
        method = method.super_method while method&.source_location && (records_own?(method) || first_super?(method))
        [name, definer(method.owner)] if method&.source_location
      end.to_h
    end

    # @rbs self.@record_folders: Array[String]?

    # Whether Active Record's or Active Model's own files define the method.
    # @rbs method: untyped
    #: (untyped) -> bool
    def self.records_own?(method)
      file = method.source_location&.first
      folders = (@record_folders ||= %w[activerecord activemodel].filter_map { |gem| real(Gem.loaded_specs[gem]&.full_gem_path.to_s) }) #: Array[String]
      path = file && real(file)
      !path.nil? && folders.any? { path.start_with?("#{_1}/") }
    end

    # Whether the def hands on what it was given before it does anything.
    # @rbs method: untyped
    #: (untyped) -> bool
    def self.first_super?(method)
      require_relative "booted/first_super"
      file, line = method.source_location
      path = file && real(file)
      !path.nil? && FirstSuper.first?(Inputs.text(path), method.name.to_s, line)
    end

    # What defines a method, for a reason a person reads.
    # @rbs owner: untyped
    #: (untyped) -> String
    def self.definer(owner)
      name = Namespaces::MODULE_NAME.bind_call(owner)
      return name if name

      owner.singleton_class? ? "a class method" : "a module with no name"
    end

    # The instance methods the model's own class body defines in the app
    # whose super, as the booted class looks it up, is the method Rails
    # generates for a column or an association: its owner is the model's
    # own generated module, so no module the class includes and no prepend
    # comes between. Each with the kind of that module.
    # @rbs klass: untyped
    # @rbs root: String
    #: (untyped, String) -> Hash[String, String]
    def self.supers(klass, root)
      kinds = {} #: Hash[untyped, String]
      kinds.compare_by_identity
      { GeneratedAttributeMethods: "attribute", GeneratedAssociationMethods: "association" }.each do |name, kind|
        kinds[Reflect.ask(klass, :const_get, name, false)] = kind if Reflect.ask(klass, :const_defined?, name, false)
      end
      attribute_names = klass.attribute_names.to_set
      (Reflect.ask(klass, :public_instance_methods, false) + Reflect.ask(klass, :protected_instance_methods, false)).sort.filter_map do |name|
        method = Reflect.ask(klass, :instance_method, name)
        file, = method.source_location
        next unless Reflect.same?(method.owner, klass) && file && File.expand_path(file).start_with?("#{root}/")

        above = method.super_method
        kind = kinds[above.owner] if above
        # Rails defines an attribute's reader and writer in that module on
        # first use, and a def of the class does not stop it, so where no
        # ancestor answers the name yet, super will reach Rails' own. Defining
        # them here would change what the rest of the facts read.
        kind ||= "attribute" if above.nil? && attribute_names.include?(name.to_s.delete_suffix("="))
        next unless kind

        [name.to_s, kind]
      end.to_h
    rescue StandardError, ScriptError
      # A model whose generated modules fail to build, as one with no table
      # does, gives no super of Rails' own.
      {}
    end

    # The chains whose callbacks can run while the row does not exist
    # yet, or holds other values than the record, and the kinds of each
    # that run before the row is written: every kind of validate, before
    # and after validation, before and around save, create, and update,
    # and after initialize. A record from `new` is in this state too.
    CHAINS = { validate: %i[before after around], validation: %i[before after], save: %i[before around],
               create: %i[before around], update: %i[before around], initialize: %i[after] }.freeze #: Hash[Symbol, Array[Symbol]]

    # The callbacks of CHAINS that the model holds, from its own class
    # body, its concerns, its superclasses, and gems alike: the booted
    # class is the one place that has them all. A callback that is a
    # method of the record names it; one that is a block of the app's
    # code names where it is written. Another object, such as a
    # validator, runs its own code with the record as an argument, which
    # a walk of calls on self does not follow, so it is left out, as is a
    # block outside the app's code. The `if` and `unless` conditions run
    # at the same time, so each is a callback of its own.
    # @rbs klass: untyped
    # @rbs root: String
    #: (untyped, String) -> Array[Hash[Symbol, untyped]]
    def self.callbacks(klass, root)
      CHAINS.flat_map do |chain, kinds|
        chain_of = klass.__callbacks[chain] or next []
        chain_of.flat_map do |callback|
          next [] unless kinds.include?(callback.kind)

          # Active Support keeps the conditions in these two variables and
          # gives no reader for them.
          conditions = { "if" => callback.instance_variable_get(:@if), "unless" => callback.instance_variable_get(:@unless) }
          [callback(chain, callback.kind, callback.filter, root, nil),
           *conditions.flat_map { |side, list| Array(list).map { callback(chain, callback.kind, _1, root, side) } }].compact
        end
      end.uniq
    end

    # @rbs chain: Symbol
    # @rbs kind: Symbol
    # @rbs filter: untyped
    # @rbs root: String
    # @rbs condition: String?
    #: (Symbol, Symbol, untyped, String, String?) -> Hash[Symbol, untyped]?
    def self.callback(chain, kind, filter, root, condition)
      row = { chain: chain.to_s, kind: kind.to_s } #: Hash[Symbol, untyped]
      row[:condition] = condition if condition
      case filter
      when Symbol, String then row.merge(method: filter.to_s)
      when Proc
        place = place(filter.source_location, root)
        row.merge(place) if place
      end
    end

    # The controllers and mailers the app defines, each with the actions
    # Rails runs on it, its before_action callbacks in the order the chain
    # runs them, and where each instance method is written in the app's
    # code. An abstract class runs no action, but its callbacks and
    # methods are its subclasses' too.
    # @rbs root: String
    #: (String) -> Array[Hash[Symbol, untyped]]
    def self.controllers(root)
      return [] unless defined?(AbstractController::Base)

      AbstractController::Base.descendants.select { own?(_1, root) }.sort_by(&:name).map do |klass|
        actions = klass.abstract? ? [] : klass.action_methods.to_a.sort #: Array[String]
        { name: "::#{klass.name}", actions:,
          callbacks: action_callbacks(klass, :before), arounds: action_callbacks(klass, :around) { !library_callback?(klass, _1, root) }, defined: defined(klass, root), after_raise: after_raise?(klass, root), named: named_methods(klass) }
      end
    end

    # The folders that hold the installed gems. A file there changes only with
    # the lock.
    #: () -> Array[String]
    def self.gem_roots = [*Gem.path, (Bundler.bundle_path.to_s if defined?(Bundler))].compact.filter_map { real(_1) }

    # The directories, relative to the root, that Action View finds the
    # app's templates in, there or not yet: the view paths of controllers and mailers that
    # are inside the root and not a gem's.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.view_roots(root)
      # The paths the app configures, which Rails hands each controller and
      # mailer as its view paths: asking a controller class for them would
      # load it, and loading runs load hooks that the facts record. A path
      # with no folder yet is among them, so the first template there reads
      # the app again.
      gems = gem_roots
      dirs = Rails.application.config.paths["app/views"].expanded.map { real(_1) || File.expand_path(_1) } #: Array[String]
      dirs.filter_map do |dir|
        next unless dir.start_with?("#{root}/")
        next if gems.any? { dir == _1 || dir.start_with?("#{_1}/") }

        relative = dir.delete_prefix("#{root}/")
        relative unless relative == "vendor" || relative.start_with?("vendor/")
      end.uniq.sort
    end

    # Each template under the view roots, as the Ruby its handler writes:
    # the step Action View takes before it renders a template the first
    # time, and nothing more, so no template is rendered, no view is
    # built, and no data is read. A file whose name ends in no handler's
    # extension is no template. The text is compiled as it is written, with
    # a strict locals comment left in place, so the Ruby keeps the
    # template's lines; the comment's text is kept beside it. A template
    # belongs to the controller or the mailer whose controller_path is its
    # folder, and a layout to the one its name is; any other has no owner.
    # A template whose handler fails is kept with the error's first line.
    # @rbs root: String
    # @rbs dirs: Array[String]
    #: (String, Array[String]) -> Array[Hash[Symbol, untyped]]
    def self.templates(root, dirs)
      return [] unless defined?(ActionView::Template) && defined?(ActionView::Resolver::PathParser)

      parser = ActionView::Resolver::PathParser.new
      owners = owners_by_path(root)
      contexts = view_contexts(owners)
      places = {} #: Hash[String, untyped]
      facts = dirs.flat_map do |dir|
        Dir.glob("**/*", base: File.join(root, dir)).sort.filter_map do |inside|
          file = File.join(root, dir, inside)
          next unless File.file?(file)

          parsed = parser.parse(inside)
          handler_name = parsed.details.handler or next
          places["#{dir}/#{inside}"] = parsed.path
          template_fact(file, "#{dir}/#{inside}", parsed, handler_name, owners)
        end
      end
      rendered = renderers(root, facts, places, owners)
      # Turbo's stream builder renders a partial too, but only a shipped
      # contract on turbo-rails says it renders in the view it is called
      # from, and whether that contract stands is decided after the app
      # answers. So the views those renders give are kept beside the
      # others, for each template whose views they change. Action View's
      # own render is the same: a shipped contract on actionview says a
      # partial runs in the view that renders it, so the view a partial
      # has where no render counts, the view of no one owner, is kept too.
      streamed = renderers(root, facts, places, owners, streams: true)
      handed = HandedLocals.read(root, facts.filter_map { _1[:code] && template_tree(_1[:code]) })
      facts.each do |fact|
        place = places.fetch(fact[:path])
        partial = place.respond_to?(:partial?) && place.partial?
        fact[:owners], fact[:rendered_by], fact[:undeclared_locals] = in_views(fact, place, partial, rendered, contexts, handed)
        other = in_views(fact, place, partial, streamed, contexts, handed)
        same = other == [fact[:owners], fact[:rendered_by], fact[:undeclared_locals]]
        fact[:streamed] = same ? nil : { owners: other[0], rendered_by: other[1], undeclared_locals: other[2] }
        fact[:unrendered] = unrendered(fact, place, partial, contexts, handed) if fact[:rendered_by] || fact[:streamed]&.[](:rendered_by)
        fact[:default_render] = partial ? [] : default_render(root, fact[:path], place)
        # A partial that no render Reflect reads names, in a folder no
        # owner holds, runs where a render with a name Reflect cannot read
        # puts it, or nowhere. The view of no one owner would refuse the
        # helpers of whatever view that is, so the checker does not read it.
        next unless partial && fact[:owner].nil? && fact[:code] && !rendered.key?(place.virtual) && !streamed.key?(place.virtual)

        fact.merge!(code: nil, undeclared_locals: nil, streamed: nil, unrendered: nil,
                    unread: "no render sigfactory reads names it and its folder is no controller's or mailer's, so the views it runs in are not known")
      end
      facts
    end

    # A controller can inherit a view directory. Only a view path on
    # that controller and a matching action make this a default render.
    # @rbs root: String
    # @rbs path: String
    # @rbs place: untyped
    #: (String, String, untyped) -> Array[String]
    def self.default_render(root, path, place)
      return [] unless defined?(AbstractController::Base)

      AbstractController::Base.descendants.filter_map do |klass|
        next if klass.abstract? || !klass.respond_to?(:view_paths) || !klass.respond_to?(:_prefixes)
        next unless klass.action_methods.include?(place.name) && own?(klass, root)
        next unless klass._prefixes.include?(place.prefix)
        next unless klass.view_paths.any? { |view| view.respond_to?(:path) && File.dirname(File.join(root, path)) == File.join(view.path.to_s, place.prefix) }

        "::#{klass.name}##{place.name}"
      end.sort
    end

    # The owners a template runs in by the renders given, who renders it
    # when it is a partial they reach, and the locals of a partial with no
    # strict locals in those views.
    # @rbs fact: Hash[Symbol, untyped]
    # @rbs place: untyped
    # @rbs partial: bool
    # @rbs rendered: Hash[String, Array[[String?, String?]]]
    # @rbs contexts: Hash[String, untyped]
    # @rbs handed: HandedLocals
    #: (Hash[Symbol, untyped], untyped, bool, Hash[String, Array[[String?, String?]]], Hash[String, untyped], HandedLocals) -> [Array[String], Array[String]?, Array[String]?]
    def self.in_views(fact, place, partial, rendered, contexts, handed)
      calls = partial ? rendered.fetch(place.virtual, []) : [] #: Array[[String?, String?]]
      owners = [fact[:owner]].compact #: Array[String]
      by = nil #: Array[String]?
      # A caller whose view is not known, such as a helper or a template no
      # owner renders, could run the partial in any view. Then the partial
      # keeps the view of its folder's owner, as it did before Reflect
      # asked the owners for their prefixes, or, in a folder no one owns,
      # the views of the callers that are known: the view of no one owner
      # would refuse the helpers every real caller has.
      known = calls.filter_map(&:first).uniq.sort
      unless known.empty? || (owners.any? && calls.any? { _1.first.nil? })
        owners = known
        by = calls.select(&:first).filter_map(&:last).uniq.sort
      end
      if fact[:code] && fact[:locals].nil?
        locals = partial ? undeclared_locals(fact[:code], owners, contexts, handed, place) : page_locals(fact[:code], handed, place)
      end
      [owners, by, locals]
    end

    # The views of a partial whose owners come from what renders it, where
    # no render counts: the view of no one owner, and the locals of a
    # partial with no strict locals there.
    # @rbs fact: Hash[Symbol, untyped]
    # @rbs place: untyped
    # @rbs partial: bool
    # @rbs contexts: Hash[String, untyped]
    # @rbs handed: HandedLocals
    #: (Hash[Symbol, untyped], untyped, bool, Hash[String, untyped], HandedLocals) -> Hash[Symbol, untyped]
    def self.unrendered(fact, place, partial, contexts, handed)
      locals = undeclared_locals(fact[:code], [], contexts, handed, place) if fact[:code] && partial && fact[:locals].nil?
      { owners: [], rendered_by: nil, undeclared_locals: locals }
    end

    # A shared partial runs once in each caller's view. Keep that view
    # beside the call site: the same bare name can reach different files
    # from the very same line. A helper may run in a view we do not know.
    # @rbs root: String
    # @rbs facts: Array[Hash[Symbol, untyped]]
    # @rbs places: Hash[String, untyped]
    # @rbs owners: Hash[String, String]
    # @rbs streams: bool
    #: (String, Array[Hash[Symbol, untyped]], Hash[String, untyped], Hash[String, String], ?streams: bool) -> Hash[String, Array[[String?, String?]]]
    def self.renderers(root, facts, places, owners, streams: false)
      prefixes = owners.values.to_h do |owner|
        klass = Object.const_get(owner.delete_prefix("::")) #: untyped
        [owner, klass._prefixes]
      rescue StandardError
        [owner, nil]
      end #: Hash[String, Array[String]?]
      partials = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[[String, Array[String]]]]
      # Each call keeps the folder of the code that makes it: where the
      # caller's view is not known, a bare name is read in that folder and
      # then in application/, as Reflect read every name before it asked
      # the owners for their prefixes.
      pending = [] #: Array[[String, String?, String?, String]]
      facts.each do |fact|
        place = places.fetch(fact[:path])
        names = fact[:code] ? partial_names(template_tree(fact[:code]), bare: true, streams:) : [] #: Array[String]
        if place.respond_to?(:partial?) && place.partial?
          partials[place.virtual] << [fact[:path], names]
        else
          names.each { pending << [_1, fact[:owner], fact[:path], place.prefix.to_s] }
        end
      end
      { "app/controllers" => "_controller", "app/mailers" => "", "app/helpers" => nil }.each do |dir, suffix|
        Dir.glob("**/*.rb", base: File.join(root, dir)).sort.each do |inside|
          text = Inputs.text(File.join(root, dir, inside))
          prefix = suffix && inside.delete_suffix(".rb").delete_suffix(suffix)
          renderer = prefix && owners[prefix]
          partial_names(Ripper.sexp(text), bare: false, streams:).each { pending << [_1, renderer, renderer, prefix.to_s] }
        rescue StandardError
          next
        end
      end
      pending.concat(assigned(root, facts, owners))

      found = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[[String?, String?]]]
      paths = partials.keys.to_set
      # First follow the known entry points. Only then do we know which
      # partials have no caller to give their nested renders a view.
      2.times do |pass|
        if pass == 1
          partials.each do |path, files|
            next if found.key?(path)

            files.each { |file, names| names.each { pending << [_1, nil, file, places.fetch(file).prefix.to_s] } }
          end
        end
        while (call = pending.shift)
          name, owner, source, folder = call
          folders = owner && prefixes[owner]
          owner = nil unless folders || name.include?("/")
          partial_paths(name, folders || [folder, "application"].uniq, paths).each do |path|
            # Follow a cycle just once per owner, keeping every source.
            seen = found[path].any? { _1.first == owner }
            found[path] << [owner, source]
            next if seen

            partials.fetch(path).each { |file, names| names.each { pending << [_1, owner, file, places.fetch(file).prefix.to_s] } }
          end
        end
      end
      found
    end

    # The partials a template renders through an instance variable, as
    # `render @above` or `render partial: @above`, each as a call of the
    # controller that writes the name: the controller hands its variables
    # to its view, and the partial runs in that view. Each write of such a
    # variable must be a literal: a name, or a hash with a literal
    # `partial:`, which `render @x` renders. Any other
    # write, a write outside a controller that owns templates, or one in a
    # controller that another owner inherits from leaves the variable out:
    # a name could then reach a view that no write says.
    # @rbs root: String
    # @rbs facts: Array[Hash[Symbol, untyped]]
    # @rbs owners: Hash[String, String]
    #: (String, Array[Hash[Symbol, untyped]], Hash[String, String]) -> Array[[String, String?, String?, String]]
    def self.assigned(root, facts, owners)
      reads = Set.new #: Set[String]
      trees = facts.filter_map { _1[:code] && template_tree(_1[:code]) }
      trees.each { rendered_variables(_1, reads) }
      return [] if reads.empty?

      left = Set.new #: Set[String]
      trees.each { |tree| variable_writes(tree).each { left << _1.first } }
      classes = owners.values.uniq.to_h { [_1, owner_class(_1)] } #: Hash[String, untyped]
      calls = [] #: Array[[String, [String, String?, String?, String]]]
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |path|
        text = Inputs.text(File.join(root, path))
        next unless reads.any? { text.include?(_1) }

        writes = variable_writes(Ripper.sexp(text)).select { reads.include?(_1.first) }
        prefix = path.start_with?("app/controllers/") ? path.delete_prefix("app/controllers/").delete_suffix("_controller.rb") : nil
        owner = prefix && owners[prefix]
        klass = owner && classes[owner]
        heir = klass.is_a?(Class) && classes.values.any? { _1.is_a?(Class) && Reflect.ask(_1, :<, klass) }
        writes.each do |variable, value|
          name = string_literal(value) || partial_option(value)
          next left << variable unless name && owner && prefix && klass.is_a?(Class) && !heir

          calls << [variable, [name, owner, owner, prefix]]
        end
      rescue StandardError
        reads.each { left << _1 }
      end
      calls.filter_map { |variable, call| call unless left.include?(variable) }
    end

    # The class of an owner by its name, nil when the app has none.
    # @rbs owner: String
    #: (String) -> untyped
    def self.owner_class(owner)
      Object.const_get(owner.delete_prefix("::"))
    rescue StandardError
      nil
    end

    # Each instance variable a template renders, as `render @x` or
    # `render partial: @x`.
    # @rbs node: untyped
    # @rbs found: Set[String]
    #: (untyped, Set[String]) -> Set[String]
    def self.rendered_variables(node, found)
      return found unless node.is_a?(Array)

      args = nil #: untyped
      if node[0] == :command && render_name?(node[1])
        args = node[2]
      elsif node[0] == :method_add_arg && node[1].is_a?(Array) && node[1][0] == :fcall && render_name?(node[1][1]) && node[2].is_a?(Array) && node[2][0] == :arg_paren
        args = node[2][1]
      end
      list = args.is_a?(Array) && args[0] == :args_add_block ? args[1] : args
      if list.is_a?(Array)
        (variable = instance_variable(list.first)) && found << variable
        list.each do |item|
          next unless item.is_a?(Array) && %i[bare_assoc_hash hash].include?(item[0])

          pairs = item[0] == :hash ? item[1]&.[](1) : item[1]
          entries = pairs.is_a?(Array) ? pairs : [] #: Array[untyped]
          entries.each do |pair|
            next unless pair.is_a?(Array) && pair[0] == :assoc_new && option_name(pair[1]) == "partial"

            (variable = instance_variable(pair[2])) && found << variable
          end
        end
      end
      node.each { rendered_variables(_1, found) }
      found
    end

    # The name of an instance variable a node reads, else nil.
    # @rbs node: untyped
    #: (untyped) -> String?
    def self.instance_variable(node)
      node.is_a?(Array) && node[0] == :var_ref && node[1].is_a?(Array) && node[1][0] == :@ivar ? node[1][1] : nil
    end

    # Each write of an instance variable in a tree, with the value of a
    # plain assignment, or nil for any other write (`||=`, a multiple
    # assignment), whose value is not one literal.
    # @rbs node: untyped
    # @rbs found: Array[[String, untyped]]
    #: (untyped, ?Array[[String, untyped]]) -> Array[[String, untyped]]
    def self.variable_writes(node, found = [])
      return found unless node.is_a?(Array)

      if node[0] == :var_field && node[1].is_a?(Array) && node[1][0] == :@ivar
        found << [node[1][1], nil]
      elsif node[0] == :assign && node[1].is_a?(Array) && node[1][0] == :var_field && node[1][1].is_a?(Array) && node[1][1][0] == :@ivar
        found << [node[1][1][1], node[2]]
        return variable_writes(node[2], found)
      end
      node.each { variable_writes(_1, found) }
      found
    end

    # The literal `partial:` of a hash literal, else nil.
    # @rbs node: untyped
    #: (untyped) -> String?
    def self.partial_option(node)
      return nil unless node.is_a?(Array) && node[0] == :hash

      pairs = node[1]&.[](1)
      entries = pairs.is_a?(Array) ? pairs : [] #: Array[untyped]
      pair = entries.find { _1.is_a?(Array) && _1[0] == :assoc_new && option_name(_1[1]) == "partial" }
      pair && string_literal(pair[2])
    end

    # The partial a name finds: a name with a folder in that folder, and a
    # bare name in the first of the folders that holds it.
    # @rbs name: String
    # @rbs folders: Array[String]
    # @rbs paths: Set[String]
    #: (String, Array[String], Set[String]) -> Array[String]
    def self.partial_paths(name, folders, paths)
      if name.include?("/")
        folder, name = File.split(name)
        folders = [folder]
      end
      folders.each do |folder|
        path = "#{folder}/_#{name}".delete_prefix("/")
        return [path] if paths.include?(path)
      end
      []
    end

    # The partial names a Ripper tree renders as literals: the name of a
    # `partial:` option, and in a template the first argument when it is a
    # string, which a template renders as a partial. With streams, also
    # the name of a `partial:` option of a stream action (STREAM_ACTIONS)
    # called on `turbo_stream`, whose first argument is a target and no
    # partial.
    # @rbs node: untyped
    # @rbs bare: bool
    # @rbs streams: bool
    # @rbs found: Array[String]
    #: (untyped, bare: bool, ?streams: bool, ?found: Array[String]) -> Array[String]
    def self.partial_names(node, bare:, streams: false, found: [])
      return found unless node.is_a?(Array)

      # An action given a block renders the block's content: some versions
      # of Turbo leave `partial:` out then.
      if streams && node[0] == :method_add_block && stream_call?(node[1])
        node[1].each { partial_names(_1, bare:, streams:, found:) }
        return partial_names(node[2], bare:, streams:, found:)
      end
      args = nil #: untyped
      stream = false
      if node[0] == :command && render_name?(node[1])
        args = node[2]
      elsif node[0] == :method_add_arg && node[1].is_a?(Array) && node[1][0] == :fcall && render_name?(node[1][1]) && node[2].is_a?(Array) && node[2][0] == :arg_paren
        args = node[2][1]
      elsif streams && node[0] == :command_call && stream_action?(node[1], node[3])
        args = node[4]
        stream = true
      elsif streams && node[0] == :method_add_arg && node[1].is_a?(Array) && node[1][0] == :call && stream_action?(node[1][1], node[1][3]) &&
            node[2].is_a?(Array) && node[2][0] == :arg_paren
        args = node[2][1]
        stream = true
      end
      if args
        list = args.is_a?(Array) && args[0] == :args_add_block ? args[1] : args
        if list.is_a?(Array)
          first = list.first
          name = string_literal(first)
          found << name if bare && name && !stream
          # Turbo renders `partial:` only when no content follows the
          # target: content is what it renders then.
          positional = list.count { !(_1.is_a?(Array) && %i[bare_assoc_hash hash].include?(_1[0])) }
          items = stream && positional != 1 ? [] : list #: Array[untyped]
          items.each do |item|
            next unless item.is_a?(Array) && %i[bare_assoc_hash hash].include?(item[0])

            pairs = item[0] == :hash ? item[1]&.[](1) : item[1]
            entries = pairs.is_a?(Array) ? pairs : [] #: Array[untyped]
            entries.each do |pair|
              next unless pair.is_a?(Array) && pair[0] == :assoc_new && option_name(pair[1]) == "partial"

              (value = string_literal(pair[2])) && found << value
            end
          end
        end
      end
      node.each { partial_names(_1, bare:, streams:, found:) }
      found
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def self.render_name?(node) = node.is_a?(Array) && node[0] == :@ident && node[1] == "render"

    # The actions of Turbo's stream builder that render their `partial:`
    # option, as the contract on turbo-rails names them.
    STREAM_ACTIONS = %w[replace replace_all update update_all append append_all prepend prepend_all before before_all after after_all].freeze #: Array[String]

    # Whether a call is one of those actions on `turbo_stream`, the
    # helper that makes the builder for the view it is called in.
    # @rbs receiver: untyped
    # @rbs name: untyped
    #: (untyped, untyped) -> bool
    def self.stream_action?(receiver, name)
      receiver.is_a?(Array) && %i[vcall var_ref].include?(receiver[0]) && receiver[1].is_a?(Array) && receiver[1][0] == :@ident && receiver[1][1] == "turbo_stream" &&
        name.is_a?(Array) && name[0] == :@ident && STREAM_ACTIONS.include?(name[1])
    end

    # Whether a node is a call of one of those actions on `turbo_stream`.
    # @rbs node: untyped
    #: (untyped) -> bool
    def self.stream_call?(node)
      return false unless node.is_a?(Array)
      return stream_action?(node[1], node[3]) if %i[command_call call].include?(node[0])

      node[0] == :method_add_arg && node[1].is_a?(Array) && node[1][0] == :call && stream_action?(node[1][1], node[1][3])
    end

    # The Ripper tree of a template's code. The code is the body of the
    # method Action View makes, so it can yield, as a layout or a partial
    # that takes a block does, and Ruby refuses a yield outside a method:
    # read at the top, such a template gave no tree, and no name in it was
    # read. Start the def on line zero to keep each token on its line.
    # @rbs code: String
    #: (String) -> untyped
    def self.template_tree(code) = Ripper.sexp("def template\n#{code}\nend", "(template)", 0)

    # The text of a string literal with no interpolation, else nil.
    # @rbs node: untyped
    #: (untyped) -> String?
    def self.string_literal(node)
      return nil unless node.is_a?(Array) && node[0] == :string_literal

      content = node[1]
      return nil unless content.is_a?(Array) && content[0] == :string_content && content.size == 2

      part = content[1]
      part.is_a?(Array) && part[0] == :@tstring_content ? part[1] : nil
    end

    # The name of a hash key written as `name:` or `:name =>`.
    # @rbs node: untyped
    #: (untyped) -> String?
    def self.option_name(node)
      return nil unless node.is_a?(Array)
      return node[1].delete_suffix(":") if node[0] == :@label
      return nil unless node[0] == :symbol_literal && node[1].is_a?(Array) && node[1][0] == :symbol

      ident = node[1][1]
      ident.is_a?(Array) ? ident[1] : nil
    end

    # One template's fact. Reflect asks the handler only for its Ruby.
    # @rbs file: String
    # @rbs path: String
    # @rbs parsed: untyped
    # @rbs handler_name: Symbol
    # @rbs owners: Hash[String, String]
    #: (String, String, untyped, Symbol, Hash[String, String]) -> Hash[Symbol, untyped]
    def self.template_fact(file, path, parsed, handler_name, owners)
      prefix = parsed.path.prefix
      owner = prefix == "layouts" ? owners[parsed.path.name] : owners[prefix]
      fact = { path:, handler: handler_name.to_s, format: parsed.details.format&.to_s, owner:, owners: [], rendered_by: nil, locals: nil, undeclared_locals: nil, streamed: nil, unrendered: nil, code: nil, unread: nil } #: Hash[Symbol, untyped]
      source = File.binread(file).force_encoding(Encoding::UTF_8)
      return fact.merge(unread: "it is not UTF-8") unless source.valid_encoding?

      fact[:locals] = source[ActionView::Template::STRICT_LOCALS_REGEX, 1]&.rstrip if defined?(ActionView::Template::STRICT_LOCALS_REGEX)
      begin
        handler = ActionView::Template.handler_for_extension(handler_name)
        template = ActionView::Template.new(source.dup, file, handler, locals: [], format: parsed.details.format, variant: parsed.details.variant, virtual_path: parsed.path.virtual)
        fact.merge(code: handler.call(template, source.dup).to_s)
      rescue StandardError, ScriptError => e
        fact.merge(unread: "its handler (#{handler_name}) raised #{e.class}: #{e.message.lines.first.to_s.strip}")
      end
    end

    # The bare names a page with no strict locals reads that a render may hand
    # it (HandedLocals), nil where there are none. Any other is a call, also
    # one that no view answers: a page the app renders by its action gets no
    # locals.
    # @rbs code: String
    # @rbs handed: HandedLocals
    # @rbs place: untyped
    #: (String, HandedLocals, untyped) -> Array[String]?
    def self.page_locals(code, handed, place)
      names = bare_names(template_tree(code)).uniq.select { handed.to_page?(place.name, place.prefix, _1) }.sort
      names unless names.empty?
    end

    # The bare names a partial with no strict locals reads that its view
    # does not answer: Action View makes each local a render passes a
    # local variable of the compiled method, so such a name is a local and
    # not a call. The local comes ahead of a method of the view, so a name
    # the view answers is a local too where a render may hand it on
    # (HandedLocals). The view of a partial no one owns is any owner's.
    # Where no view is known, every bare name stays a call.
    # @rbs code: String
    # @rbs owners: Array[String]
    # @rbs contexts: Hash[String, untyped]
    # @rbs handed: HandedLocals
    # @rbs place: untyped
    #: (String, Array[String], Hash[String, untyped], HandedLocals, untyped) -> Array[String]
    def self.undeclared_locals(code, owners, contexts, handed, place)
      views = owners.empty? ? contexts.values : owners.filter_map { contexts[_1] }
      return [] if views.empty?

      bare_names(template_tree(code)).uniq.reject do |name|
        views.all? { Reflect.ask(_1, :method_defined?, name) || Reflect.ask(_1, :private_method_defined?, name) } && !handed.to?(place.name, place.prefix, name)
      end.sort
    end

    # Library classes with a method_missing whose calls a signature can
    # name all the same. A collector of formats has a method for each
    # registered format, and its method_missing raises for any other name.
    # The tag builder has a method for each HTML element, and any other name
    # the app calls on `tag` is declared from its text (Outline.tags); a
    # refusal of one more is left out (AnsweringClasses). The keys a text
    # writes with Jbuilder are declared the same way (BuilderKeys).
    NAMED_CALLS = %w[ActionController::MimeResponds::Collector ActionView::Helpers::TagHelper::TagBuilder JbuilderTemplate].freeze #: Array[String]

    # Whether the class or module of the name answers a call it does not
    # define, through a method_missing of its own on either side. A
    # skeleton of it would refuse calls that work, as the tags a Builder
    # template writes.
    # @rbs name: String
    #: (String) -> bool
    def self.answers_any?(name)
      mod = Object.const_get(name)
      sides = mod.is_a?(Class) ? [mod, mod.singleton_class] : [mod.singleton_class]
      sides.any? { Reflect.ask(_1, :instance_method, :method_missing).owner != BasicObject }
    rescue StandardError, ScriptError
      true
    end

    # The constants a Ripper tree names, each as written, a path such as
    # Net::HTTP as one. A template is a method body, so no class or module
    # around a name changes what it means.
    # @rbs node: untyped
    # @rbs found: Array[String]
    #: (untyped, ?Array[String]) -> Array[String]
    def self.constant_paths(node, found = [])
      return found unless node.is_a?(Array)

      path = constant_path(node)
      return found << path if path

      node.each { constant_paths(_1, found) }
      found
    end

    # The path a constant node of a Ripper tree writes, or nil for any
    # other node, as one whose head is not a constant.
    # @rbs node: untyped
    #: (untyped) -> String?
    def self.constant_path(node)
      return nil unless node.is_a?(Array)

      kind = node[0]
      last = node.last
      name = last[1] if last.is_a?(Array) && last[0] == :@const && last[1].is_a?(String)
      return nil unless name

      case kind
      when :var_ref then name
      when :top_const_ref then "::#{name}"
      when :const_path_ref then (head = constant_path(node[1])) && "#{head}::#{name}"
      end
    end

    # The names in a Ripper tree that are written bare, with no receiver,
    # no arguments, and no parentheses, as a local variable is read.
    # @rbs node: untyped
    # @rbs found: Array[String]
    #: (untyped, ?Array[String]) -> Array[String]
    def self.bare_names(node, found = [])
      return found unless node.is_a?(Array)

      found << node[1][1] if node[0] == :vcall && node[1].is_a?(Array) && node[1][0] == :@ident
      node.each { bare_names(_1, found) }
      found
    end

    # The class each controller and mailer renders its views in, by the
    # owner's name: the class Action View builds once from the helpers, and
    # no instance of it.
    # @rbs owners: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, untyped]
    def self.view_contexts(owners)
      owners.values.filter_map do |name|
        klass = Object.const_get(name.delete_prefix("::"))
        [name, klass.view_context_class] if klass.respond_to?(:view_context_class)
      rescue StandardError, ScriptError
        nil
      end.to_h
    end

    # The app's controllers and mailers by their controller_path, the
    # folder Action View looks in for their templates.
    # @rbs root: String
    #: (String) -> Hash[String, String]
    def self.owners_by_path(root)
      return {} unless defined?(AbstractController::Base)

      AbstractController::Base.descendants.select { own?(_1, root) && _1.respond_to?(:controller_path) }.sort_by(&:name).to_h do |klass|
        [klass.controller_path, "::#{klass.name}"]
      end
    end

    # The callbacks of one kind of the chain Rails runs around an action,
    # those the block holds for where one is given. Rails
    # turns only: and except: into conditions that hold the action names;
    # any other condition, or more than one of either, is told as one the
    # actions alone do not decide.
    # @rbs klass: untyped
    # @rbs kind: Symbol
    #: (untyped, Symbol) ?{ (untyped) -> bool } -> Array[Hash[Symbol, untyped]]
    def self.action_callbacks(klass, kind)
      filter = defined?(AbstractController::Callbacks::ActionFilter) ? AbstractController::Callbacks::ActionFilter : nil #: Class?
      chain = klass.__callbacks[:process_action] or return []
      chain.filter_map do |callback|
        next unless callback.kind == kind && (!block_given? || yield(callback))

        # Active Support keeps the conditions in these two variables and
        # gives no reader for them.
        ifs = Array(callback.instance_variable_get(:@if)) #: Array[untyped]
        unlesses = Array(callback.instance_variable_get(:@unless)) #: Array[untyped]
        only, others = ifs.partition { filter ? _1.is_a?(filter) : false }
        except, rest = unlesses.partition { filter ? _1.is_a?(filter) : false }
        # ActionFilter keeps its actions in this variable and gives no reader.
        names = ->(found) { found.instance_variable_get(:@actions).to_a.map(&:to_s).sort }
        { method: callback.filter.is_a?(Symbol) ? callback.filter.to_s : nil,
          only: only.empty? ? nil : names.(only.first),
          except: except.flat_map { names.(_1) }.uniq.sort,
          conditional: !others.empty? || !rest.empty? || only.size > 1 }
      end
    end

    # Whether code of the app's can run on the controller once an action
    # has raised: a handler rescue_from names, or an around callback of the
    # app's own, whose code after the action can sit in an ensure. Without
    # either, an error leaves the controller for the exceptions app, which
    # reads none of its state. A library's around callback, such as an error
    # reporter's, counts as reading none of the app's variables, as a
    # library method called on self does for Assigned.
    # @rbs klass: untyped
    # @rbs root: String
    #: (untyped, String) -> bool
    def self.after_raise?(klass, root)
      return true if klass.respond_to?(:rescue_handlers) && !klass.rescue_handlers.empty?

      chain = klass.__callbacks[:process_action] or return false
      chain.any? { _1.kind == :around && !library_callback?(klass, _1, root) }
    end

    # The actions of the controller that the booted class also runs by name at
    # a time that `callbacks` does not order: in another callback than a
    # before_action, as a condition of any callback, on an error, for the
    # layout, or as a helper of the view.
    # @rbs klass: untyped
    #: (untyped) -> Array[String]
    def self.named_methods(klass)
      names = klass.__callbacks.each_value.flat_map(&:to_a).flat_map do |callback|
        conditions = Array(callback.instance_variable_get(:@if)) + Array(callback.instance_variable_get(:@unless)) #: Array[untyped]
        callback.kind == :before && callback.name == :process_action ? conditions : [callback.filter, *conditions]
      end #: Array[untyped]
      names.concat(klass.rescue_handlers.map(&:last)) if klass.respond_to?(:rescue_handlers)
      names.concat(klass._helper_methods) if klass.respond_to?(:_helper_methods)
      names << klass.instance_variable_get(:@_layout)
      # A name that a string gives is the layout's file, but Rails takes one
      # for a method in none of these places.
      (names.grep(Symbol).map(&:to_s) & klass.action_methods.to_a).sort
    end

    # Whether a library's code runs as the callback. One whose code cannot
    # be found is taken to be the app's.
    # @rbs klass: untyped
    # @rbs callback: untyped
    # @rbs root: String
    #: (untyped, untyped, String) -> bool
    def self.library_callback?(klass, callback, root)
      filter = callback.filter
      location = case filter
                 when Symbol, String
                   (Reflect.ask(klass, :instance_method, filter).source_location if Reflect.ask(klass, :method_defined?, filter) || Reflect.ask(klass, :private_method_defined?, filter))
                 when Proc then filter.source_location
                 end
      !location.nil? && place(location, root).nil?
    end

    # The owners of each method a record's dup runs, by name, in the order
    # super reaches them: Ruby's own dup, which calls initialize_dup on the
    # copy, and the initialize_dup chain, where Active Record's takes the id
    # and the new-record state away. A module of the app or of a gem that
    # defines either shows here. An owner with no name is "".
    # @rbs klass: untyped
    #: (untyped) -> Hash[String, Array[String]]
    def self.copiers(klass)
      %w[dup initialize_dup].filter_map do |name|
        owners = [] #: Array[String]
        method = Reflect.ask(klass, :instance_method, name)
        while method && owners.size < 64
          owners << method.owner.name.to_s
          method = method.super_method
        end
        [name, owners]
      rescue StandardError
        nil
      end.to_h
    end

    # Where each instance method of the class is defined, for a method
    # whose definition is in the app's code: a call on self finds its def
    # through this, across the concerns and superclasses that hold it.
    # @rbs klass: untyped
    # @rbs root: String
    #: (untyped, String) -> Hash[String, Hash[Symbol, untyped]]
    def self.defined(klass, root)
      names = Reflect.ask(klass, :public_instance_methods) + Reflect.ask(klass, :private_instance_methods) + Reflect.ask(klass, :protected_instance_methods)
      names.uniq.sort.filter_map do |name|
        place = place(Reflect.ask(klass, :instance_method, name).source_location, root)
        [name.to_s, place] if place
      end.to_h
    end

    # A source location under the app's root and outside vendor/, as a
    # path under the root and a line.
    # @rbs location: Array[untyped]?
    # @rbs root: String
    #: (Array[untyped]?, String) -> Hash[Symbol, untyped]?
    def self.place(location, root)
      path, line = location
      real = path && real(path)
      return unless real&.start_with?("#{root}/") && !real.start_with?(File.join(root, "vendor/"))

      { path: real.delete_prefix("#{root}/"), line: line }
    end

    # The public class methods the app's own files give the model, its
    # superclasses, and the modules it extends, that a relation of the given
    # class answers by calling the model's: Active Record hands a relation
    # any method the model answers and the relation does not define. So
    # are the ones Rails defines on the model's own class for a macro, such
    # as find_by_password_reset_token for has_secure_password, which no
    # library signature can know; one every model answers is the libraries'.
    # @rbs klass: untyped
    # @rbs dirs: Array[String]
    # @rbs relation: untyped
    #: (untyped, Array[String], untyped) -> Array[Hash[Symbol, untyped]]
    def self.delegated(klass, dirs, relation)
      klass.singleton_class.public_instance_methods.sort.filter_map do |name|
        next if relation.method_defined?(name)

        method = Reflect.ask(klass, :method, name)
        file = method.source_location&.first
        real = file && real(file)
        next unless real
        next unless dirs.any? { real.start_with?("#{_1}/") } || macro?(klass, name, method)

        method_fact(name, false, "public", method)
      end
    end

    # The class or module whose method the model's class answers each name
    # with: the singleton of the model or of a superclass (singleton), or a
    # module the model extends, such as a concern's ClassMethods. A relation
    # answers the name by calling that method on the model, so the method
    # sigfactory types from its body types the relation's call too. A
    # method of an anonymous module, or of a class no constant names, has
    # no owner here.
    # @rbs klass: untyped
    # @rbs names: Array[String]
    #: (untyped, Array[String]) -> Hash[String, Hash[Symbol, untyped]]
    def self.class_method_owners(klass, names)
      names.uniq.sort.filter_map do |name|
        owner = Reflect.ask(klass, :method, name).owner
        singleton = Reflect.ask(owner, :singleton_class?)
        target = singleton ? owner.attached_object : owner
        next unless target.is_a?(Module) && public_constant?(target)

        [name, { owner: Namespaces::MODULE_NAME.bind_call(target), singleton: singleton }]
      end.to_h
    end

    # Whether Rails defined the class method on the model or a superclass
    # of the app's, rather than on Active Record for every model.
    # @rbs klass: untyped
    # @rbs name: Symbol
    # @rbs method: untyped
    #: (untyped, Symbol, untyped) -> bool
    def self.macro?(klass, name, method)
      return false if name.start_with?("_") || ActiveRecord::Base.respond_to?(name, true)

      owner = method.owner
      Reflect.ask(owner, :singleton_class?) && Reflect.ancestors_of(klass).any? { Reflect.same?(_1.singleton_class, owner) && !Reflect.same?(_1, ActiveRecord::Base) }
    end

    # Whether the module is a public constant under its own name: one only
    # Rails can name, such as a model's generated attribute methods, is a
    # private constant.
    # @rbs mod: untyped
    #: (untyped) -> bool
    def self.public_constant?(mod)
      # A library module can define a `name` of its own, as REXML's table of
      # XPath functions does, and that one raises here. Module's cannot be
      # redefined away.
      name = Namespaces::MODULE_NAME.bind_call(mod)
      return false unless name

      *path, last = name.split("::")
      parent = path.empty? ? Object : Object.const_get(path.join("::"))
      Reflect.ask(parent, :constants, false).include?(last.to_sym) && Reflect.same?(Reflect.ask(parent, :const_get, last, false), mod)
    rescue StandardError, ScriptError
      # A class that failed to load part way, as a gem's can in an
      # environment that lacks its database, loads again when asked for, and
      # fails again.
      false
    end

    # The model's generated instance methods. The modules Rails keeps a
    # model's attribute and association methods in are left out, because
    # the columns and the associations give those their types, except for
    # the writers accepts_nested_attributes_for adds there and the methods
    # of a name that is no attribute (attribute_method_names). The autosave and
    # validation callbacks of each association are Rails' own hooks.
    # @rbs klass: untyped
    # @rbs dirs: Array[String]
    #: (untyped, Array[String]) -> Array[Hash[Symbol, untyped]]
    def self.model_generated(klass, dirs)
      nested = klass.nested_attributes_options.keys.map { "#{_1}_attributes=" }
      attributes = attribute_method_names(klass)
      instance = generated(klass, dirs) do |name, owner|
        name.start_with?("autosave_associated_records_for_", "validate_associated_records_for_") ||
          (owner.name&.end_with?("::GeneratedAttributeMethods") && attributes.include?(name)) ||
          (owner.name&.end_with?("::GeneratedAssociationMethods") && !nested.include?(name))
      end
      instance + generated_class_methods(klass, dirs)
    end

    # The names of the methods Active Record defines for the model's
    # attributes and their aliases. A library may ask it to define the same
    # methods for a name that is no attribute, as activerecord-typedstore
    # does for each key of a store: nothing else in the signatures would
    # write `email_mentions?`, and a call of it would read as misspelled.
    # @rbs klass: untyped
    #: (untyped) -> Set[String]
    def self.attribute_method_names(klass)
      return Set.new if klass.abstract_class? || !klass.table_exists?

      # Active Record defines them on the first use of a record, and such a
      # library adds its own there.
      klass.define_attribute_methods unless Reflect.same?(Reflect.ask(klass, :method, :define_attribute_methods).owner, ActiveRecord::AttributeMethods::ClassMethods)
      names = klass.attribute_names + klass.attribute_aliases.keys
      klass.attribute_method_patterns.flat_map { |pattern| names.map { pattern.method_name(_1).to_s } }.to_set
    end

    # The class methods a macro of a library defines on the class itself,
    # such as the reader and writer of thread_mattr_accessor, which its
    # superclass does not answer. Signatures leaves out the ones a model's
    # signature already writes, such as its scopes.
    # @rbs klass: untyped
    # @rbs dirs: Array[String]
    #: (untyped, Array[String]) -> Array[Hash[Symbol, untyped]]
    def self.generated_class_methods(klass, dirs)
      klass.singleton_class.public_instance_methods(false).sort.filter_map do |name|
        method = Reflect.ask(klass, :method, name)
        # respond_to? on an abstract model loads its schema, which it has none of.
        next if name.start_with?("_") || Reflect.ask(klass, :superclass).singleton_class.method_defined?(name) || !outside?(method, dirs)

        method_fact(name, true, "public", method)
      end
    end

    # The instance methods Rails generates for the class, which no
    # signature of a library can know: those defined on the class itself or
    # in a module that is not a public constant, by a file outside the app's
    # own. A name that starts with an underscore is Rails' own hook. The
    # block leaves out a method by its name and the module that defines it.
    # @rbs klass: untyped
    # @rbs dirs: Array[String]
    # @rbs &skip: (String, untyped) -> boolish
    #: (untyped, Array[String]) { (String, untyped) -> boolish } -> Array[Hash[Symbol, untyped]]
    def self.generated(klass, dirs, &skip)
      %i[public private].flat_map do |visibility|
        Reflect.ask(klass, :"#{visibility}_instance_methods").sort.filter_map do |name|
          next if name.start_with?("_")

          method = Reflect.ask(klass, :instance_method, name)
          owner = method.owner
          next unless Reflect.same?(owner, klass) || !public_constant?(owner)
          next if skip.call(name.to_s, owner) || !outside?(method, dirs)

          method_fact(name, false, visibility, method)
        end
      end
    end

    # Why each scope of the model is not shown to give its relation, by
    # name. Rails returns what a scope's body gives, and the relation only
    # where that is nil or false, so a scope is the relation only where the
    # text of its body shows it (ScopeBodies), and the scopes it calls on
    # self are too. ScopeBodies needs Prism, which is loaded here only.
    # @rbs klass: untyped
    # @rbs names: Array[String]
    # @rbs root: String
    # @rbs dirs: Array[String]
    #: (untyped, Array[String], String, Array[String]) -> [Hash[String, String], Set[String]]
    def self.unshown_scopes(klass, names, root, dirs)
      # A scope may call the ones an enum of the model makes. Those are read
      # too, and no reason is given for them, since the enum's facts are.
      every = names | scopes(klass, [])
      return [{}, Set.new] if every.empty?

      require_relative "scope_bodies"
      texts = {} #: Hash[String, String?]
      readings = every.to_h { [_1, scope_reading(klass, _1, dirs, texts)] }
      # A scope that calls others on self is a relation once they all are,
      # so the shown ones grow until nothing changes; a cycle stays unshown.
      # A scope of another model that a merge leans on (`Model.name`) is
      # settled first, by that model's own reading.
      readings = readings.transform_values do |reading|
        reading.with(scopes: reading.scopes.map { |dependency| dependency.split(".", 2).then { |model, scope| scope && model_named(klass, model.to_s) == klass ? scope : dependency } })
      end
      shown = Set.new #: Set[String]
      readings.each_value.flat_map(&:scopes).uniq.each do |dependency|
        model, scope = dependency.split(".", 2)
        other = scope && model_named(klass, model.to_s)
        shown << dependency if other && shown_scopes(other, root, dirs).include?(scope)
      end
      loop do
        grown = readings.select { |name, reading| !shown.include?(name) && reading.reason.nil? && reading.scopes.all? { shown.include?(_1) } }.keys
        break if grown.empty?

        shown.merge(grown)
      end
      unshown = readings.slice(*names).reject { |name, _| shown.include?(name) }.to_h do |name, reading|
        [name, "#{unshown_reason(reading, shown)}, so sigfactory leaves it untyped"]
      end
      SHOWN[klass] = shown
      [unshown, shown]
    end

    # How Reflect reads the body of the scope of this name on the model.
    # @rbs klass: untyped
    # @rbs name: String
    # @rbs dirs: Array[String]
    # @rbs texts: Hash[String, String?]
    #: (untyped, String, Array[String], Hash[String, String?]) -> ScopeBodies::Reading
    def self.scope_reading(klass, name, dirs, texts)
      # Rails defines a scope's method on the class that calls scope, so
      # the method's owner says whose body the model runs.
      owner = (Reflect.ask(klass, :method, name).owner if klass.respond_to?(name)) #: untyped
      definer = (owner.attached_object if owner&.singleton_class?) #: untyped
      return ScopeBodies.refused("its method is not one that scope defines on a class, so sigfactory cannot read its body") unless definer.is_a?(Class)

      recorded = SCOPE_BODIES[definer]
      if recorded&.key?(name)
        place = recorded.fetch(name)
        return ScopeBodies.refused("its body is not a block, so its value is whatever the object's call gives") unless place
      else
        place = written_scope_place(definer, name, dirs, texts)
        return ScopeBodies.refused("sigfactory did not see the scope defined, and the app's files do not write one `scope :#{name}` in #{definer.name}, so it cannot read its body") unless place
      end

      read_body(place, name, :scope, texts, seen: recorded&.key?(name) == true)
    end

    # The model a constant written in the model's class names, as Ruby
    # finds it from there, nil where it names no model.
    # @rbs klass: untyped
    # @rbs name: String
    #: (untyped, String) -> untyped
    def self.model_named(klass, name)
      found = Reflect.ask(klass, :const_get, name)
      found.is_a?(Class) && Reflect.ask(found, :<, ActiveRecord::Base) ? found : nil
    rescue NameError
      nil
    end

    # The scopes of a model shown to give its relation, read once a run.
    # A model whose reading is under way, as in a cycle of merges, shows
    # none to the model that asks.
    SHOWN = {} #: Hash[untyped, Set[String]?]

    # @rbs klass: untyped
    # @rbs root: String
    # @rbs dirs: Array[String]
    #: (untyped, String, Array[String]) -> Set[String]
    def self.shown_scopes(klass, root, dirs)
      return SHOWN[klass] || Set.new if SHOWN.key?(klass)

      SHOWN[klass] = nil
      SHOWN[klass] = unshown_scopes(klass, scopes(klass, enums(klass, [])), root, dirs).last
    end

    # Where the app's files write the scope's body in the class, for a
    # class Ruby loaded before Reflect could see its scopes defined: the
    # one `scope :name` call in a body of the class across the files under
    # the directories the app autoloads from, nil where there is none or
    # more than one.
    # @rbs klass: untyped
    # @rbs name: String
    # @rbs dirs: Array[String]
    # @rbs texts: Hash[String, String?]
    #: (untyped, String, Array[String], Hash[String, String?]) -> [String, Integer]?
    def self.written_scope_place(klass, name, dirs, texts)
      return nil unless klass.name

      places = dirs.flat_map { Dir.glob(File.join(_1, "**/*.rb")) }.uniq.flat_map do |file|
        text = texts.fetch(file) { texts[file] = Inputs.text(file) }
        next [] unless text&.include?(name)

        ScopeBodies.places(text, klass.name, name).map { [file, _1] } #: Array[[String, Integer]]
      end
      places.size == 1 ? places.first : nil
    end

    # Why a body is not shown to give the relation, nil when it is.
    # @rbs reading: ScopeBodies::Reading
    # @rbs shown: Set[String]
    #: (ScopeBodies::Reading, Set[String]) -> String?
    def self.unshown_reason(reading, shown)
      return reading.reason if reading.reason

      left = reading.scopes.reject { shown.include?(_1) }
      "its body calls #{left.join(", ")}, which is not shown to be a scope that gives the relation" unless left.empty?
    end

    # The body at a place a proc gives, read as ScopeBodies reads one of
    # the kind. A library's file is read as the app's is: a scope that a
    # library's macro defines, as Active Storage's `with_attached_` ones,
    # runs the body written there.
    # @rbs place: [String, Integer]
    # @rbs name: String
    # @rbs kind: Symbol
    # @rbs texts: Hash[String, String?]
    # @rbs grouping: bool
    # @rbs seen: bool
    #: ([String, Integer], String, Symbol, Hash[String, String?], ?grouping: bool, ?seen: bool) -> ScopeBodies::Reading
    def self.read_body(place, name, kind, texts, grouping: false, seen: false)
      file, line = place
      text = texts.fetch(file) { texts[file] = File.file?(file) ? Inputs.text(file) : nil }
      return ScopeBodies.refused("the file Ruby gives for its body cannot be read") unless text

      ScopeBodies.read(text, line, name, kind, grouping:, seen:)
    end

    # The reads of a relation or a proxy of the model that may be grouped.
    # A grouped relation answers minimum, maximum, count, and size with a
    # Hash by the group's values, so where the model's default scope, or
    # the scope of an association whose records are the model's, is not
    # shown to give a relation that nothing groups (ScopeBodies, with the
    # model's scopes that are shown), those reads stay untyped: the default
    # scope on the class, its relation, and its proxy, an association's
    # scope on the proxy, which every association of the model shares.
    # @rbs klass: untyped
    # @rbs models: Array[untyped]
    # @rbs root: String
    # @rbs shown: Set[String]
    #: (untyped, Array[untyped], String, Set[String]) -> Array[Hash[Symbol, untyped]]
    def self.grouping(klass, models, root, shown)
      require_relative "scope_bodies"
      texts = {} #: Hash[String, String?]
      entries = [] #: Array[Hash[Symbol, untyped]]
      default = default_scope_reason(klass, root, shown, texts)
      alone = default && default_scope_reason(klass, root, shown, texts, grouping: true).nil?
      entries << { subject: "grouped relation", reason: "its default scope is not shown to give a relation of whole records that nothing groups (#{default}), so it may be grouped or select columns, and minimum, maximum, count, and size on the model, its relation, and its associations stay untyped#{ScopeBodies::GROUPS_ALONE if alone}", fix: nil } if default
      # A relation that a file changes in place with extending! may answer
      # with any module's methods, whichever model it is of.
      if entries.empty? && !Subclasses.unspelled?(/\bextending(?:!|_values\b)/)
        entries << { subject: "grouped relation", reason: "a file of the app names extending!, which gives a relation the methods of a module in place, so any relation may answer with another method", fix: nil }
      end
      extending = false
      found = models.flat_map do |model|
        model.reflect_on_all_associations.filter_map do |reflection|
          next unless reflection.collection? && target?(reflection, klass)

          reason = association_scope_reason(reflection, klass, root, shown, texts)
          extending ||= !reason.nil? && !association_scope_reason(reflection, klass, root, shown, texts, grouping: true).nil?
          reason && "the scope of #{model.name}##{reflection.name} is not shown to give a relation of whole records that nothing groups (#{reason})"
        end
      end
      entries << { subject: "grouped proxy", reason: "#{found.first}, so an association of the model may be grouped or select columns, and minimum, maximum, count, and size on it stay untyped#{ScopeBodies::GROUPS_ALONE unless extending}", fix: nil } if found.any?
      entries
    end

    # The class an association holds, or nil where it cannot be loaded, or
    # where the association leads back to itself: Active Record never ends
    # there, and Ruby stops it.
    # @rbs reflection: untyped
    #: (untyped) -> untyped
    def self.loaded_class(reflection)
      reflection.klass
    rescue StandardError, LoadError, SystemStackError
      nil
    end

    # The columns an association is read by. One with inverse_of asks the
    # other class for them, which may not load; a belongs_to never does.
    # @rbs reflection: untyped
    #: (untyped) -> untyped
    def self.foreign_key_of(reflection)
      reflection.foreign_key
    rescue StandardError, LoadError, SystemStackError
      reflection.macro == :belongs_to ? (reflection.options[:foreign_key] || "#{reflection.name}_id") : []
    end

    # Whether the association's records are the model's. A class Ruby
    # cannot load is compared by the name the association gives, and where
    # Active Record cannot give that either, the answer is unknown.
    # @rbs reflection: untyped
    # @rbs klass: untyped
    # @rbs unknown: bool
    #: (untyped, untyped, ?unknown: bool) -> bool
    def self.target?(reflection, klass, unknown: true)
      return false if unreachable?(reflection)

      reflection.klass == klass
    rescue StandardError, LoadError, SystemStackError
      begin
        reflection.class_name.to_s.delete_prefix("::") == klass.name
      rescue StandardError, LoadError, SystemStackError
        unknown
      end
    end

    # Whether the association goes through one the model does not have.
    # Active Record raises HasManyThroughAssociationNotFoundError on every
    # read of it (check_validity!), so it gives no records, and its klass
    # and class_name raise NoMethodError.
    # @rbs reflection: untyped
    #: (untyped) -> bool
    def self.unreachable?(reflection)
      reflection.through_reflection? && reflection.through_reflection.nil?
    rescue StandardError, LoadError
      false
    end

    # Why the model's default scope is not shown to give an ungrouped
    # relation, nil when it is or when there is none.
    # @rbs klass: untyped
    # @rbs root: String
    # @rbs shown: Set[String]
    # @rbs texts: Hash[String, String?]
    # @rbs grouping: bool
    #: (untyped, String, Set[String], Hash[String, String?], ?grouping: bool) -> String?
    def self.default_scope_reason(klass, root, shown, texts, grouping: false)
      # Active Record calls a default_scope method of the app's own in
      # place of the bodies, the same test it makes.
      return "it is a method of its own" unless ActiveRecord::Base.is_a?(Reflect.ask(klass, :method, :default_scope).owner)

      klass.default_scopes.each do |scope|
        body = scope.scope
        place = body.is_a?(Proc) ? body.source_location : nil
        return "it is not a block, so it gives whatever the object's call gives" unless place

        reason = unshown_reason(read_body([place[0], place[1]], "", :default_scope, texts, grouping:), shown)
        return reason if reason
      end
      nil
    end

    # Why the scopes an association runs on its records are not shown to
    # give an ungrouped relation, nil when they are or when it has none.
    # A through association runs the scope of each reflection on its way.
    # A scope it calls is the model's own only on a step whose records are
    # the model's; on another step none is taken as shown.
    # @rbs reflection: untyped
    # @rbs klass: untyped
    # @rbs root: String
    # @rbs shown: Set[String]
    # @rbs texts: Hash[String, String?]
    # @rbs grouping: bool
    #: (untyped, untyped, String, Set[String], Hash[String, String?], ?grouping: bool) -> String?
    def self.association_scope_reason(reflection, klass, root, shown, texts, grouping: false)
      steps(reflection).each do |step|
        body = step.scope&.then { written_scope(_1) } or next
        place = body.is_a?(Proc) ? body.source_location : nil
        return "it is not a block, so it gives whatever the object's call gives" unless place

        known = target?(step, klass, unknown: false) ? shown : Set.new
        reason = unshown_reason(read_body([place[0], place[1]], step.name.to_s, :association, texts, grouping:), known)
        return reason if reason
      end
      nil
    rescue StandardError, LoadError, SystemStackError => error
      "Active Record cannot give the associations it reads through (#{error.class})"
    end

    # The block the app wrote for an association's scope. Active Record
    # wraps a block that takes no argument in one of its own, which runs
    # the app's with instance_exec, so the place Ruby gives is the wrapper's.
    # @rbs body: untyped
    #: (untyped) -> untyped
    def self.written_scope(body)
      file, = ActiveRecord::Associations::Builder::Association.method(:build_scope).source_location
      return body unless body.is_a?(Proc) && body.source_location&.first == file && body.binding.local_variable_defined?(:scope)

      written = body.binding.local_variable_get(:scope)
      written.is_a?(Proc) ? written : body
    end

    # The reflection, and for a through one the reflections it goes
    # through and the one it takes its records from, each the same way.
    # @rbs reflection: untyped
    #: (untyped) -> Array[untyped]
    def self.steps(reflection)
      return [reflection].compact unless reflection&.through_reflection?

      [reflection, *steps(reflection.through_reflection), *steps(reflection.source_reflection)].uniq
    end

    # The public methods of each scope's block, for the scopes the model
    # answers: its own and those of its superclasses.
    # @rbs klass: untyped
    #: (untyped) -> Array[Hash[Symbol, untyped]]
    def self.scope_extensions(klass)
      found = {} #: Hash[String, Module?]
      Reflect.ancestors_of(klass).reverse_each { SCOPE_EXTENSIONS[_1]&.then { |scopes| found.merge!(scopes) } }
      found.sort.filter_map do |scope, extension|
        next unless extension

        methods = Reflect.ask(extension, :public_instance_methods, false).sort.map { method_fact(_1, false, :public, Reflect.ask(extension, :instance_method, _1)) }
        { scope: scope, defined_methods: methods }
      end
    end

    # The methods a model hands to the target of delegate_missing_to: each
    # public method of the target's class that the model does not answer
    # itself, as Ruby calls method_missing for those only. Only an
    # association to one model names that class; for any other target,
    # untyped says why the model declares none of them.
    # @rbs klass: untyped
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[Hash[Symbol, untyped]]) -> Array[Hash[Symbol, untyped]]
    def self.missing_delegated(klass, untyped)
      owner = Reflect.ancestors_of(klass).find { MISSING_TARGETS.key?(_1) } or return []
      target = MISSING_TARGETS.fetch(owner)
      reflection = klass.reflect_on_association(target.to_sym)
      one = !(reflection.nil? || reflection.polymorphic? || reflection.collection?)
      other = loaded_class(reflection) if one
      if other.nil?
        untyped << { subject: "delegate_missing_to #{target}",
                     reason: "the target is #{one ? "an association whose class cannot be loaded" : "not an association to one model"}, so sigfactory cannot know the methods the model hands it and checks no call to one",
                     fix: "declare the methods #{klass.name} hands to #{target} in a signature file under sig/" }
        return []
      end

      # Rails defines the attribute methods on first use; both sides need
      # theirs to say which methods reach method_missing.
      [klass, other].each(&:define_attribute_methods)
      (Reflect.ask(other, :public_instance_methods) - Reflect.ask(klass, :public_instance_methods)).sort.map do |name|
        method_fact(name, false, :public, Reflect.ask(other, :instance_method, name))
      end
    end

    # Whether a file outside the app's own directories defines the method.
    # @rbs method: untyped
    # @rbs dirs: Array[String]
    #: (untyped, Array[String]) -> bool
    def self.outside?(method, dirs)
      file = method.source_location&.first
      real = file && real(file)
      !real.nil? && dirs.none? { real.start_with?("#{_1}/") }
    end

    # The classes the types of the models' attributes name, such as
    # ActiveSupport::TimeWithZone for a time in the app's zone. Where no
    # signature declares one, it is read as any class outside the app that
    # the app leans on, so the type sigfactory writes names a class that
    # something declares.
    # @rbs models: Array[Hash[Symbol, untyped]]
    #: (Array[Hash[Symbol, untyped]]) -> Array[String]
    def self.value_classes(models)
      types = models.flat_map { _1[:attributes] + _1[:virtual_attributes] }.flat_map { [_1[:reads], _1[:writes]] }.compact
      types.flat_map { |type| type.scan(/::([A-Z]\w*(?:::[A-Z]\w*)*)/).flatten }.uniq.sort
    end

    # A method as the facts hold it.
    # @rbs name: Symbol | String
    # @rbs singleton: bool
    # @rbs visibility: Symbol | String
    # @rbs method: untyped
    #: (Symbol | String, bool, Symbol | String, untyped) -> Hash[Symbol, untyped]
    def self.method_fact(name, singleton, visibility, method)
      parameters = method.parameters.map { |kind, parameter| parameter ? [kind.to_s, parameter.to_s] : [kind.to_s] }
      { name: name.to_s, singleton: singleton, visibility: visibility.to_s, parameters: parameters }
    end

    # Methods a model answers that no column or association declares a type
    # for: the keys of a store and Active Storage attachments. They are
    # written untyped so a call to one is not reported as a missing method.
    # @rbs klass: untyped
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[Hash[Symbol, untyped]]) -> Array[String]
    def self.accessors(klass, untyped)
      stored = klass.stored_attributes.flat_map do |store, keys|
        keys.map do |key|
          untyped << { subject: "store accessor #{key}", reason: "the store #{store} declares no type for its keys", fix: nil }
          key.to_s
        end
      end
      # An app without Active Storage loaded has no attachment_reflections.
      attached = klass.try(:attachment_reflections)&.keys&.map(&:to_s) || [] #: Array[String]
      attached.each do |name|
        untyped << { subject: "attachment #{name}", reason: "Active Storage's models are outside app/models, so sigfactory reads none of them", fix: nil }
      end
      (stored + attached).uniq.sort
    end

    # @rbs klass: untyped
    # @rbs column: untyped
    # @rbs keys: Array[String]
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    # @rbs made: Hash[String, Integer]
    #: (untyped, untyped, Array[String], Array[Hash[Symbol, untyped]], Hash[String, Integer]) -> Hash[Symbol, untyped]
    def self.attribute(klass, column, keys, untyped, made)
      name = column.name
      type = unwrap(klass.attribute_types.fetch(name))
      type_name = type.class.name.to_s
      # A record read from the database has its key, so a key column reads as present.
      row = { name: name, null: column.null && !keys.include?(name), reads: nil, writes: nil, type: type_name } #: Hash[Symbol, untyped]
      unless name.match?(KEYWORD)
        untyped << { subject: "keyword #{name}", reason: "RBS cannot spell the name as a keyword, so conditions and assignments leave it out", fix: nil }
      end
      shown = normalized(klass.attribute_types.fetch(name), column.null)
      row[:null] ||= shown == :nilable
      if (reason = displaced_reader(klass, name, made))
        row[:untyped] = reason
        untyped << { subject: "attribute #{name}", reason: reason, fix: nil }
      elsif shown.is_a?(String)
        row[:untyped] = shown
        untyped << { subject: "attribute #{name}", reason: shown, fix: nil }
      elsif type_name == ENUM_TYPE
        labels = klass.defined_enums.fetch(name).keys
        # An explicit enum default replaces the current attribute but
        # Rails keeps the original database default for dirty tracking.
        options = ancestors_of(klass).lazy.filter_map { ENUM_OPTIONS.dig(_1, name) }.first
        if options&.key?(:default) && !column.is_a?(Virtual) && !column.default.nil?
          case column.type
          when :integer, :bigint then row[:original] = "::Integer"
          when :string, :text then row[:original] = "::String" unless labels.include?(column.default)
          else row[:original] = "untyped"
          end
        end
        # With `validate:` the writer raises for no value, and the reader
        # gives back what it was handed until the record is read again.
        if type.instance_variable_defined?(:@_raise_on_invalid_values) && !type.instance_variable_get(:@_raise_on_invalid_values)
          row[:untyped] = "its enum has `validate:`, so it keeps any value that a caller assigns"
          untyped << { subject: "attribute #{name}", reason: row[:untyped], fix: nil }
        end
        # What the column of a row reads as, whatever a caller assigns.
        row[:reads] = labels.map(&:inspect).join(" | ")
        row[:writes] = (labels.map(&:inspect) + labels.map { _1.to_sym.inspect }).join(" | ")
      elsif (declared = DECLARED.fetch(type_name, nil))
        spelled = declared.call(type)
        row[:reads] = spell(spelled.fetch(:reads))
        row[:writes] = spell(spelled.fetch(:writes))
      elsif type_name == TIME_ZONE_CONVERTER && ZONED.include?(type.__getobj__.class.name)
        row[:reads], row[:writes] = IN_ZONE
        row[:writes] += " | ::Date" if DATED.include?(type.__getobj__.class.name)
      elsif type_name == DECIMAL && type.scale && !type.scale.is_a?(Integer)
        row[:untyped] = "its scale is #{type.scale.inspect}, and only an Integer says what its cast gives"
        untyped << { subject: "attribute #{name}", reason: row[:untyped], fix: "give attribute :#{name} an Integer as its scale" }
      elsif type_name == DECIMAL && type.scale && !type.scale.positive?
        # Its cast rounds to the scale, and BigDecimal#round gives an Integer
        # for a scale of 0 or below.
        row[:reads], row[:writes] = ["::Integer", BUILT_IN.fetch(DECIMAL).last]
      elsif (built_in = BUILT_IN.fetch(type_name, nil))
        row[:reads], row[:writes] = built_in
      elsif rich_text?(klass.attribute_types.fetch(name))
        row[:reads] = RICH_TEXT_CONTENT
      else
        reason = SHAPELESS.fetch(type_name, nil)
        fix = if reason
          # A serialized column's coder, such as a store's, is what reads it;
          # a type class of its own would replace the coder.
          unless type_name == "ActiveRecord::Type::Serialized"
            "give the attribute a type class of its own (attribute :#{name}, YourType.new), then declare it in config/sigfactory.rb"
          end
        else
          reason = "#{type_name} is a type sigfactory does not know"
          "add to config/sigfactory.rb: Sigfactory.attribute_type #{type_name.inspect}, reads: <class a read returns>, writes: [<classes an assignment accepts>]"
        end
        row[:untyped] = reason
        untyped << { subject: "attribute #{name}", reason: reason, fix: fix }
      end
      row
    end

    # What a column reads whose coder is Action Text's content, as the body
    # of a rich text is: its load gives a content, or nil for no value.
    RICH_TEXT_CONTENT = "::ActionText::Content" #: String

    # Whether the type is a serialized column that Action Text's own load
    # reads, encrypted or not. A normalized one is left out, since the app's
    # block may make another value of the content. Signatures asks for the rest of what this stands on
    # (Signatures.loaded).
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.rich_text?(type)
      type = type.cast_type if type.class.name == "ActiveRecord::Encryption::EncryptedAttributeType"
      return false unless type.class.name == "ActiveRecord::Type::Serialized" && Object.const_defined?(:ActionText)

      content = Object.const_get("ActionText::Content") #: untyped
      content.equal?(type.coder) && Reflect.ask(content, :method, :load).owner.equal?(Object.const_get("ActionText::Serialization::ClassMethods"))
    rescue NameError
      false
    end

    # Why the methods Rails makes for an attribute give something else than
    # its value in the attribute's type, nil when they give that. Rails makes
    # each from a pattern and a name, and another pair may give the same
    # method: an alias of another attribute with this name, or `total_was` of
    # the attribute total beside a column total_was, where the order of the
    # two decides. Each reader calls _read_attribute on self, which the
    # model, a model below it, or a module of theirs may answer.
    # @rbs klass: untyped
    # @rbs name: String
    # @rbs made: Hash[String, Integer]
    #: (untyped, String, Hash[String, Integer]) -> String?
    def self.displaced_reader(klass, name, made)
      twice = klass.attribute_method_patterns.map { _1.method_name(name).to_s }.find { made.fetch(_1, 0) > 1 }
      return "Rails makes #{twice} for another attribute or alias too" if twice

      [klass, *klass.descendants].each do |model|
        owner = model.instance_method(:_read_attribute).owner
        return "#{owner.name || model.name} answers _read_attribute, which Rails calls to read it" unless owner.name == "ActiveRecord::AttributeMethods::Read"
      end
      nil
    end

    # The types whose cast hands the value to a block of the app's.
    NORMALIZED = WRAPPERS.grep(/Normalization/).freeze #: Array[String]

    # What the blocks of `normalizes` say of what a column reads: nil where it
    # has none, :shown where each gives a String for the String it is handed
    # (Normalizers), :nilable where one may give nil too, and else why the
    # value may be of any class.
    # @rbs type: untyped
    # @rbs null: bool
    #: (untyped, bool) -> (String | Symbol)?
    def self.normalized(type, null)
      answers = [] #: Array[String | Symbol]
      while WRAPPERS.include?(type.class.name)
        answers << normalizer(type, null) if NORMALIZED.include?(type.class.name)
        type = type.cast_type
      end
      return nil if answers.empty?
      return "its values go through a block of normalizes, which sigfactory reads for text alone" unless BUILT_IN.fetch(type.class.name.to_s, []).first == "::String"

      answers.grep(String).first || (answers.include?(:nilable) ? :nilable : :shown)
    end

    # @rbs type: untyped
    # @rbs null: bool
    #: (untyped, bool) -> (String | Symbol)
    def self.normalizer(type, null)
      block = type.normalizer
      # A Proc may have a `call` of its own.
      file, line = block.source_location if block.instance_of?(Proc) && Reflect.ask(block, :method, :call).owner.equal?(Proc)
      return "sigfactory cannot read what the object of its normalizes gives" unless file && line && File.file?(file)

      require_relative "normalizers"
      place = "#{file.delete_prefix("#{Rails.root}/")}:#{line}"
      reading = Normalizers.read(Inputs.text(file), line, handed_nil: null && type.normalize_nil?)
      return "the block of normalizes at #{place} is not shown to give a String" unless reading

      other = reading.calls.find { !own_text?(_1) }
      return "the block of normalizes at #{place} calls #{other}, which is not Ruby's or Active Support's own" if other

      reading.nilable ? :nilable : :shown
    end

    # Whether a String answers the method with Ruby's own or Active Support's.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def self.own_text?(name)
      file, = Reflect.ask(String, :instance_method, name).source_location
      support = Gem.loaded_specs["activesupport"]&.full_gem_path
      file.nil? || file.start_with?("<internal:") || (!support.nil? && file.start_with?("#{support}/"))
    rescue NameError
      false
    end

    # @rbs type: untyped
    #: (untyped) -> untyped
    def self.unwrap(type)
      type = type.cast_type while WRAPPERS.include?(type.class.name)
      type
    end

    # A class, an RBS type string, or an array of either, as one RBS type.
    # @rbs value: untyped
    #: (untyped) -> String
    def self.spell(value)
      case value
      when Module then "::#{value.name}"
      when String then value
      when Array then value.map { spell(_1) }.join(" | ")
      else raise ArgumentError, "config/sigfactory.rb: #{value.inspect} is neither a class nor an RBS type"
      end
    end

    # @rbs klass: untyped
    # @rbs models: Array[untyped]
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[untyped], Array[Hash[Symbol, untyped]]) -> Array[Hash[Symbol, untyped]]
    def self.associations(klass, models, untyped)
      reflections = klass.reflect_on_all_associations
      # One read of the table's foreign keys serves each belongs_to of the
      # model, and a model with none asks the database nothing.
      checked = [] #: Array[[String, String, String]]
      checked = checked_references(klass) if reflections.any? { _1.macro == :belongs_to }
      reflections.map { association(klass, _1, models, untyped, checked) }
    end

    # The foreign keys of the model's table that the database checks for
    # every row, each as the column, the table it names, and the key
    # there. One that was added with no validation, or that waits for the
    # end of the transaction, can stand beside a row that names no target,
    # and one of several columns is no single key, so those are left out.
    # A database with no foreign keys, or one that cannot list them, gives
    # none.
    # @rbs klass: untyped
    #: (untyped) -> Array[[String, String, String]]
    def self.checked_references(klass)
      keys = SchemaFile.foreign_keys(klass.connection_pool, klass.table_name) ||
             klass.connection_pool.with_connection do |connection|
               connection.foreign_keys(klass.table_name) if connection.supports_foreign_keys?
             end #: Array[untyped]?
      (keys || []).filter_map do |key|
        next unless key.column.is_a?(String) && key.primary_key.is_a?(String)
        next unless key.validated? && !key.deferrable

        [key.column, key.to_table.to_s, key.primary_key]
      end
    rescue NotImplementedError
      []
    end

    # Whether a saved record of the model always reads a record through a
    # belongs_to. The database refuses a row whose key is NULL or names no
    # row of the target's table, so the row is there, and the reader finds
    # it when nothing narrows the read: no scope on the association, no
    # default scope on the target, and no type condition, which a subclass
    # that shares its parent's table adds. optional: is not asked, because
    # the database refuses the row either way. A record whose row is not
    # written yet reads nil, and Signatures gives that state its own type.
    # @rbs klass: untyped
    # @rbs reflection: untyped
    # @rbs target: String?
    # @rbs checked: Array[[String, String, String]]
    #: (untyped, untyped, String?, Array[[String, String, String]]) -> bool
    def self.held?(klass, reflection, target, checked)
      return false unless checked_key?(klass, reflection, target, checked)

      !klass.columns_hash[reflection.foreign_key].null
    end

    # Whether a record that a query of the model just loaded reads a record
    # through a belongs_to wherever its key is there: what held? asks but for
    # the NULL, which the code tests itself. A callback that runs while the
    # record loads may write the key, on the model or on a class below it.
    # @rbs klass: untyped
    # @rbs reflection: untyped
    # @rbs target: String?
    # @rbs checked: Array[[String, String, String]]
    #: (untyped, untyped, String?, Array[[String, String, String]]) -> bool
    def self.keyed?(klass, reflection, target, checked)
      return false unless checked_key?(klass, reflection, target, checked)

      [klass, *klass.descendants].all? { _1._initialize_callbacks.empty? && _1._find_callbacks.empty? }
    end

    # Whether a key of a belongs_to that is not NULL always names a row that
    # the reader finds.
    # @rbs klass: untyped
    # @rbs reflection: untyped
    # @rbs target: String?
    # @rbs checked: Array[[String, String, String]]
    #: (untyped, untyped, String?, Array[[String, String, String]]) -> bool
    def self.checked_key?(klass, reflection, target, checked)
      return false unless reflection.macro == :belongs_to && target && reflection.scope.nil?

      key = reflection.foreign_key
      return false unless key.is_a?(String)

      return false if klass.columns_hash[key].nil?

      other = reflection.klass
      return false if other.finder_needs_type_condition? || default_scoped?(other)
      # A table of another database can share the name of one here.
      return false unless other.connection_specification_name == klass.connection_specification_name

      # The key the reader looks the target up by. association_primary_key
      # gives the same, and raises where the target has no key.
      read = (reflection.options[:primary_key] || other.primary_key).to_s
      checked.include?([key, other.table_name, read])
    end

    # What Active Record's build_default_scope asks: a scope that a macro,
    # a concern, a parent class, or a gem added, or a default_scope class
    # method that is not Active Record's own.
    # @rbs klass: untyped
    #: (untyped) -> bool
    def self.default_scoped?(klass)
      klass.default_scopes.any? || !ActiveRecord::Base.is_a?(Reflect.ask(klass, :method, :default_scope).owner)
    end

    # @rbs klass: untyped
    # @rbs reflection: untyped
    # @rbs models: Array[untyped]
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    # @rbs checked: Array[[String, String, String]]
    #: (untyped, untyped, Array[untyped], Array[Hash[Symbol, untyped]], Array[[String, String, String]]) -> Hash[Symbol, untyped]
    def self.association(klass, reflection, models, untyped, checked)
      name = reflection.name.to_s
      broken = broken_through(klass, reflection)
      untyped << { subject: "association #{name}", reason: broken, fix: "name an association of #{klass.name} in through:, and in source: one of the model it holds" } if broken
      target = broken ? nil : target_of(reflection, models, untyped)
      collection = reflection.collection?
      if collection && reflection.options[:disable_joins] && target
        untyped << { subject: "association #{name}", reason: "it has disable_joins, so its queries, and #{target}'s own inside its scoping, " \
                                                               "give a relation of a class the signatures do not name, or an array after limit", fix: nil }
      end
      # A broken through association has no source, so no foreign key.
      foreign_key = broken ? [] : foreign_key_of(reflection) #: untyped
      {
        name: name,
        macro: reflection.macro.to_s,
        model: target,
        foreign_key: foreign_key.is_a?(Array) ? foreign_key.map(&:to_s) : foreign_key.to_s,
        optional: optional?(klass, reflection),
        scoped: !reflection.scope.nil?,
        defaulted: reflection.options[:default].is_a?(Proc),
        held: held?(klass, reflection, target, checked),
        keyed: keyed?(klass, reflection, target, checked),
        collection: collection,
        # A loaded collection whose macro names inverse_of finds by a scan of
        # its records (CollectionAssociation#find), which Signatures reads.
        inverse_of: collection && reflection.options[:inverse_of] ? true : false,
        # Rails defines build_ and create_ for a belongs_to or has_one only
        # unless it is polymorphic (Builder::SingularAssociation).
        polymorphic: reflection.polymorphic? ? true : false,
        # A collection with disable_joins reads through a scope that
        # DisableJoinsAssociationScope builds, a plain relation or a
        # DisableJoinsAssociationRelation, never the association relation.
        disable_joins: collection && reflection.options[:disable_joins] ? true : false,
        ids: collection ? "#{name.singularize}_ids" : nil,
        extensions: extensions(reflection, untyped),
        extended: reflection.extensions.any? { !adds_names?(_1, models) }
      }
    end

    # Why a through association cannot load, or nil. Rails boots with one that
    # names no association of the model, or none of the model it goes through,
    # and defines its reader, which raises when it is called. So the
    # association is kept with an untyped target. Its foreign key is the one
    # of the association it takes its records from, so a source that is
    # broken itself, or that leads back here, breaks it too.
    # @rbs klass: untyped
    # @rbs reflection: untyped
    # @rbs seen: Array[untyped] -- the associations on the way here
    #: (untyped, untyped, ?Array[untyped]) -> String?
    def self.broken_through(klass, reflection, seen = [])
      return nil unless reflection.through_reflection?

      through = reflection.options[:through]
      return "it goes through #{through}, which #{klass.name} does not define, so Rails raises when it is read" unless reflection.through_reflection

      begin
        source = reflection.source_reflection
      rescue StandardError, LoadError, SystemStackError => error
        # The class of the association between has no name that loads, or is
        # any class, or has two associations that the name may mean.
        return "it goes through #{through}, and Rails cannot say which association there holds its records (#{error.class})"
      end
      return "it goes through #{through}, whose model has no association that holds its records, so Rails raises when it is read" unless source

      way = [*seen, reflection]
      return "it goes through #{through}, and its records lead back to itself, so Rails raises when it is read" if way.include?(source)

      broken_through(source.active_record, source, way)&.then { "it takes its records from #{source.name} of #{source.active_record.name}: #{_1}" }
    end

    # The modules an association's proxy extends: the extend option's and
    # the one Rails names for the association's block. One with no name
    # RBS can write is left out, with the reason.
    # @rbs reflection: untyped
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[Hash[Symbol, untyped]]) -> Array[String]
    def self.extensions(reflection, untyped)
      reflection.extensions.filter_map do |mod|
        next Namespaces::MODULE_NAME.bind_call(mod) if public_constant?(mod)

        untyped << { subject: "association #{reflection.name}", reason: "it extends a module with no name, so its proxy answers none of that module's methods", fix: "name the module with a constant" }
        nil
      end
    end

    # Whether the module that a proxy extends does nothing but add names:
    # no relation and no model answers one of them, no module stands behind
    # it, and nothing on the module itself runs as it extends an object. A
    # merge copies the module to the other relation, which then answers
    # each of its own names as before.
    # @rbs mod: untyped
    # @rbs models: Array[untyped]
    #: (untyped, Array[untyped]) -> bool
    def self.adds_names?(mod, models)
      own = Object.instance_method(:singleton_class).bind_call(mod) #: untyped
      return false unless ancestors_of(mod) == [mod] && %i[extended extend_object].all? { ask(own, :instance_method, _1).owner == Module }

      relations = %w[ActiveRecord::Relation ActiveRecord::AssociationRelation ActiveRecord::Associations::CollectionProxy].map { Object.const_get(_1) }
      answering = relations + models.map { Object.instance_method(:singleton_class).bind_call(_1) }
      (ask(mod, :instance_methods) + ask(mod, :private_instance_methods)).none? do |name|
        answering.any? { ask(_1, :method_defined?, name) || ask(_1, :private_method_defined?, name) }
      end
    end

    # The model an association holds, or nil when it holds one sigfactory
    # cannot name, with the reason recorded.
    # @rbs reflection: untyped
    # @rbs models: Array[untyped]
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[untyped], Array[Hash[Symbol, untyped]]) -> String?
    def self.target_of(reflection, models, untyped)
      subject = "association #{reflection.name}"
      if reflection.polymorphic?
        untyped << { subject: subject, reason: "a polymorphic association can hold a record of any model", fix: nil }
        return nil
      end
      target = reflection.klass
      return target.name if models.include?(target)

      untyped << { subject: subject, reason: "#{target.name} is not a model sigfactory reads (it is abstract, has no table, or is a gem's that no signature declares)", fix: nil }
      nil
    rescue NameError => e
      untyped << { subject: subject, reason: "its class cannot be loaded: #{e.message}", fix: nil }
      nil
    end

    # @rbs klass: untyped
    # @rbs reflection: untyped
    #: (untyped, untyped) -> bool
    def self.optional?(klass, reflection)
      return reflection.macro == :has_one unless reflection.macro == :belongs_to

      options = reflection.options
      return options[:optional] ? true : false if options.key?(:optional)
      return !options[:required] if options.key?(:required)

      !klass.belongs_to_required_by_default
    end

    # @rbs klass: untyped
    # @rbs untyped: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[Hash[Symbol, untyped]]) -> Array[Hash[Symbol, untyped]]
    def self.enums(klass, untyped)
      klass.defined_enums.filter_map do |name, mapping|
        options = Reflect.ancestors_of(klass).lazy.filter_map { ENUM_OPTIONS.dig(_1, name) }.first
        unless options
          untyped << { subject: "enum #{name}", reason: "sigfactory did not see a call of Rails' own `enum` for it, so it does not know the options", fix: nil }
          next
        end
        {
          attribute: name,
          plural: name.pluralize,
          values: mapping.keys,
          prefix: affix(options[:prefix], name),
          suffix: affix(options[:suffix], name),
          scopes: options.fetch(:scopes, true) ? true : false,
          instance_methods: options.fetch(:instance_methods, true) ? true : false
        }.tap { |enum| enum[:shared] = true if enum[:instance_methods] && shared_enum?(klass, enum) }
      end
    end

    # Reads every class and module the app's own code defines, with what a
    # skeleton signature needs: its shape, not its types. A constant is the
    # app's when an autoloader loads it from one of the app's directories, or
    # when it is a public constant of one of those that names a class or
    # module by its own path, such as Order::Id or a concern's ClassMethods.
    # A method is the app's when its source location is one of the files
    # under those directories.
    class Namespaces
      # @rbs @given_back: String?
      # @rbs @files: Set[String]
      # @rbs @partial: Set[String]
      # @rbs @dirs: Array[String]
      # @rbs @read: Hash[String, untyped]
      # @rbs @beside_constants: Hash[String, Array[String]]?
      # @rbs @held_elements: Hash[String, Array[String]]?
      # @rbs @root: String
      # @rbs @real: Hash[String, String?]
      # @rbs @classes: Array[untyped]
      # @rbs @shipped_dirs: Array[String]?
      # @rbs @url_helpers: Hash[String, untyped]
      # @rbs @paths: untyped
      # @rbs @expected: Set[String]?
      # @rbs @gems: Array[[String, String]]?
      # @rbs @helpers: Set[untyped]?

      VISIBILITIES = %i[public protected private].freeze #: Array[Symbol]

      MODULE_NAME = Module.instance_method(:name) #: UnboundMethod

      # The self of a helper module, which Rails mixes into every view.
      VIEW = "ActionView::Base" #: String

      # partial names the classes and modules that only the app's own
      # signature files declare.
      # @rbs root: String
      # @rbs roots: Array[String]
      # @rbs partial: Set[String]
      def initialize(root, roots, partial = Set.new) #: void
        @partial = partial
        @files = roots.flat_map { |dir| Dir.glob("#{dir}/**/*.rb", base: root).filter_map { Reflect.real(File.join(root, _1)) } }.to_set #: Set[String]
        @dirs = roots.map { File.join(root, _1) } #: Array[String]
        @root = root
        @real = {} #: Hash[String, String?]
        @route_extensions = []
        @read = {} #: Hash[String, untyped]
        @classes = ObjectSpace.each_object(Class).to_a #: Array[untyped]
        routes = Rails.application.routes
        # The modules Rails includes for the named routes: a controller's
        # answers _path and _url helpers, a mailer's only _url ones. An
        # engine's controller has the engine's, but main_app all the same.
        # Each module that `routes.url_helpers` gave holds this one. Drawing
        # the routes again gives a new module and leaves this one.
        @paths = routes.named_routes.path_helpers_module #: untyped
        @url_helpers = { "paths" => routes.url_helpers(true), "urls" => routes.url_helpers(false), "mounted" => routes.mounted_helpers } #: Hash[String, untyped]
      end

      #: () -> Array[Hash[Symbol, untyped]]
      def read
        @route_extensions.clear
        found = @read = {} #: Hash[String, untyped]
        queue = tops
        while (mod = queue.shift)
          name = MODULE_NAME.bind_call(mod)
          next if name.nil? || found.key?(name)

          found[name] = mod
          @route_extensions << name if mod.singleton_class.include?(@paths)
          queue.concat(nested(mod))
        end
        found.sort_by(&:first).map { |_, mod| namespace(mod) }
      end

      # The module has no Ruby name. Keep its hosts so the text can
      # distinguish an explicit mixin from one inherited through a parent.
      attr_reader :route_extensions #: Array[String]

      # The constants the app's files set at the top whose value is not a
      # class or module, such as a list in a model's file or a string in an
      # initializer. Their values come from running the app's code, so each
      # is written untyped. Only the files every process of the app loads
      # count: bin/rails sets APP_PATH, and a test run that does not start
      # there has none.
      #: () -> Array[String]
      def values
        config = File.join(@root, "config/")
        Object.constants.sort.filter_map do |constant|
          next if Object.autoload?(constant)

          name = constant.to_s
          file, = Object.const_source_location(name)
          next unless own_file?(file) || (file && real(file)&.start_with?(config))

          name unless Reflect.module?(Object.const_get(name))
        rescue StandardError, ScriptError
          nil
        end
      end

      # The constants at the top, among the first names of the paths given,
      # that a gem of the app gave a value that is not a class or module, as
      # a gem that reads settings from files does with
      # `Object.const_set(name, settings)` while the app boots. No text says
      # the name, so only the booted app can. A constant that Ruby, or the
      # file that started this process, set is left out: APP_PATH is there
      # under bin/rails alone. So is one that is not loaded yet, since asking
      # for it would run its file, and the old name of a constant with a new
      # one, which untyped_constants holds.
      # @rbs paths: Array[String]
      #: (Array[String]) -> Array[String]
      def library_values(paths)
        gems = Gem.loaded_specs.each_value.filter_map { real(_1.full_gem_path) }.reject { "#{@root}/".start_with?("#{_1}/") }
        paths.filter_map { _1.delete_prefix("::").split("::").first }.uniq.select do |name|
          next false if Object.autoload?(name) || !Object.const_defined?(name, false)

          file = real(Object.const_source_location(name, false)&.first.to_s) or next false
          next false unless gems.any? { file.start_with?("#{_1}/") }

          value = Object.const_get(name, false)
          !Reflect.module?(value) && !Reflect.stands_in?(value)
        rescue StandardError, ScriptError
          false
        end
      end

      # The classes whose value a literal, or a call on one, writes.
      PLAIN = [Integer, Float, String, Symbol, Regexp, Range, Array, Hash, Set, Pathname, TrueClass, FalseClass].freeze #: Array[Class]
      # What the types of a literal stand on: Ruby's own, not a gem's.
      LITERAL_METHODS = { Array => %i[freeze + -], Hash => %i[freeze merge keys values], String => %i[freeze], Integer => %i[+ - *], Float => %i[+ - *] }.freeze #: Hash[Class, Array[Symbol]]

      # The constants the app's files set in the classes and modules read,
      # by path, with the class of the value, where it has no method of its
      # own and is one of PLAIN, a Duration, or of a class that Ruby's own
      # `new` makes. One is left out where a read that can find it
      # can find a constant of the name from outside the app's files too: a
      # read before the app's assignment runs, or after a later mixin, could
      # give that one. So is a name that holds a value of another class in
      # the app's own files, wherever that is, and every name where a class
      # read, or one around it, answers const_missing itself.
      #: () -> Hash[String, String]
      def held_constants
        none = {} #: Hash[String, String]
        return none unless LITERAL_METHODS.all? { |owner, names| names.all? { Reflect.ask(owner, :instance_method, _1).source_location.nil? } }

        around = @read.keys.flat_map { |name| parts = name.split("::"); (1..parts.size).map { parts.take(_1).join("::") } }.uniq.filter_map { lookup(_1) }
        ask = Kernel.instance_method(:method)
        return none unless around.all? { |mod| Reflect.same?((missing = ask.bind_call(mod, :const_missing)).owner, Module) && missing.source_location.nil? }

        duration = lookup("ActiveSupport::Duration")
        # A module tells no list of its private constants, so the texts give
        # the names.
        hidden = Subclasses.texts.flat_map { |text| text.b.scan(/\bprivate_constant\b.*/n).flat_map { |line| line.to_s.scan(/:([A-Z]\w*)/n).flatten.map(&:to_sym) } }.uniq
        found = {} #: Hash[String, [Symbol, String]]
        inside = {} #: Hash[String, Array[String]]
        @read.each do |path, mod|
          loadable(mod, hidden).each do |name, value|
            kind = Kernel.instance_method(:class).bind_call(value)
            next unless PLAIN.include?(kind) || Reflect.same?(kind, duration) || made_plainly?(kind)
            next unless Kernel.instance_method(:singleton_methods).bind_call(value).empty?

            next unless app_constant?(mod, name)

            found["#{path}::#{name}"] = [name, kind.name.to_s]
            inside["#{path}::#{name}"] = element_classes(value, kind)
          end
        end
        kinds = found.values.group_by(&:first).transform_values { |all| all.map(&:last).uniq }
        defined = Module.instance_method(:const_defined?)
        mixed = Set.new #: Set[Symbol]
        holders = {} #: Hash[Symbol, Array[untyped]]
        every = Reflect.modules
        every.each do |mod|
          kinds.each_key do |name|
            next unless defined.bind_call(mod, name, false)

            if !app_constant?(mod, name) then (holders[name] ||= []) << mod
            elsif kinds[name] != [kind_of(mod, name)] then mixed << name
            end
          end
        end
        kept = found.reject { |_, (name, _)| mixed.include?(name) }
        found_with = reached_with(kept.transform_values(&:first), holders, every)
        kept = kept.reject { |path, _| found_with.include?(path) }.sort.to_h
        @beside_constants = kept.filter_map { |path, (name, _)| (all = holders[name]) && [path, mixable([*all, @read.fetch(path.rpartition("::").first)], every)] }.to_h
        @held_elements = inside.slice(*kept.keys).reject { |_, classes| classes.empty? }
        kept.transform_values(&:last)
      end

      # The classes of the objects that a list or a table holds, where Ruby's
      # own `new` makes such an object, and each class or module it holds, as
      # `singleton(Shop)`. A plain value is left out: the text says its class.
      # @rbs value: untyped
      # @rbs kind: untyped
      #: (untyped, untyped) -> Array[String]
      def element_classes(value, kind)
        none = [] #: Array[String]
        return none unless Reflect.same?(kind, Array) || Reflect.same?(kind, Hash)

        given = Reflect.same?(kind, Hash) ? Hash.instance_method(:values).bind_call(value) : value
        ask = Kernel.instance_method(:class)
        given.filter_map do |each|
          of = ask.bind_call(each)
          if Module === each
            name = MODULE_NAME.bind_call(each)
            "singleton(#{name})" if name && Reflect.same?(lookup(name), each)
          elsif !PLAIN.include?(of) && made_plainly?(of)
            MODULE_NAME.bind_call(of).to_s
          end
        end.uniq.sort
      end

      # Whether each object of the class that a call of `new` gives is one of
      # that very class: `new` is Ruby's own. A text has a `new` of its own, also
      # Ruby's, and one marked as safe is made by its class too.
      #
      # A class with a `coerce` or a `method_missing` of its own is left out:
      # its object stands in for another, as a Duration does for its number in
      # `Time.now - 5.minutes`, and signatures have no word for that. Only the
      # sums of a Duration are known (DurationSums), so it is asked by name.
      # @rbs kind: untyped
      #: (untyped) -> bool
      def made_plainly?(kind)
        name = MODULE_NAME.bind_call(kind)
        return false if name.nil? || Reflect.ask(kind, :<=, Module) || !Reflect.same?(lookup(name), kind)
        return false if Reflect.ask(kind, :method_defined?, :coerce) || !Reflect.same?(Reflect.ask(kind, :instance_method, :method_missing).owner, BasicObject)

        found = Kernel.instance_method(:method).bind_call(kind, :new)
        Reflect.same?(found.owner, Class) || (name == "ActiveSupport::SafeBuffer" && found.source_location.nil?)
      rescue NameError
        # Ruby takes `new` away from the classes of `nil` and `Encoding::UTF_8`.
        false
      end

      # For each of the held constants whose name a module outside the app's
      # files holds too, by path, the last names of the modules that bring
      # one of the two to what mixes them in. No read in a class of the
      # booted app finds both now, and a mixin that runs after the boot may
      # change that.
      #: () -> Hash[String, Array[String]]
      def beside_constants
        held_constants unless @beside_constants
        @beside_constants || {}
      end

      # What element_classes gives for each of the held constants, by path.
      #: () -> Hash[String, Array[String]]
      def held_elements
        held_constants unless @held_elements
        @held_elements || {}
      end

      # The paths, of these with the name each ends with, whose constant some
      # read finds from a place where it finds a holder of the name too. Ruby
      # looks for a name in the classes and modules around the read, in the
      # ancestors of the innermost, which `class << self` makes its singleton
      # class, and in Object; a read of `Shop::LIMIT` in the ancestors of
      # Shop. The order does not count, since the app's assignment may not
      # have run.
      # @rbs paths: Hash[String, Symbol]
      # @rbs holders: Hash[Symbol, Array[untyped]]
      # @rbs every: Array[untyped]
      #: (Hash[String, Symbol], Hash[Symbol, Array[untyped]], Array[untyped]) -> Set[String]
      def reached_with(paths, holders, every)
        both = Set.new #: Set[String]
        owners = {} #: Hash[untyped, Array[[String, Symbol]]]
        owners.compare_by_identity
        paths.each do |path, name|
          (owners[@read.fetch(path.rpartition("::").first)] ||= []) << [path, name] if holders.key?(name)
        end
        return both if owners.empty?

        beside = {} #: Hash[untyped, Array[Symbol]]
        beside.compare_by_identity
        owners.each_value { |held| held.each { |_, name| holders.fetch(name).each { |mod| (beside[mod] ||= []) << name } } }
        top = Object.ancestors
        above = Module.instance_method(:ancestors)
        single = Kernel.instance_method(:singleton_class)
        own = {} #: Hash[untyped, bool]
        own.compare_by_identity
        @read.each_value { own[_1] = true }
        every.each do |mod|
          found = [*above.bind_call(mod), *above.bind_call(single.bind_call(mod))]
          # Only a class of the app's own stands in the name of another.
          next unless own.key?(mod) || found.any? { owners.key?(_1) }

          found.concat(around(mod), top)
          held = found.flat_map { owners.fetch(_1, []) }
          next if held.empty?

          names = found.flat_map { beside.fetch(_1, []) }
          held.each { |path, name| both << path if names.include?(name) }
        end
        both
      end

      # The classes and modules that the name of this one stands in, itself
      # among them.
      # @rbs mod: untyped
      #: (untyped) -> Array[untyped]
      def around(mod)
        parts = MODULE_NAME.bind_call(mod).to_s.split("::")
        [mod, *(1...parts.size).filter_map { lookup(parts.take(_1).join("::")) }]
      end

      # The last names of these that a class can mix in, and of the
      # modules that have one of them among their ancestors.
      # @rbs holders: Array[untyped]
      # @rbs every: Array[untyped]
      #: (Array[untyped], Array[untyped]) -> Array[String]
      def mixable(holders, every)
        modules = holders.reject { Class === _1 }
        return [] if modules.empty?

        above = Module.instance_method(:ancestors)
        bring = every.select { |mod| !(Class === mod) && above.bind_call(mod).any? { |one| modules.any? { Reflect.same?(_1, one) } } }
        bring.map { MODULE_NAME.bind_call(_1).to_s.split("::").last.to_s }.uniq.sort
      end

      # The class of the value the module's own constant holds, "" for one
      # whose autoload has not run.
      # @rbs mod: untyped
      # @rbs name: Symbol
      #: (untyped, Symbol) -> String
      def kind_of(mod, name)
        return "" if Module.instance_method(:autoload?).bind_call(mod, name, false)

        value = Module.instance_method(:const_get).bind_call(mod, name, false)
        Kernel.instance_method(:class).bind_call(value).name.to_s
      end

      # Which of the app's route helpers a class or module includes.
      # @rbs name: String
      #: (String) -> String?
      def url_helpers_in(name)
        mod = lookup(name) or return
        url_helpers_of(mod)
      end

      # The public methods of a class of a test library that the class
      # defines itself, whatever file wrote them.
      # @rbs klass: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def written_on(klass) = defined_methods([klass], anywhere: true).select { !_1[:singleton] && _1[:visibility] == "public" }

      # @rbs klass: untyped
      #: (untyped) -> String?
      def url_helpers_of(klass) = @url_helpers.find { |_, helpers| Reflect.ask(klass, :include?, helpers) }&.first

      # The classes and modules outside the app's own code that the read
      # ones mix in, descend from, or take as their self type, and in turn
      # theirs and the ones that hold them, leaving out what declared
      # names. Each comes with the library that defines it.
      # named adds the classes and modules the app's code names. A partial
      # one is left in where a library defines it: only the app's own
      # signature files declare it, and they may give a few of its methods.
      # @rbs read: Array[Hash[Symbol, untyped]]
      # @rbs declared: Set[String]
      # @rbs named: Array[String]
      # @rbs prepends: bool
      #: (Array[Hash[Symbol, untyped]], Set[String], ?Array[String], ?prepends: bool) -> Array[Hash[Symbol, untyped]]
      def outside(read, declared, named = [], prepends: false)
        own = read.to_set { _1[:name] }
        queue = read.flat_map { [_1[:superclass], *_1[:includes], *_1[:extends], _1[:self_type]] }.compact + named
        found = {} #: Hash[String, Hash[Symbol, untyped]]
        while (name = queue.shift)
          next if own.include?(name) || (declared.include?(name) && !@partial.include?(name)) || found.key?(name) || app_module?(name, @dirs)

          mod = lookup(name) or next
          next if declared.include?(name) && (library(mod).nil? || made_inside?(name, own))

          described = namespace(mod, outside: true)
          found[name] = { library: library(mod), namespace: described, app_methods: defined_methods([mod], app: true) }
          parts = name.split("::")
          queue.concat([described[:superclass], *described[:includes], *described[:extends]].compact)
          # A test helper can get its assertions from a prepended
          # module that the booted app had no reason to load.
          queue.concat(described[:prepends]) if prepends
          queue.concat((1...parts.size).map { parts.take(_1).join("::") })
        end
        found.sort.map(&:last)
      end

      # Whether a library made the class or module inside a class of the
      # app's or inside a model, as Active Record makes a model's relation
      # and the modules of its attribute methods. What such a one holds is
      # written on the class it was made for.
      # @rbs name: String
      # @rbs own: Set[String]
      #: (String, Set[String]) -> bool
      def made_inside?(name, own)
        outer = name.rpartition("::").first
        return false if outer.empty?

        holder = lookup(outer)
        own.include?(outer) || (holder.is_a?(Class) && holder < ActiveRecord::Base)
      end

      # The library classes the app's classes stand on, and the view its
      # helpers run in, each with the modules a gem mixes into it that no
      # signature declares, such as a pagination gem's controller methods
      # in ActionController::Base, and the library classes the app mixes a
      # module of its own into: Ruby shows them among the class's own
      # mixins, and the library's signatures cannot know them. The classes
      # and modules of Ruby's own come with them, whatever the app stands
      # on: any code of the app can call what a gem added to Integer.
      # @rbs read: Array[Hash[Symbol, untyped]]
      # @rbs declared: Set[String]
      #: (Array[Hash[Symbol, untyped]], Set[String]) -> Array[Hash[Symbol, untyped]]
      def patches(read, declared)
        own = read.to_set { _1[:name] }
        bases = read.any? { _1[:self_type] == VIEW } ? [VIEW] : [] #: Array[String]
        read.each do |namespace|
          klass = namespace[:superclass] && lookup(namespace[:superclass])
          while klass.is_a?(Class) && (name = MODULE_NAME.bind_call(klass)) && !Reflect.same?(klass, Object) && !Reflect.same?(klass, BasicObject)
            bases << name unless own.include?(name)
            klass = Reflect.ask(klass, :superclass) || break
          end
        end
        # A module of the app's own that the app mixes into a library class
        # no class of the app stands on, as an initializer does with
        # `ActiveStorage::Attachment.include M`.
        # A class can answer `name` itself, so Module#name gives its name.
        mixed = @classes.filter_map do |klass|
          name = Namespaces::MODULE_NAME.bind_call(klass)
          next unless name && declared.include?(name) && !own.include?(name)

          name if direct(own_mixins(klass)).any? { app_module?(_1) } || !app_methods(klass).empty?
        end
        bases.concat(mixed)
        bases.concat(rubys(declared, own))
        bases.uniq.sort.filter_map { patch_of(_1, declared) }
      end

      # Each loaded class and module a signature declares, by name, with
      # the names of what it and its singleton class are built from. Read
      # before and after a require, it says what the require mixed in.
      # @rbs declared: Set[String]
      #: (Set[String]) -> Hash[String, Set[String]]
      def mixed(declared)
        found = {} #: Hash[String, Set[String]]
        Reflect.modules.each do |mod|
          next if Reflect.ask(mod, :singleton_class?)

          name = MODULE_NAME.bind_call(mod)
          next unless name && declared.include?(name)

          found[name] = Set.new([*Reflect.ancestors_of(mod), *Reflect.ask(mod, :singleton_class).ancestors].filter_map { MODULE_NAME.bind_call(_1) })
        end
        found
      end

      # The patch of the class or module named, which a signature declares,
      # or nil when it has none. With added, only the mixins among those,
      # and no methods: what one require added after the boot.
      # @rbs name: String
      # @rbs declared: Set[String]
      # @rbs added: Set[String]?
      #: (String, Set[String], ?Set[String]?) -> Hash[Symbol, untyped]?
      def patch_of(name, declared, added = nil)
        klass = lookup(name)
        return nil unless klass.is_a?(Module) && declared.include?(name)

        parent = klass.is_a?(Class) ? Reflect.ask(klass, :superclass) : nil #: untyped
        # A module of the class's own library that no signature declares
        # is the library's inside, not a patch: writing it would only add
        # an untyped skeleton under a namespace the signatures may not
        # declare. A declared one is kept, since a signature can leave out
        # the mixin, as railties' does for Rails::Railtie's
        # `extend Rails::Initializable::ClassMethods`; Signatures drops the
        # ones the signatures already mix in. Reflect's own recorders are
        # mixed in only while it reads the app.
        # Another gem's module under the same root, such as the
        # ActiveJob::ConcurrencyControls that Solid Queue mixes into
        # ActiveJob::Base, is a patch all the same.
        root = "#{name.split("::").first}::"
        owner_library = library(klass)
        ruby = ruby?(name)
        skip = lambda do |mixin|
          mixin.start_with?("Sigfactory::") ||
            # What Ruby mixes into its own classes is its signatures' to
            # say, as Kernel in Object is.
            (ruby && ruby?(mixin)) ||
            (!declared.include?(mixin) && mixin.start_with?(root) && !app_module?(mixin) && ((found = lookup(mixin)).nil? || library(found) == owner_library))
        end
        # A class that prepends a module comes after it among its own
        # ancestors.
        includes = direct(Reflect.ancestors_of(klass).drop_while { !Reflect.same?(_1, klass) }.drop(1) - Reflect.ancestors_of(parent)).reject(&skip)
        # A module prepended to the singleton comes before it.
        # The class above BasicObject's singleton is Class, and a
        # module's is Module: what those mix in is theirs.
        above = klass.is_a?(Class) ? parent ? parent.singleton_class.ancestors : Class.ancestors : Module.ancestors
        extends = direct(klass.singleton_class.ancestors - [klass.singleton_class] - above).reject(&skip)
        prepends = direct(prepended(klass)).reject(&skip)
        none = [] #: Array[Hash[Symbol, untyped]]
        methods = added ? none : app_methods(klass)
        library = added ? none : library_methods(klass)
        if added
          includes = includes.select { added.include?(_1) }
          extends = extends.select { added.include?(_1) }
          prepends = prepends.select { added.include?(_1) }
        end
        return nil if includes.empty? && extends.empty? && prepends.empty? && methods.empty? && library.empty?

        { name: name, kind: klass.is_a?(Class) ? "class" : "module", library: library(klass), includes: includes, extends: extends, prepends: prepends, methods: methods, library_methods: library,
          # A class of Ruby's own has no library to name: what it has
          # beyond Ruby's is what libraries added.
          ruby: ruby,
          # Where a signature may declare one of those methods: Ruby's
          # ancestors for an instance method; for a class method, the
          # classes above it and the modules it extends.
          ancestors: names_of(Reflect.ancestors_of(klass)), superclasses: names_of(klass.is_a?(Class) ? Reflect.ancestors_of(klass).grep(Class) : [klass]), extended: names_of(klass.singleton_class.ancestors.grep_v(Class)) }
      end

      # The loaded classes and modules of Ruby's own that a signature
      # declares, by name. A gem adds methods to them, as Active Support
      # does to Integer and to Module, and the app can too. Ruby's own
      # signatures cannot know those, and they close each class: a call to
      # an added method would be a missing method.
      # @rbs declared: Set[String]
      # @rbs own: Set[String]
      #: (Set[String], Set[String]) -> Array[String]
      def rubys(declared, own)
        Reflect.modules.filter_map do |mod|
          next if Reflect.ask(mod, :singleton_class?)

          name = Namespaces::MODULE_NAME.bind_call(mod)
          name if name && declared.include?(name) && !own.include?(name) && ruby?(name) && Reflect.public_constant?(mod)
        end
      end

      # Whether the class or module named is Ruby's own: no file but one
      # Ruby ships sets its constant or the constant of a namespace around
      # it. A class written in C has no file, or line 0 of whatever was
      # loading then: the ruby command or the main script for Ruby's own,
      # and the gem's compiled file for a gem's. One a gem writes in C
      # under its own module, such as a parser's node, is the gem's, since
      # a file of the gem sets that module.
      # @rbs name: String
      #: (String) -> bool
      def ruby?(name)
        parts = name.split("::")
        (1..parts.size).all? do |size|
          file, line = Object.const_source_location(parts.take(size).join("::"))
          file.nil? || shipped?(file) || (line == 0 && gem_of(file).nil?)
        end
      rescue NameError
        false
      end

      # Whether Ruby ships the file: its prelude, its library, or a gem
      # that comes with Ruby by default, such as Bundler or did_you_mean,
      # whichever version of it the bundle picked. What such a file adds
      # to a class of Ruby's is Ruby's inside, not something a library
      # added.
      # @rbs file: String
      #: (String) -> bool
      def shipped?(file)
        return true if file.start_with?("<internal:")

        real = real(file) or return false
        shipped_dirs.any? { real.start_with?(_1) }
      end

      #: () -> Array[String]
      def shipped_dirs
        @shipped_dirs ||= begin
          library = RbConfig::CONFIG.values_at("rubylibdir", "sitelibdir", "vendorlibdir").compact
          names = Gem::Specification.default_stubs.to_set(&:name)
          gems = Gem.loaded_specs.values.select { names.include?(_1.name) }.map(&:full_gem_path)
          (library + gems).filter_map { Reflect.real(_1) }.map { "#{_1}/" }
        end
      end

      # The methods the app's own files define on a library class, as an
      # initializer does in `ActiveSupport.on_load(:active_storage_blob) do`
      # or a file in lib/ that reopens the class: the library's signatures
      # cannot know them.
      # @rbs klass: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def app_methods(klass)
        [[klass, false], [klass.singleton_class, true]].flat_map do |owner, singleton|
          names = Reflect.ask(owner, :public_instance_methods, false) + Reflect.ask(owner, :protected_instance_methods, false) + Reflect.ask(owner, :private_instance_methods, false)
          names.sort.filter_map do |name|
            method = Reflect.ask(owner, :instance_method, name)
            # A prepended module's methods are listed as the class's own.
            next unless Reflect.same?(method.owner, owner)

            file, = method.source_location
            next unless file && app_file?(file)

            visibility = Reflect.ask(owner, :private_method_defined?, name) ? :private : Reflect.ask(owner, :protected_method_defined?, name) ? :protected : :public
            Reflect.method_fact(name, singleton, visibility, method)
          end
        end
      end

      # The public methods a library class defines on itself, as
      # class_attribute or `class << self; delegate` do, which its signature
      # may leave out, as the collection's ActiveSupport::CurrentAttributes
      # leaves out `set`. Signatures writes the ones no signature declares.
      # @rbs klass: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def library_methods(klass)
        [[klass, false], [klass.singleton_class, true]].flat_map do |owner, singleton|
          Reflect.ask(owner, :public_instance_methods, false).sort.filter_map do |name|
            # RBS gives new from initialize.
            next if name.start_with?("_") || (singleton && %i[new allocate].include?(name))

            # A module prepended to the class can define the method too,
            # as Reflect's own recorder does for delegate_missing_to: the
            # class's own definition is the one below it.
            method = Reflect.ask(owner, :instance_method, name) #: untyped
            method = method.super_method while method && !Reflect.same?(method.owner, owner)
            next unless method

            # A method written in C or in a file Ruby ships is Ruby's,
            # which RBS's core declares and which differs between Ruby
            # versions; one of a standard library is the Steepfile's to name.
            # An alias of a method written in C or in the prelude has the
            # same place, and anyone can have written it, as Active
            # Support writes String#starts_with?: where it is Ruby's own,
            # RBS declares it and Signatures leaves it out. An alias of a
            # method in a library Ruby ships stays Ruby's: those libraries
            # alias their own methods more often than their signatures say.
            file, = method.source_location
            next if file.nil? || file.start_with?("<internal:") ? method.original_name == method.name : app_file?(file) || shipped?(file)

            Reflect.method_fact(name, singleton, :public, method)
          end
        end + own_copies(klass)
      end

      # The private methods that a library's module answers on itself too, by
      # the same def, as module_function leaves Active Support's json_escape
      # in ERB::Util: code that mixes the module in calls each of them with
      # no receiver, as every view does. Another private method is the
      # library's inside.
      # @rbs klass: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def own_copies(klass)
        return [] if klass.is_a?(Class)

        singleton = klass.singleton_class
        answered = Reflect.ask(singleton, :public_instance_methods, false)
        (Reflect.ask(klass, :private_instance_methods, false) & answered).sort.filter_map do |name|
          own, on_itself = [klass, singleton].map do |owner|
            method = Reflect.ask(owner, :instance_method, name) #: untyped
            method = method.super_method while method && !Reflect.same?(method.owner, owner)
            method
          end
          next unless own && on_itself && !name.start_with?("_")

          place = own.source_location
          file, = place
          next if file.nil? || file.start_with?("<internal:") || place != on_itself.source_location || app_file?(file) || shipped?(file)

          Reflect.method_fact(name, false, :private, own)
        end
      end

      # @rbs modules: Array[untyped]
      #: (Array[untyped]) -> Array[String]
      def names_of(modules) = modules.filter_map { Namespaces::MODULE_NAME.bind_call(_1) }.uniq

      # The modules a class mixes in itself: Ruby puts the ones it prepends
      # before it among its ancestors, and the ones it includes after it.
      # @rbs klass: untyped
      #: (untyped) -> Array[untyped]
      def own_mixins(klass)
        prepended(klass) + Reflect.ancestors_of(klass).drop_while { !Reflect.same?(_1, klass) }.drop(1) - Reflect.ancestors_of(Reflect.ask(klass, :superclass))
      end

      # @rbs klass: untyped
      #: (untyped) -> Array[untyped]
      def prepended(klass) = Reflect.ancestors_of(klass).take_while { !Reflect.same?(_1, klass) }

      # Whether the module named is one the app's own files define, in one
      # of dirs. A module in an autoloaded directory that Reflect does not
      # read, as one the autoloaders ignore, is read from its source.
      # @rbs name: String
      # @rbs dirs: Array[String]
      #: (String, ?Array[String]) -> bool
      def app_module?(name, dirs = [@root])
        file, = Object.const_source_location(name)
        !file.nil? && app_file?(file, dirs)
      rescue NameError
        false
      end

      # Whether the file is one of the app's own, in one of dirs, outside
      # vendor/.
      # @rbs file: String
      # @rbs dirs: Array[String]
      #: (String, ?Array[String]) -> bool
      def app_file?(file, dirs = [@root])
        real = real(file)
        !real.nil? && dirs.any? { real.start_with?("#{_1}/") } && !real.start_with?("#{@root}/vendor/")
      end

      # The name of the class or module a constant means where it is
      # written, as Ruby looks it up: in the classes and modules around it,
      # innermost first, then in the ancestors of the innermost one and at
      # the top; each later part of a path is looked up in the one before.
      # A path that ends in a value, such as Options::DEFAULT, means the
      # module that holds the value, whose signature declares it. nil when
      # it means none, or something that is not a named class or module.
      # A path that ends in `[number]`, as Outline.indexed writes a
      # superclass such as `ActiveRecord::Migration[8.0]`, means the class
      # the class it names gives for that number: the class statement makes
      # the same call when its file loads, and only the booted app knows
      # its answer (Active Record's is a class of Migration::Compatibility).
      # With old, only a name that Active Support keeps for a constant with
      # a new one (Reflect.stands_in?), which means no class or module.
      # @rbs path: String
      # @rbs nesting: Array[String]
      # @rbs old: bool
      #: (String, Array[String], ?old: bool) -> String?
      def resolve(path, nesting, old: false)
        if (indexed = path.match(/\A(?<path>.+)\[(?<number>[0-9][0-9_]*(?:\.[0-9_]+)?)\]\z/))
          base = !old && resolve(indexed[:path], nesting) or return nil
          klass = lookup(base)
          number = indexed[:number]
          return nil unless klass.is_a?(Class) && klass.respond_to?(:[])

          given = klass.public_send(:[], number.include?(".") ? Float(number) : Integer(number)) #: untyped
          return Class === given && (name = MODULE_NAME.bind_call(given)) ? name : nil
        end
        head, *rest = path.delete_prefix("::").split("::")
        return nil unless head

        value =
          if path.start_with?("::")
            Object.const_get(head, false)
          else
            # A class or module around it that the booted app has not
            # loaded, as one in a file nothing requires, holds no constant
            # there: Ruby would go on to the next one, and to the top.
            scopes = nesting.filter_map { lookup(_1) }

            around = scopes.find { Reflect.ask(_1, :const_defined?, head, false) }
            around ? around.const_get(head, false) : (scopes.first || Object).const_get(head)
          end
        holder = nil #: Module?
        rest.each do |segment|
          next if Reflect.stands_in?(value)
          return nil unless Module === value && value.const_defined?(segment, false)

          holder = value
          value = value.const_get(segment, false)
        end
        value = holder unless Module === value
        (old ? Reflect.stands_in?(value) : Reflect.module?(value)) && (name = MODULE_NAME.bind_call(value)) ? name : nil
      rescue StandardError, ScriptError
        nil
      end

      # What the views of each of the app's controllers and mailers answer,
      # by the owner whose view it is:
      # the helper modules its helper module mixes in that are the app's, by
      # the names given, or that no signature declares, such as a gem's
      # `turbo_frame_tag`, and the methods helper_method defines on the
      # helper modules of the class and its superclasses. A gem's helper is
      # in every view of the classes that mix it in, and in no other, so
      # it goes with the app's own rather than onto ActionView::Base.
      # @rbs helpers: Set[String]
      # @rbs own: Set[String]
      # @rbs declared: Set[String]?
      #: (Set[String], Set[String], Set[String]?) -> Array[Hash[Symbol, untyped]]
      def views(helpers, own, declared)
        holders = helped
        # Rails mixes the app's helpers into a gem's controller too, as
        # into any class that inherits from ActionController::Base, but the
        # gem's templates call none of them, so only the app's own classes
        # say what a helper's views answer.
        holders.filter_map { (name = MODULE_NAME.bind_call(_1)) && app_module?(name) ? [name, _1] : nil }.map do |owner, klass|
          view_row("::#{owner}", klass._helpers.ancestors, helpers, own, declared)
        end.sort_by { _1[:owner] }
      rescue StandardError, ScriptError
        []
      end

      # The view Action View makes for a test. Its controller stands right
      # below Action Controller's base, so it holds what Rails gives every such
      # class: the helpers of the base and, where the app includes all of them,
      # each helper of its folders (ActionController::Railties::Helpers). The
      # test class may not be loaded here, so the modules are put together as
      # that hook does, on a module of our own. RSpec puts ApplicationHelper on
      # the view where there is one. nil where another def than Rails' own
      # makes the view of the base.
      # @rbs helpers: Set[String]
      # @rbs own: Set[String]
      # @rbs declared: Set[String]?
      #: (Set[String], Set[String], Set[String]?) -> Hash[Symbol, untyped]?
      def tested_view(helpers, own, declared)
        return nil unless Object.const_defined?(:ActionController) && Object.const_defined?(:ActionView)

        base = Object.const_get(:ActionController).const_get(:Base) #: untyped
        return nil unless ControllerHelpers.plain?(base)

        paths = Object.const_get(:ActionController).const_get(:Helpers).helpers_path #: untyped
        mixed = base.include_all_helpers ? base.modules_for_helpers(base.all_helpers_from_path(paths)) : [] #: Array[untyped]
        mixed += [Object.const_get(:ApplicationHelper)] if Object.const_defined?(:ApplicationHelper)
        held = Module.new
        [base._helpers, *mixed].each { held.include(_1) unless held.include?(_1) }
        # Each module of the app's own that is there, also one that no view of
        # a controller or a mailer of the app holds.
        view_row("::ActionView::TestCase::TestController", held.ancestors, helpers | own, own, declared)
      rescue StandardError, ScriptError
        nil
      end

      # What a view answers whose helper module has these ancestors.
      # @rbs owner: String
      # @rbs ancestors: Array[untyped]
      # @rbs helpers: Set[String]
      # @rbs own: Set[String]
      # @rbs declared: Set[String]?
      #: (String, Array[untyped], Set[String], Set[String], Set[String]?) -> Hash[Symbol, untyped]
      def view_row(owner, ancestors, helpers, own, declared)
        generated = Set.new.compare_by_identity #: Set[untyped]
        helped.each { generated << _1._helpers }
        # A hand-written method opens its gem module without taking the
        # module out of the view. Keep the same lookup order as before.
        gem = lambda do |name, mod|
          next false unless declared && !own.include?(name) && !name.start_with?("Sigfactory::")

          next true unless declared.include?(name)
          next false unless @partial.include?(name) && Reflect.same?(mod, lookup(name)) && library(mod)

          # A shared view intersects the names, losing helpers that only
          # one controller includes. Even a helper omitted from RBS may
          # answer before this one, so ask Ruby before that intersection.
          held = ancestors.first
          (Reflect.ask(mod, :instance_methods) + Reflect.ask(mod, :private_instance_methods)).all? do |method|
            Reflect.same?(Reflect.ask(held, :instance_method, method).owner, Reflect.ask(mod, :instance_method, method).owner) &&
              Reflect.ask(held, :public_method_defined?, method) == Reflect.ask(mod, :public_method_defined?, method)
          rescue NameError
            false
          end
        end
        # The helper modules Rails makes for helper_method are told by
        # their methods below, not as a gem's. The helpers keep the order
        # Ruby looks them up in, nearest first: where two define a name,
        # the view answers the nearer one's.
        names = ancestors.filter_map do |mod|
          name = MODULE_NAME.bind_call(mod)
          name if name && (helpers.include?(name) || (!generated.include?(mod) && gem.(name, mod)))
        end.uniq
        methods = ancestors.select { generated.include?(_1) }.flat_map do |mod|
          Reflect.ask(mod, :public_instance_methods, false).map { Reflect.method_fact(_1, false, "public", Reflect.ask(mod, :instance_method, _1)) }
        end
        { owner: owner, helpers: names, helper_methods: methods.uniq { _1[:name] }.sort_by { _1[:name] } }
      end

      # Whether the name is a class or module the process holds by it.
      # @rbs name: String
      #: (String) -> bool
      def holds?(name) = !lookup(name).nil?

      # The concerns the named concern depends on, which a class that
      # includes it includes first (ActiveSupport::Concern#append_features)
      # and which the concern keeps out of its own ancestors till then:
      # transitively, each before the ones that depend on it, as the
      # include puts them. One with no name RBS can write is left out, as
      # a mixin with no name is.
      # @rbs name: String
      #: (String) -> Array[String]
      def concern_dependencies(name)
        found = [] #: Array[String]
        add_dependencies(lookup(name), found)
        found
      end

      # @rbs mod: untyped
      # @rbs found: Array[String]
      #: (untyped, Array[String]) -> void
      def add_dependencies(mod, found)
        return unless mod.is_a?(Module) && mod.instance_variable_defined?(:@_dependencies)

        listed = mod.instance_variable_get(:@_dependencies) #: Array[untyped]
        listed.each do |dependency|
          add_dependencies(dependency, found)
          named = Reflect.public_constant?(dependency) && MODULE_NAME.bind_call(dependency)
          found << named if named && !found.include?(named)
        end
      end

      # A require can load the module without mixing it into the adapter.
      #: () -> bool
      def rspec_mocks?
        adapter = lookup("RSpec::Core::MockingAdapters::RSpec")
        methods = lookup("RSpec::Mocks::ExampleMethods")
        !!(adapter && methods && adapter.include?(methods))
      end

      # The modules an object is extended with, by name, beyond what its
      # class brings: Rake's main, for one, is extended with Rake's DSL.
      # @rbs object: untyped
      #: (untyped) -> Array[String]
      def extended(object)
        singleton = object.singleton_class
        direct(singleton.ancestors.take_while { !Reflect.same?(_1, object.class) } - [singleton])
      end

      private

      # What the autoloaders load from the app's directories. A directory
      # with no file of its own is a namespace Zeitwerk makes, and is here too.
      #: () -> Array[untyped]
      def tops
        cpaths = Rails.autoloaders.flat_map do |loader|
          raise "sigfactory reads the app's classes through Zeitwerk's Loader#all_expected_cpaths, which this Zeitwerk lacks; update zeitwerk" unless loader.respond_to?(:all_expected_cpaths)

          loader.all_expected_cpaths.filter_map { |path, cpath| cpath if cpath != "Object" && inside?(path) && Reflect.loads?(path, cpath) }
        end
        @expected = cpaths.to_set #: Set[String]?
        cpaths.uniq.sort.filter_map { named(Object.const_get(_1), _1) } + extra_tops
      end

      # The classes and modules a file the autoloaders load defines at the
      # top beside the one its name says, as `class LoginError <
      # StandardError; end` above a controller: Zeitwerk does not expect
      # them, yet they are there once the file is loaded.
      #: () -> Array[untyped]
      def extra_tops
        expected = @expected || Set.new
        Object.constants.sort.filter_map do |constant|
          name = constant.to_s
          next if expected.include?(name) || Object.autoload?(constant)

          file, = Object.const_source_location(name)
          next unless own_file?(file)

          named(Object.const_get(name), name)
        rescue StandardError, ScriptError
          nil
        end
      end

      # The classes and modules in one the app reads. In a gem's namespace
      # that the app opens too, as with a lib/<gem>/ directory of its own,
      # a module the gem defines is the gem's, unless the app's files define
      # a method in it: it is read from outside, with its methods, and not
      # as the app's, whose methods it has none of. In the app's own class,
      # a module that Rails makes, such as an association's extension, is
      # the app's.
      # @rbs mod: untyped
      #: (untyped) -> Array[untyped]
      def nested(mod)
        expected = @expected || Set.new
        owner = MODULE_NAME.bind_call(mod)
        shared = library_module?(owner)
        loadable(mod).filter_map do |name, value|
          path = "#{owner}::#{name}"
          found = named(value, path)
          found if found && (!shared || expected.include?(path) || !library_module?(path) || reopened?(found))
        end
      end

      # Whether the app's files define a method in the class or module.
      # @rbs mod: untyped
      #: (untyped) -> bool
      def reopened?(mod)
        [mod, mod.singleton_class].any? do |owner|
          (Reflect.ask(owner, :instance_methods, false) + Reflect.ask(owner, :private_instance_methods, false)).any? do |name|
            file, = Reflect.ask(owner, :instance_method, name).source_location
            file && app_file?(file)
          end
        end
      end

      # Whether the class or module named is first defined in a file outside
      # the app, as a gem's is.
      # @rbs name: String
      #: (String) -> bool
      def library_module?(name)
        file, = Object.const_source_location(name)
        !file.nil? && !file.empty? && !app_file?(file)
      rescue StandardError, ScriptError
        false
      end

      # The constants of the module with their values, sorted by name,
      # leaving out each one that cannot load: a gem's autoload under a
      # namespace the app opens can require a library the bundle does not
      # hold, and such a constant is the gem's, not the app's. hidden are the
      # names of private constants to ask it for as well.
      # @rbs mod: untyped
      # @rbs hidden: Array[Symbol]
      #: (untyped, ?Array[Symbol]) -> Array[[Symbol, untyped]]
      def loadable(mod, hidden = [])
        (Reflect.ask(mod, :constants, false) | hidden.select { Reflect.ask(mod, :const_defined?, _1, false) }).sort.filter_map do |name|
          [name, Reflect.ask(mod, :const_get, name, false)]
        rescue StandardError, ScriptError
          nil
        end
      end

      # The value when it is a class or module whose name is the path: not an
      # alias of one named elsewhere. A constant can hold any object, one
      # that answers neither is_a? nor name among them, so the value is
      # asked nothing itself.
      # @rbs value: untyped
      # @rbs path: String
      #: (untyped, String) -> untyped
      def named(value, path) = Reflect.module?(value) && MODULE_NAME.bind_call(value) == path ? value : nil

      # Whether a file of the app wrote the constant the module holds.
      # @rbs mod: untyped
      # @rbs name: Symbol
      #: (untyped, Symbol) -> bool
      def app_constant?(mod, name)
        file, = Module.instance_method(:const_source_location).bind_call(mod, name, false)
        !file.nil? && !file.empty? && app_file?(file)
      end

      # @rbs path: String
      #: (String) -> bool
      def inside?(path)
        real = real(path) or return false
        @dirs.any? { real == _1 || real.start_with?("#{_1}/") }
      end

      # @rbs path: String?
      #: (String?) -> bool
      def own_file?(path)
        return false unless path

        real = real(path)
        !real.nil? && @files.include?(real)
      end

      # @rbs path: String
      #: (String) -> String?
      def real(path) = @real.fetch(path) { @real[path] = Reflect.real(path) }

      # @rbs mod: untyped
      # @rbs outside: bool
      #: (untyped, ?outside: bool) -> Hash[Symbol, untyped]
      def namespace(mod, outside: false)
        klass = Class === mod
        # A library module can define a name method of its own, so the name
        # is the one Ruby gave it.
        name = MODULE_NAME.bind_call(mod) #: String
        # An anonymous superclass, such as the one Data.define returns, has
        # no name RBS can write, so the class stands on the nearest named one
        # and takes the anonymous ones' members as its own.
        chain = [mod] #: Array[untyped]
        stop = klass ? Reflect.ask(mod, :superclass) : nil #: untyped
        while stop && MODULE_NAME.bind_call(stop).nil?
          chain << stop
          stop = Reflect.ask(stop, :superclass)
        end
        # A module that Object itself mixes in cannot have Object for its
        # self, which RBS gives a module that names none: the two would be
        # each other's ancestors. Ruby's own Kernel names BasicObject.
        self_type = if klass then nil
                    elsif outside then Object.include?(mod) ? "BasicObject" : nil
                    else self_type(mod)
                    end
        # A view answers the route helpers, so a helper module may call them.
        # Rails includes them in each controller class it makes, not in
        # ActionController::Base, so a concern may call them when every
        # class that includes it has them.
        view = if self_type == VIEW
                 "paths"
               elsif self_type && (holders = @classes.select { !Reflect.ask(_1, :singleton_class?) && Reflect.ask(_1, :<, mod) }).any?
                 @url_helpers.find { |_, helpers| holders.all? { Reflect.ask(_1, :include?, helpers) } }&.first
               end
        {
          name: name,
          kind: klass ? "class" : "module",
          superclass: stop.nil? || Reflect.same?(stop, Object) ? nil : MODULE_NAME.bind_call(stop),
          includes: direct(Reflect.ancestors_of(mod).drop_while { !Reflect.same?(_1, mod) }.drop(1) - Reflect.ancestors_of(stop)),
          extends: direct(mod.singleton_class.ancestors - [mod.singleton_class] - (klass ? stop.singleton_class : Module).ancestors),
          self_type: self_type,
          constants: loadable(mod).reject { |constant, value| named(value, "#{name}::#{constant}") }.map { _1.first.to_s },
          # A gem's module that the app opens too keeps the gem's methods,
          # as one read from outside does.
          defined_methods: defined_methods(chain, anywhere: outside || library_module?(name)),
          gem_methods: outside || !library_module?(name) ? [] : gem_methods(chain),
          record: record(mod),
          url_helpers: outside ? nil : @url_helpers.find { |_, helpers| Reflect.ask(mod, :include?, helpers) }&.first || view,
          generated_methods: outside ? [] : generated(mod),
          mailer_actions: outside ? [] : mailer_actions(mod),
          mailer_prefixes: outside ? [] : mailer_prefixes(mod),
          delivered_later: outside ? nil : delivered_later(mod),
          runs_around: outside ? [] : runs_around(mod),
          prepends: direct(prepended(mod))
        }
      end

      # The class or module of the name, nil when there is none or the name
      # is not its own.
      # @rbs name: String
      #: (String) -> untyped
      def lookup(name)
        value = Object.const_get(name)
        Reflect.module?(value) && MODULE_NAME.bind_call(value) == name ? value : nil
      rescue StandardError, ScriptError
        # A file that loading the constant runs may raise anything, such as
        # a deprecation in an app that raises them.
        nil
      end

      # The gem that defines the class or module, by where its constant was
      # first set; for a file of Ruby's own library, the feature that file
      # belongs to, the shortest path above it that is a file of its own,
      # with "-" for "/", as RBS names its standard libraries: net/http.rb
      # and net/http/requests.rb are both net-http.
      # @rbs mod: untyped
      #: (untyped) -> String?
      def library(mod)
        name = MODULE_NAME.bind_call(mod) or return nil
        file = Object.const_source_location(name)&.first
        # Active Support's class_methods sets ClassMethods in its own file,
        # so the methods say where such a module comes from.
        if file&.end_with?("/active_support/concern.rb")
          file = Reflect.ask(mod, :instance_methods, false).filter_map { Reflect.ask(mod, :instance_method, _1).source_location&.first }.first || file
        end
        real = file && real(file) or return nil
        gem = gem_of(real)
        # Zeitwerk sets the module of a directory with no file of its own,
        # which says nothing of the gem that the directory belongs to.
        return nil if gem == "zeitwerk" && !name.start_with?("Zeitwerk")
        return gem if gem

        lib = Reflect.real(RbConfig::CONFIG["rubylibdir"])
        return nil unless lib && real.start_with?("#{lib}/")

        parts = real.delete_prefix("#{lib}/").delete_suffix(".rb").split("/")
        feature = (1..parts.size).map { parts.take(_1) }.find { File.file?(File.join(lib, "#{_1.join("/")}.rb")) }
        feature&.join("-")
      end

      # The loaded gem the file belongs to.
      # @rbs file: String
      #: (String) -> String?
      def gem_of(file)
        real = real(file) or return nil
        gems = @gems ||= Gem.loaded_specs.values.filter_map do |spec|
          path = Reflect.real(spec.full_gem_path)
          [spec.name, "#{path}/"] if path #: [String, String]?
        end
        gems.find { |_, dir| real.start_with?(dir) }&.first
      end

      # The methods Rails generates for a class that is not a model, which
      # writes its models' own: instance methods by the rule of
      # Reflect.generated, except the ones the route helpers bring, and class
      # methods defined on the class itself that its superclass does not
      # answer. A CurrentAttributes class answers each public method of its
      # instance through method_missing, so those are class methods too.
      # @rbs mod: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def generated(mod)
        return [] unless mod.is_a?(Class) && !(defined?(ActiveRecord::Base) && Reflect.ask(mod, :<, ActiveRecord::Base))

        instance = Reflect.generated(mod, @dirs) { |_, owner| @url_helpers.values.any? { _1 <= owner } }
        instance + Reflect.generated_class_methods(mod, @dirs) + forwarded(mod) + identifiers(mod)
      end

      # Action Cable defines each identifier the connection declares with
      # identified_by on every channel instance as it subscribes, so a
      # channel answers current_user. Nothing defines it on the class.
      # @rbs mod: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def identifiers(mod)
        return [] unless defined?(ActionCable::Channel::Base) && Reflect.ask(mod, :<, ActionCable::Channel::Base)

        connection = ActionCable.server.config.connection_class&.call
        return [] unless connection.respond_to?(:identifiers)

        connection.identifiers.map(&:to_s).sort.reject { Reflect.ask(mod, :method_defined?, _1) || Reflect.ask(mod, :private_method_defined?, _1) }.map do |name|
          parameters = [] #: Array[untyped]
          { name: name, singleton: false, visibility: "public", parameters: parameters }
        end
      rescue StandardError, ScriptError
        []
      end

      # @rbs mod: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def forwarded(mod)
        return [] unless defined?(ActiveSupport::CurrentAttributes) && Reflect.ask(mod, :<, ActiveSupport::CurrentAttributes)

        (Reflect.ask(mod, :public_instance_methods) - ActiveSupport::CurrentAttributes.public_instance_methods).sort.filter_map do |name|
          next if mod.singleton_class.method_defined?(name)

          Reflect.method_fact(name, true, "public", Reflect.ask(mod, :instance_method, name))
        end
      end

      # deliver_later hands an action's arguments to the mailer's delivery
      # job, and the job calls the class method again with what Active Job
      # gives back. That is what the contract on it says only where the job
      # is Action Mailer's own and Action Mailer runs the action (queued).
      # "exact" then, else why not; for a job, what queued says of it; nil
      # for any other class.
      # @rbs mod: untyped
      #: (untyped) -> String?
      def delivered_later(mod)
        return queued(mod) if defined?(ActiveJob::Base) && Reflect.ask(mod, :<, ActiveJob::Base)
        return nil unless defined?(ActionMailer::Base) && Reflect.ask(mod, :<, ActionMailer::Base)
        return "Action Mailer's delivery job is not loaded" unless defined?(ActionMailer::MailDeliveryJob)

        job = mod.delivery_job #: untyped
        return "its delivery_job is #{Reflect.module_text(job)}" unless Reflect.same?(job, ActionMailer::MailDeliveryJob)

        owner = Reflect.ask(job, :instance_method, :perform).owner
        return "#{Reflect.module_text(owner)} defines the delivery job's perform" unless Reflect.same?(owner, ActionMailer::MailDeliveryJob)

        mailed(mod) || queued(job)
      end

      # The place of each block of the app's that a job runs around its
      # perform every time: one of around_perform with no condition.
      # @rbs mod: untyped
      #: (untyped) -> Array[String]
      def runs_around(mod)
        return [] unless defined?(ActiveJob::Base) && Reflect.ask(mod, :<, ActiveJob::Base)

        (mod.__callbacks[:perform] || []).filter_map do |callback|
          next unless callback.kind == :around && callback.filter.is_a?(Proc)
          # Active Support keeps the conditions in these two variables and
          # gives no reader for them.
          next unless %i[@if @unless].all? { Array(callback.instance_variable_get(_1)).empty? }

          place = Reflect.place(callback.filter.source_location, @root)
          "#{place[:path]}:#{place[:line]}" if place
        end
      end

      # The methods between the call of an action on a mailer's class and the
      # action, on the mailer, on its class, and on the message that the class
      # gives.
      ACTED = %i[process process_action method_for_action send_action].freeze #: Array[Symbol]
      ASKED = %i[method_missing new with].freeze #: Array[Symbol]
      SENT = %i[initialize method_missing processed_mailer processed? deliver_later deliver_later! deliver_now deliver_now! enqueue_delivery].freeze #: Array[Symbol]

      # What may hand an action other arguments than the call on the class
      # passes, nil for none.
      # @rbs mod: untyped
      #: (untyped) -> String?
      def mailed(mod)
        own = %w[actionmailer actionpack actionview activesupport activerecord]
        messages = [ActionMailer::MessageDelivery, ActionMailer::Parameterized::Mailer, ActionMailer::Parameterized::MessageDelivery]
        ACTED.each { |name| (why = displacing(Reflect.ask(mod, :instance_method, name), own) if found?(mod, name)) && (return why) }
        ASKED.each { |name| (why = displacing(Reflect.ask(mod, :method, name).unbind, own, wrapped: false)) && (return why) }
        messages.each do |message|
          SENT.each { |name| (why = displacing(Reflect.ask(message, :instance_method, name), own, wrapped: false) if found?(message, name)) && (return why) }
        end
        nil
      end

      # The methods of Active Job between a call that names a job and its
      # perform. HANDED take the arguments themselves, so no other
      # definition may stand in front of them; THROUGH may be wrapped by one
      # that hands on what it was given (HandsOn).
      HANDED = %i[arguments arguments= serialize_arguments_if_needed deserialize_arguments_if_needed serialize_arguments deserialize_arguments
                  arguments_serialized? serialized_arguments=].freeze #: Array[Symbol]
      THROUGH = %i[initialize serialize deserialize perform_now enqueue raw_enqueue _raw_enqueue _perform_job set retry_job run_callbacks].freeze #: Array[Symbol]
      BUILDS = %i[new perform_later perform_now job_or_instantiate set deserialize execute].freeze #: Array[Symbol]

      # Whether a job's perform gets the arguments of the call that names the
      # job, as Active Job gives them back where the call goes through the
      # queue: every method on the way is Active Job's own, the app registers
      # no Global ID locator, and every serializer is Active Job's own, since
      # one of the app may claim a subclass of String. "exact", else why not.
      # @rbs job: untyped
      #: (untyped) -> String
      def queued(job)
        own = %w[activejob activesupport]
        changed = HANDED.filter_map { |name| displacing(Reflect.ask(job, :instance_method, name), own, wrapped: false) if found?(job, name) }.first
        changed ||= THROUGH.filter_map { |name| displacing(Reflect.ask(job, :instance_method, name), own) if found?(job, name) }.first
        changed ||= BUILDS.filter_map { |name| displacing(Reflect.ask(job, :method, name).unbind, own, wrapped: false) }.first
        return changed if changed
        return "Global ID is not loaded" unless defined?(GlobalID::Locator)

        locators = GlobalID::Locator.instance_variable_get(:@locators)
        return "the app registers a Global ID locator" unless locators.is_a?(Hash) && locators.empty?

        # Global ID 1.2 keeps it in a constant and has no setter.
        locator = GlobalID::Locator.respond_to?(:default_locator) ? GlobalID::Locator.default_locator : GlobalID::Locator.const_get(:DEFAULT_LOCATOR)
        return "the app sets the default Global ID locator" unless [GlobalID::Locator::BaseLocator, GlobalID::Locator::UnscopedLocator].any? { locator.instance_of?(_1) }

        root = gem_folder("activejob") or return "Active Job is not a gem of the bundle"
        foreign = ActiveJob::Serializers.serializers.find do |serializer|
          name = MODULE_NAME.bind_call(serializer.is_a?(Module) ? serializer : serializer.class)
          file = name && Object.const_source_location(name)&.first
          !(file && Reflect.real(file)&.start_with?(root))
        end
        return "the app registers the Active Job serializer #{Reflect.module_text(foreign.is_a?(Module) ? foreign : foreign.class)}" if foreign

        @given_back ||= given_back(locator) || "exact"
      end

      # What may give back another value than the one that went through the
      # queue, though every method of the job is Active Job's own: a method
      # put in front of one of the modules that read and write the arguments,
      # or a model that gives the Global ID of another record.
      # @rbs locator: untyped
      #: (untyped) -> String?
      def given_back(locator)
        [ActiveJob::Arguments, ActiveJob::Serializers, *ActiveJob::Serializers.serializers, GlobalID, GlobalID::Locator, locator].each do |object|
          plain = object.is_a?(Module) ? Class.ancestors : Object.ancestors
          names = Kernel.instance_method(:methods).bind_call(object) | Kernel.instance_method(:private_methods).bind_call(object)
          names.each do |name|
            method = Kernel.instance_method(:method).bind_call(object, name).unbind
            next if plain.include?(method.owner)

            why = displacing(method, %w[activejob activesupport globalid], wrapped: false)
            return why if why
          end
        end
        return unless defined?(ActiveRecord::Base)

        ActiveRecord::Base.descendants.each do |model|
          # A Global ID holds the name of the record's class.
          why = displacing(Reflect.ask(model, :instance_method, :to_global_id), %w[globalid], wrapped: false) if found?(model, :to_global_id)
          why ||= displacing(Reflect.ask(model, :instance_method, :class), [], wrapped: false) || displacing(Reflect.ask(model, :method, :name).unbind, [], wrapped: false)
          return why if why
        end
        nil
      end

      # @rbs mod: untyped
      # @rbs name: Symbol
      #: (untyped, Symbol) -> bool
      def found?(mod, name) = Reflect.ask(mod, :method_defined?, name) || Reflect.ask(mod, :private_method_defined?, name)

      # What stands in front of the gems' own method, or in its place, nil
      # when nothing does that may change what it takes. Ruby's own
      # definitions at the end of the chain, as Class#new, are no change.
      # @rbs method: untyped
      # @rbs gems: Array[String]
      # @rbs wrapped: bool
      #: (untyped, Array[String], ?wrapped: bool) -> String?
      def displacing(method, gems, wrapped: true)
        require_relative "hands_on"
        # Psych is Ruby's own YAML also where the bundle holds a newer one. It
        # gives every class a `yaml_tag`. Singleton is another: Active Job's
        # serializers are singletons, which have a `dup` and a `clone` from it.
        folders = [*[*gems, "psych", "singleton"].filter_map { gem_folder(_1) }, "#{Reflect.real(RbConfig::CONFIG.fetch("rubylibdir"))}/"]
        name = method.name.to_s
        while method
          file, line = method.source_location
          return nil if (file.nil? || file.start_with?("<internal:")) && [Class, Module, Object, Kernel, BasicObject].any? { _1.equal?(method.owner) }
          # Abstract Controller gives Ruby's own send a second name.
          return nil if file.nil? && method.original_name == :send && Reflect.same?(method.owner, AbstractController::Base)

          path = file && Reflect.real(file)
          return nil if path && folders.any? { path.start_with?(_1) }
          return "#{Reflect.module_text(method.owner)} defines #{name}" unless wrapped && path && HandsOn.on?(Inputs.text(path), name, line, keeps: !app_file?(path) && !gem_of(path).nil?)

          method = method.super_method
        end
        "no gem of Rails defines #{name}"
      end

      # @rbs name: String
      #: (String) -> String?
      def gem_folder(name)
        spec = Gem.loaded_specs[name] or return nil
        root = Reflect.real(spec.full_gem_path) or return nil
        "#{root}/"
      end

      # Only Rails knows the lookup order, including inherited views.
      #: (untyped) -> Array[String]
      def mailer_prefixes(mod)
        return [] unless defined?(ActionMailer::Base) && Reflect.ask(mod, :<, ActionMailer::Base)
        return [] unless %i[method_missing respond_to_missing? action_methods].all? { Reflect.ask(mod, :method, _1).owner == ActionMailer::Base.singleton_class }

        mod._prefixes
      end

      # A mailer answers each of its actions as a class method that returns
      # the delivery, through method_missing. Rails decides which methods
      # are actions.
      # @rbs mod: untyped
      #: (untyped) -> Array[Hash[Symbol, untyped]]
      def mailer_actions(mod)
        return [] unless defined?(ActionMailer::Base) && Reflect.ask(mod, :<, ActionMailer::Base)

        mod.action_methods.sort.filter_map do |name|
          # A real class method wins before method_missing can run.
          next if mod.singleton_class.method_defined?(name) || mod.singleton_class.private_method_defined?(name)

          Reflect.method_fact(name, true, "public", Reflect.ask(mod, :instance_method, name))
        end
      end

      # The modules among the ancestors that no other of them brings in, in
      # the order they were mixed in. The ancestors come without the
      # superclass's, which also holds what a gem prepends to Object or to
      # Module. A module only Rails can name, such as a model's generated
      # attribute methods, is a private constant and is left out.
      # @rbs ancestors: Array[untyped]
      #: (Array[untyped]) -> Array[String]
      def direct(ancestors)
        # A module with no name, such as the one a Rails engine's `helpers`
        # gives, cannot be written, so it covers none of what it includes.
        modules = ancestors.reject { _1.is_a?(Class) }.select { |mod| Reflect.public_constant?(mod) }
        modules.reject { |mod| modules.any? { !Reflect.same?(_1, mod) && Reflect.ask(_1, :include?, mod) } }.reverse.map { MODULE_NAME.bind_call(_1) }
      end

      # Every class that includes the module descends from this one, and
      # this one does not include it: RBS counts a self type among the
      # module's ancestors, so a class that includes the module cannot be
      # its self type. A module that something extends has no one class for
      # self.
      # @rbs mod: untyped
      #: (untyped) -> String?
      def self_type(mod)
        # A view class Rails builds for a controller or a mailer, as eager
        # loading or a call of view_context_class does, includes the
        # helpers too. It is where they run, so it holds no helper away
        # from the view.
        view = lookup(VIEW)
        holders = @classes.select { Reflect.ask(_1, :<, mod) && !(view && Reflect.ask(_1, :<, view)) }
        # Rails mixes the app's helpers into every view through a module,
        # never into a class of the app's, so a view is their self.
        return VIEW if holders.empty? && helper?(mod)
        # A helper that a class includes too runs in a view and in that
        # class, which share no class but Object.
        return nil if holders.empty? || holders.any?(&:singleton_class?) || helper?(mod)

        common = holders.first
        common = Reflect.ask(common, :superclass) until common.nil? || holders.all? { Reflect.ask(_1, :<=, common) }
        common = Reflect.ask(common, :superclass) while common && (common.name.nil? || Reflect.ask(common, :<, mod))
        common.nil? || Reflect.same?(common, Object) || Reflect.same?(common, BasicObject) ? nil : common.name
      end

      # Whether the helper module of a controller's or a mailer's views
      # mixes the module in.
      # @rbs mod: untyped
      #: (untyped) -> bool
      def helper?(mod)
        # By identity: a set asks a module its own eql? where two hashes
        # are alike, and the app may have given it another meaning.
        helpers = @helpers ||= helped.flat_map { _1._helpers.ancestors }.each_with_object(Set.new.compare_by_identity) { |held, all| all << held }
        helpers.include?(mod)
      end

      # The classes with a helper module. A class's own respond_to? would run
      # its respond_to_missing?, which may answer any name with yes, or
      # raise, and the app's code is not asked.
      #: () -> Array[untyped]
      def helped = @classes.select { !Reflect.ask(_1, :singleton_class?) && _1.singleton_class.method_defined?(:_helpers) }

      # The methods of a gem's module that the app opens which no file of
      # the app defines, as "name" or "self.name": the gem's own, which the
      # skeleton declares and which are no methods of the app's to decide.
      # @rbs chain: Array[untyped]
      #: (Array[untyped]) -> Array[String]
      def gem_methods(chain)
        key = ->(method) { "#{"self." if method[:singleton]}#{method[:name]}" }
        (defined_methods(chain, anywhere: true).map(&key) - defined_methods(chain, app: true).map(&key)).sort
      end

      # The methods the chain defines in the app's own files, or anywhere.
      # app takes every file under the app's root for the app's own, also
      # one the autoloaders do not read, such as an initializer: the checker
      # may read any of them.
      # @rbs chain: Array[untyped]
      # @rbs anywhere: bool
      # @rbs app: bool
      #: (Array[untyped], ?anywhere: bool, ?app: bool) -> Array[Hash[Symbol, untyped]]
      def defined_methods(chain, anywhere: false, app: false)
        found = {} #: Hash[[bool, Symbol], Hash[Symbol, untyped]]
        chain.each do |owner|
          [[owner, false], [owner.singleton_class, true]].each do |holder, singleton|
            VISIBILITIES.each do |visibility|
              Reflect.ask(holder, :"#{visibility}_instance_methods", false).each do |name|
                method = Reflect.ask(holder, :instance_method, name) #: untyped
                # A module the app prepends can define the method too, and
                # the question is who wrote the class's own definition,
                # which is the one below it.
                method = method.super_method while app && method && !Reflect.same?(method.owner, holder)
                next unless method

                file = method.source_location&.first
                # A singleton alias of a C method has no source file. If
                # it hides a method from a mixin, omitting it exposes that
                # method's return type to callers of the alias.
                hides = singleton && !app && !file && method.original_name != name && Reflect.same?(method.owner, holder) &&
                        Reflect.ask(holder, :ancestors).any? { |ancestor| !(Class === ancestor) && Reflect.ask(ancestor, :method_defined?, name) }
                next unless anywhere || hides || (app ? !file.nil? && app_file?(file) : own_file?(file))

                entry = {
                  name: name.to_s, singleton: singleton, visibility: visibility.to_s,
                  parameters: method.parameters.map { |kind, parameter| parameter ? [kind.to_s, parameter.to_s] : [kind.to_s] }
                } #: Hash[Symbol, untyped]
                # As in Definitions.reads, a source rules out C methods and
                # an instruction sequence rules out a Ruby body, even one
                # with a destructured (and thus anonymous) argument.
                if !anywhere && !app && !singleton && file && name.to_s.match?(/\A[a-z_]\w*=\z/) &&
                   Reflect.same?(method.owner, holder) && method.original_name == name &&
                   method.arity == 1 && method.parameters == [[:req]] &&
                   defined?(RubyVM::InstructionSequence) && !RubyVM::InstructionSequence.of(method)
                  entry[:attribute_writer] = true
                end
                found[[singleton, name]] ||= entry
              end
            end
          end
        end
        found.values.sort_by { [_1[:singleton] ? 1 : 0, _1[:name]] }
      end

      # @rbs mod: untyped
      #: (untyped) -> Hash[Symbol, untyped]?
      def record(mod)
        return nil unless mod.is_a?(Class)

        # The RBS of a Data class's singleton has no members, though Ruby's
        # does.
        record = mod #: untyped
        if Reflect.ask(mod, :<, Data)
          { kind: "data", fields: record.members.map(&:to_s), keyword_init: nil, plain_super: false }
        # `class Row < Struct` has no members until a call of its new makes a
        # class with some.
        elsif Reflect.ask(mod, :<, Struct) && Reflect.ask(mod, :singleton_class).method_defined?(:members)
          { kind: "struct", fields: record.members.map(&:to_s), keyword_init: record.keyword_init?, plain_super: plain_super?(mod) }
        end
      end

      # Whether super in the initialize of a class reaches the one that Ruby
      # wrote for Struct. The ancestors say so of a module that no name
      # reaches too, which the lists of what a class mixes in leave out.
      # @rbs mod: untyped
      #: (untyped) -> bool
      def plain_super?(mod)
        behind = Reflect.ancestors_of(mod).drop_while { !Reflect.same?(_1, mod) }.drop(1)
        first = behind.find { |one| Reflect.ask(one, :private_method_defined?, :initialize, false) || Reflect.ask(one, :method_defined?, :initialize, false) }
        Reflect.same?(first, Struct) && Reflect.ask(Struct, :instance_method, :initialize).source_location.nil?
      end
    end

    # What the loaded app answers about each name sigfactory asks about: the
    # classes and modules the app's own signature files declare, and the
    # methods and constants they declare of each. A class or module is
    # looked up one segment at a time, each in the one before alone, so a
    # name the app does not define is not found through an ancestor, as
    # Object.const_get("A::String") finds ::String.
    class Answers
      # @rbs @request: Hash[String, Hash[String, untyped]]
      # @rbs @modules: Array[untyped]?

      # What a lookup gives when loading the constant raised, or when it is
      # an old name of another, which answers for none of its own.
      UNLOADABLE = Object.new.freeze #: Object

      # The names of the classes and modules a name of the app's is looked
      # up in, and the methods and constants asked about each.
      # @rbs request: Hash[String, Hash[String, untyped]]
      def initialize(request) #: void
        @request = request
        @modules = nil #: Array[untyped]?
      end

      #: () -> Array[Hash[Symbol, untyped]]
      def read = @request.sort.map { |name, asked| answer(name, asked) }

      private

      # @rbs name: String
      # @rbs asked: Hash[String, untyped]
      #: (String, Hash[String, untyped]) -> Hash[Symbol, untyped]
      def answer(name, asked)
        instance = asked.fetch("instance") #: Array[String]
        singleton = asked.fetch("singleton") #: Array[String]
        constants = asked.fetch("constants") #: Array[String]
        none = [] #: Array[String]
        ancestors = asked.fetch("ancestors") ? none : nil
        found = lookup(name)
        unless Module === found
          return { name: name, kind: Reflect.same?(found, UNLOADABLE) ? "unloadable" : "missing", superclass: nil, ancestors: ancestors, singleton_ancestors: ancestors,
                   method_missing: false, singleton_method_missing: false, descendants: false,
                   instance_methods: instance.to_h { [_1, nil] }, singleton_methods: singleton.to_h { [_1, nil] }, constants: constants.to_h { [_1, false] } }
        end

        define_attribute_methods(found)
        below = modules.select { Reflect.ask(_1, :<, found) }
        {
          name: name,
          kind: found.is_a?(Class) ? "class" : "module",
          superclass: superclass_of(found),
          ancestors: ancestors && names(Reflect.ancestors_of(found)),
          singleton_ancestors: ancestors && names(found.singleton_class.ancestors),
          method_missing: missing?(Reflect.ancestors_of(found)),
          singleton_method_missing: missing?(found.singleton_class.ancestors),
          descendants: !below.empty?,
          instance_methods: instance.to_h { [_1, reply(found, _1, false, below)] },
          singleton_methods: singleton.to_h { [_1, reply(found, _1, true, below)] },
          constants: constants.to_h { [_1, constant?(found, _1)] }
        }
      end

      # The class or module of the name, nil when the app defines none, and
      # UNLOADABLE when loading it raised.
      # @rbs name: String
      #: (String) -> untyped
      def lookup(name)
        found = Object #: untyped
        name.split("::").each do |segment|
          return nil unless Module === found && Reflect.ask(found, :const_defined?, segment, false)

          found = Reflect.ask(found, :const_get, segment, false)
          return UNLOADABLE if Reflect.stands_in?(found)
        end
        Module === found ? found : nil
      rescue StandardError, ScriptError
        UNLOADABLE
      end

      # Every module and class in the process, read once: a method missing
      # on one may be defined below it.
      #: () -> Array[untyped]
      def modules = @modules ||= Reflect.modules

      # A model defines the methods of its attributes on first use; the
      # answer is about the model as a record of it sees it.
      # @rbs mod: untyped
      #: (untyped) -> void
      def define_attribute_methods(mod)
        return unless defined?(ActiveRecord::Base) && ActiveRecord::Base > mod

        mod.define_attribute_methods if !mod.abstract_class? && mod.table_exists?
      end

      # A class can override name, so it is read as Module defines it.
      # @rbs mod: untyped
      #: (untyped) -> String?
      def name_of(mod) = Module.instance_method(:name).bind_call(mod)

      # The names of the named modules.
      # @rbs modules: Array[untyped]
      #: (Array[untyped]) -> Array[String]
      def names(modules) = modules.filter_map { name_of(_1) }

      # The nearest named superclass: an anonymous one, such as the one
      # Data.define makes, has no name a signature can write.
      # @rbs mod: untyped
      #: (untyped) -> String?
      def superclass_of(mod)
        return nil unless mod.is_a?(Class)

        parent = Reflect.ask(mod, :superclass)
        while parent
          name = name_of(parent)
          return name if name

          parent = Reflect.ask(parent, :superclass) || break
        end
        nil
      end

      # Whether one of the ancestors below Object defines method_missing:
      # BasicObject's raises, and a gem's on Object or Kernel would make
      # every class answer every name.
      # @rbs ancestors: Array[untyped]
      #: (Array[untyped]) -> bool
      def missing?(ancestors)
        ancestors.take_while { !Reflect.same?(_1, Object) && !Reflect.same?(_1, BasicObject) }.any? do
          Reflect.ask(_1, :method_defined?, :method_missing, false) || Reflect.ask(_1, :private_method_defined?, :method_missing, false)
        end
      end

      # The method of the name on one side, "below" when the class or
      # module has none but one below it does, and nil otherwise. Class#new
      # hands its arguments to initialize, so its parameters are those.
      # @rbs mod: untyped
      # @rbs name: String
      # @rbs singleton: bool
      # @rbs below: Array[untyped]
      #: (untyped, String, bool, Array[untyped]) -> (Hash[Symbol, untyped] | String | nil)
      def reply(mod, name, singleton, below)
        holder = singleton ? mod.singleton_class : mod
        visibility = %w[public protected private].find { holder.public_send(:"#{_1}_method_defined?", name) }
        if visibility.nil? && !singleton && (model = relation_model(mod)) && model.singleton_class.public_method_defined?(name)
          return Reflect.method_fact(name, false, "public", model.singleton_class.instance_method(name))
        end
        unless visibility
          return below?(mod, name, singleton, below) ? "below" : nil
        end

        method = Reflect.ask(holder, :instance_method, name)
        method = Reflect.ask(mod, :instance_method, :initialize) if singleton && name == "new" && Reflect.same?(method.owner, Class)
        Reflect.method_fact(name, singleton, visibility, method)
      end

      # The model whose relations mix the module in: Active Record defines
      # each public class method of the model there when a relation is first
      # asked for it, so the module holds the ones that a run has called.
      # @rbs mod: untyped
      #: (untyped) -> untyped
      def relation_model(mod)
        return nil unless defined?(ActiveRecord::Delegation) && mod.instance_of?(ActiveRecord::Delegation.const_get(:GeneratedRelationMethods))

        model = lookup(name_of(mod).to_s.rpartition("::").first)
        model if model.is_a?(Class) && model < ActiveRecord::Base && Reflect.same?(model.const_get(:GeneratedRelationMethods, false), mod)
      end

      # Whether a class or module that descends from the given one or
      # includes it defines the method. A module's singleton methods reach
      # nothing that includes it, and a class's reach only its subclasses.
      # @rbs mod: untyped
      # @rbs name: String
      # @rbs singleton: bool
      # @rbs below: Array[untyped]
      #: (untyped, String, bool, Array[untyped]) -> bool
      def below?(mod, name, singleton, below)
        return false if singleton && !mod.is_a?(Class)

        below.any? do |lower|
          next false if singleton && (!lower.is_a?(Class) || Reflect.ask(lower, :singleton_class?))

          holder = singleton ? lower.singleton_class : lower
          Reflect.ask(holder, :method_defined?, name) || Reflect.ask(holder, :private_method_defined?, name)
        end
      end

      # A constant the class or module reaches by its own name: its own, or
      # an ancestor's below Object, as Ruby finds A::B.
      # @rbs mod: untyped
      # @rbs name: String
      #: (untyped, String) -> bool
      def constant?(mod, name)
        [mod, *Reflect.ancestors_of(mod).take_while { !Reflect.same?(_1, Object) }].any? { Reflect.ask(_1, :const_defined?, name, false) }
      rescue NameError
        false
      end
    end

    # @rbs option: untyped
    # @rbs name: String
    #: (untyped, String) -> String?
    def self.affix(option, name)
      return nil unless option

      option == true ? name : option.to_s
    end

    # @rbs enum: Hash[Symbol, untyped]
    #: (Hash[Symbol, untyped]) -> Array[String]
    def self.enum_names(enum)
      prefix = enum[:prefix]&.then { "#{_1}_" }
      suffix = enum[:suffix]&.then { "_#{_1}" }
      enum[:values].map { |label| "#{prefix}#{label.gsub(/[\W&&[:ascii:]]+/, "_")}#{suffix}" }
    end

    # Scopes are the class methods `scope` defined. An enum's own scopes are
    # the enum's, so they are left out.
    # @rbs klass: untyped
    # @rbs enums: Array[Hash[Symbol, untyped]]
    #: (untyped, Array[Hash[Symbol, untyped]]) -> Array[String]
    def self.scopes(klass, enums)
      named = Reflect.ask(klass, :methods).select do |name|
        method = Reflect.ask(klass, :method, name)
        file, = method.source_location
        file&.end_with?("active_record/scoping/named.rb") && method.owner.singleton_class?
      end
      enum_scopes = enums.select { _1[:scopes] }.flat_map do |enum|
        enum_names(enum).flat_map { |base| [base, "not_#{base}"] }
      end
      (named.map(&:to_s) - enum_scopes).sort
    end
  end
end
