# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"
require "prism"
require "set"
require_relative "closed_world"
require_relative "facts"
require_relative "rails/job_records"
require_relative "parameters"
require_relative "redefined"
require_relative "results"
require_relative "trees"

module Sigfactory
  # The parameters of a job's `perform` and of a mailer's action, from every
  # call that names the job or the mailer. It is pure: the methods, the texts
  # of the app, and the calls the checker found in them in, a decision per
  # parameter out. Parameters does the deciding; this says which calls run
  # the method and what each of them passes.
  #
  #     PackJob.perform_later(order)            # runs PackJob#perform later
  #     PackJob.set(wait: 1.hour).perform_later(order)
  #     PackJob.new(order)                      # when someone enqueues it
  #     ShopMailer.packed(order).deliver_later  # runs ShopMailer#packed later
  #
  # What goes through the queue comes back as Active Job makes it anew: a
  # record as the saved one that `find` gives, a list as a new list, a
  # String of another class as a String. A class that is not on that list
  # leaves the parameter untyped.
  #
  # A job and a mail are run by their class. So what matters is where the class
  # goes: a job whose class the app hands to other code as a value, or names in
  # a schedule, may run with anything, and so may one whose `arguments` the
  # app's code changes. A mailer whose class goes nowhere is reached by the
  # calls written on it alone, whatever else has a method of the same name.
  # That Active Job runs the method with what the call passed is the booted
  # app's and the contracts' to say, in each method's open reason
  # (Signatures::Writer#own_deliveries).
  #
  # One change of the arguments keeps a type: an `around_perform` that puts
  # the record in the place of its id (JobRecords). perform then gets the
  # record where the call passes the id.
  #
  # It knows Prism, and nothing of the checker, Rails, or files.
  class Performed
    # The calls that name a job by its class. `new` runs nothing, but the job
    # it makes may be enqueued anywhere, with the arguments it holds.
    LATER = "perform_later" #: String
    ROAD = [LATER, "perform_now", "new"].freeze #: Array[String]
    # The calls that run a method of their receiver, or hand it out, by a name.
    NAMED = [*ClosedWorld::SENDS, *ClosedWorld::TRIES, *ClosedWorld::METHOD_OBJECTS].freeze #: Array[Symbol]

    # The calls that make a job's arguments from data.
    REVIVES = %w[deserialize execute].freeze #: Array[String]

    # The words that name a method on the way, which a symbol may call.
    NAMES = %w[perform_later perform_now deserialize execute arguments arguments= @arguments serialized_arguments= @serialized_arguments job_class].freeze #: Array[String]

    # The names that reach the arguments of any job, or of a mail (`@args`),
    # whatever they are said to.
    CHANGES = %w[arguments= @arguments serialized_arguments= @serialized_arguments @args instance_values delivery_job=].freeze #: Array[String]

    # Active Job's test helpers and rspec-rails' matchers, which compare the
    # class they are handed with that of an enqueued job, and the calls that
    # name a group of tests or say what a stub stands for.
    HELPERS = %i[assert_enqueued_with assert_performed_with assert_enqueued_jobs assert_performed_jobs assert_no_enqueued_jobs assert_no_performed_jobs
                 perform_enqueued_jobs have_enqueued_job enqueue_job have_been_enqueued have_performed_job perform_job have_been_performed
                 have_enqueued_mail have_enqueued_email enqueue_mail enqueue_email assert_enqueued_email_with
                 tests expect allow describe context is_a? kind_of? instance_of? assert_instance_of assert_kind_of].to_set.freeze #: Set[Symbol]

    # The calls that say which method a stub stands for, and call none.
    STUBS = %i[receive have_received expects stubs].to_set.freeze #: Set[Symbol]

    # The matchers whose second argument names a mailer's action.
    MAILED = %i[have_enqueued_mail have_enqueued_email enqueue_mail enqueue_email assert_enqueued_email_with].to_set.freeze #: Set[Symbol]

    # The macros of Active Job whose block takes the job first.
    CALLBACKS = %i[before_enqueue around_enqueue after_enqueue before_perform around_perform after_perform retry_on discard_on after_discard].to_set.freeze #: Set[Symbol]

    # The blocks that run where they are written, on the self around them.
    PLAIN_BLOCKS = [*Parameters::ITERATORS.map(&:to_sym), :transaction, :with_lock].to_set.freeze #: Set[Symbol]

    # The classes whose callbacks run around a job of the app and around
    # Action Mailer's delivery.
    DELIVERS = %w[::ActiveJob::Base ::ActionMailer::MailDeliveryJob].freeze #: Array[String]

    # The words by which a page may run a job that it does not name.
    PAGE_RUNS = /\b(?:perform_later|perform_now|serialized_arguments)\b|\barguments\s*(?:=|<<|\[|\.)/ #: Regexp

    # The files that no one runs.
    PROSE = %w[.md .markdown .txt .log .rdoc].freeze #: Array[String]

    # The files whose capitalized words are no constants.
    DATA = %w[.yml .yaml .json .csv .css .js .svg .html].concat(PROSE).freeze #: Array[String]

    # What Active Job gives back as it was: Results.union sorts the rest.
    KEPT = %w[nil bool true false ::Integer ::Float ::String ::Symbol].freeze #: Array[String]

    # A list comes back as a list and a hash as a hash, whatever is in them:
    # Active Job takes each value in them on its own, and raises for one that
    # it cannot pack.
    HASH = "::Hash[untyped, untyped]" #: String

    # A record that is not saved yet, as a type says it.
    UNSAVED = /\A(::[\w:]+) & \1::_Unsaved\z/ #: Regexp

    # What gives the class of something, or a class by its name.
    SOURCES = %i[class constantize safe_constantize const_get descendants subclasses superclass each_object job_class].to_set.freeze #: Set[Symbol]

    # The calls on a class or a list of them that give it on.
    KEEPS = %i[tap then yield_self itself dup clone each map flat_map select filter reject find first last sort sort_by index_by group_by to_a [] fetch sample].to_set.freeze #: Set[Symbol]

    # The calls whose block runs on the class they are sent to.
    ON_CLASS = %i[class_eval class_exec instance_eval instance_exec module_eval module_exec singleton_class].to_set.freeze #: Set[Symbol]

    # The calls that give a class a method while the app runs, whose body no
    # reading of the class shows.
    ADDS = %i[define_singleton_method define_method extend include prepend alias_method remove_method undef_method attr attr_reader attr_writer attr_accessor].to_set.freeze #: Set[Symbol]

    # The parts of Rails between the call of a job or a mail and its method.
    RAILS = /\A(?:::)?(?:ActiveJob|ActionMailer|AbstractController|GlobalID)(?:::|\z)(?!QueueAdapters)(?!.*(?:Error|Test\w*|Preview|Railtie|LogSubscriber|VERSION)\z)/ #: Regexp

    # The parts that hold the methods between a job and its arguments: a module
    # of another name there belongs to the library that wrote it.
    HOLDERS = /\A(?:ActiveJob::(?:Base|Core|Arguments|Enqueuing|Execution|Callbacks|Exceptions|Serializers|ConfiguredJob|Continuable)|ActionMailer::(?:Base|MessageDelivery|MailDeliveryJob|Parameterized)|AbstractController::(?:Base|Callbacks)|GlobalID::(?:Locator|Identification))\b/ #: Regexp

    # What the code of an app calls on them without a change of what a job or
    # a mail gets. Any other call may be one.
    STEADY = [*CALLBACKS, *%i[queue_adapter queue_adapter= queue_adapter_name logger logger= deliveries default_url_options default_url_options= delivery_method
                              delivery_method= perform_deliveries perform_deliveries= raise_delivery_errors raise_delivery_errors= smtp_settings smtp_settings=
                              asset_host asset_host= default perform_all_later version gem_version register_interceptor register_observer unregister_interceptor
                              unregister_observer rescue_from serializers serialize deserialize execute new perform_later perform_now locate locate_signed
                              locate_many locate_many_signed fetch parse find create name subclasses descendants nil? == < <= ===]].to_set.freeze #: Set[Symbol]

    # What gives the class itself, so that code may keep it.
    ITSELF = %i[tap then yield_self itself dup clone].to_set.freeze #: Set[Symbol]

    # The calls of a schema, as Rails writes them.
    TABLE_CALLS = %i[create_table create_virtual_table create_enum create_schema enable_extension add_foreign_key].freeze #: Array[Symbol]
    COLUMN_CALLS = %i[bigint binary blob bit boolean box check_constraint cidr citext column date datetime decimal enum exclusion_constraint float foreign_key hstore index inet
                      integer interval json jsonb macaddr numeric point primary_key string text time timestamp timestamptz tsvector unique_constraint uuid
                      virtual xml].freeze #: Array[Symbol]

    # The namespaces, whose parts a class that includes one names by the last
    # part alone.
    NAMESPACES = %w[ActiveJob ActionMailer AbstractController GlobalID].freeze #: Array[String]

    # The files that Rails loads while the app boots. A template is a file of
    # app/ that runs later.
    BOOTED = %r{\A(?:app/(?:[^/]+/)*[^/.]+|config/(?:application|environment|boot)|config/(?:environments|initializers)/(?:[^/]+/)*[^/]+)\.rb\z} #: Regexp

    # The calls on Rails' own configuration whose block runs while the app
    # boots, and the load hooks that have run once it has.
    BOOTS = %i[to_prepare before_configuration before_initialize before_eager_load after_initialize on_load configure].to_set.freeze #: Set[Symbol]
    HOOKS = %w[active_job action_mailer active_record before_configuration before_initialize before_eager_load after_initialize].freeze #: Array[String]

    # The load hooks whose block runs on a class of Rails that is no part of
    # the way, whenever Rails loads it.
    ASIDE = %w[active_record_sqlite3adapter active_record_postgresqladapter active_record_mysql2adapter active_record_trilogyadapter action_controller action_controller_base
               action_controller_api action_view action_cable action_cable_connection action_cable_channel action_dispatch_request action_dispatch_response action_text_content
               action_mailbox].freeze #: Array[String]

    # The calls of RSpec, and of Capybara in it, that make a group, and those whose block runs on an
    # object of one.
    GROUPS = %i[describe context shared_examples shared_examples_for shared_context feature].freeze #: Array[Symbol]
    EXAMPLES = %i[it specify example before after around let let! subject subject! scenario background].freeze #: Array[Symbol]

    # The parts of Active Record that work on tables, and give no record.
    TABLES = /\AActiveRecord::(?:Tasks|Migrator|Migration|Schema|SchemaDumper)(?:::|\z)/ #: Regexp

    # The constants whose lists are Ruby's own, so that the block of an
    # iterator on one runs at once.
    LISTS = %w[Dir Rails ENV].freeze #: Array[String]

    # What every class answers, so a method there may run on a job's class.
    ROOTS = %w[Class Module Object Kernel BasicObject].freeze #: Array[String]

    # What a class of Active Record finds a record by: its own name, and the
    # methods between find and the record.
    FINDS = %w[name to_s find where unscoped includes all relation default_scoped cached_find_by allocate instantiate instantiate_instance_of
               discriminate_class_for_record].freeze #: Array[String]

    # The methods that give a job, a mail, or a record another value once a
    # module puts its own in front.
    BETWEEN = %w[arguments arguments= serialize_arguments_if_needed deserialize_arguments_if_needed serialize_arguments deserialize_arguments arguments_serialized?
                 serialized_arguments= initialize serialize deserialize perform_now enqueue raw_enqueue _raw_enqueue _perform_job set retry_job run_callbacks new
                 perform_later job_or_instantiate execute process process_action method_for_action send_action method_missing with processed_mailer deliver_later
                 deliver_later! deliver_now deliver_now! enqueue_delivery to_global_id class].to_set.merge(FINDS).freeze #: Set[String]

    # The calls that take a word as data, and call no method by it.
    WORDS = %i[[] []= fetch dig key? delete slice except values_at to_s ==].to_set.freeze #: Set[Symbol]

    # The calls that say in words what a test is about.
    TITLES = %i[test it describe context specify should scenario feature].to_set.freeze #: Set[Symbol]

    # Where a call on the way is written. job is the constant it names, on
    # itself or through `set`, me the class whose instance is self there, and
    # owner the class around it, "" outside of any class and def. bare says
    # that the call names no receiver but self, and held is the instance
    # variable that is the receiver.
    Site = Data.define(
      :job, #: String?
      :me, #: String?
      :owner, #: String?
      :bare, #: bool
      :block, #: bool -- in a block that may run on another object
      :held #: String?
    )

    # The mailers and jobs by a class: each class with itself and the ones
    # below it, and the modules and classes whose code runs on one of them.
    Family = Data.define(
      :below, #: Hash[String, Array[String]]
      :homes #: Hash[String, Set[String]]
    )

    # A use of a job's `arguments` that is more than a read of one of them.
    # owner is the class it is written in where the job is one of that
    # class, and at the place of the one that is written, where the text says.
    Use = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String?
      :kind, #: String
      :at #: Integer?
    )

    # The block of a job's class that puts a record in the place of an id.
    Swapped = Data.define(
      :path, #: String
      :swap, #: JobRecords::Swap
      :model #: String
    )

    # What the callbacks of a job are changed by after the boot.
    UNWRAPS = /\b(?:skip_callback|reset_callbacks|set_callbacks|__callbacks|_perform_callbacks|__update_callbacks)\b/ #: Regexp

    # What one text holds.
    Text = Data.define(
      :sites, #: Hash[[Integer, String], Array[Site]]
      :handed, #: Array[[String, Integer]]
      :uses, #: Array[Use]
      :quiet, #: Array[[Integer, String]]
      :helped, #: Array[[String, Integer, Symbol]]
      :stubbed, #: Array[[Integer, String, Symbol]]
      :strings, #: Array[[String, Integer]]
      :codes, #: Array[[String, Integer]] -- the capitalized words that a longer string holds where code names a class
      :performs, #: Array[Integer] -- the lines where a call takes `perform` as the name of a method
      :opened, #: Array[[String, Integer]] -- a class that code changes after the boot
      :held, #: Array[[String, String]] -- a constant, with a class that the text puts in it, "?" where it does not say which
      :mixed, #: Array[[Array[String], Array[String]?]] -- a module, with the class or module that a call after its body mixes it into, nil where the text does not say, each by the names it may have there, innermost first
      :added, #: Array[[String, Array[String], Integer]] -- "module" or "method", and which one, or "other", that later code puts on an object the text does not show
      :module_defs, #: Array[[String, String]] -- a module, and a method it defines, "?" where a call makes the module
      :loose, #: Array[Integer] -- the lines where the class of any job or mailer may be a value
      :aimed, #: Array[[String, Integer, String, String]] -- a name's kind, line, and word, with the last name of the class it is said to
      :lent, #: Array[[String, Integer]] -- a class or module whose own object goes to other code
      :built, #: Set[String] -- the last name of a class that the text makes an object of
      :kept, #: Array[[[Integer, Symbol], Integer]] -- a local that holds the class of something, by where its scope starts and its name, with the line
      :passed, #: Set[[Integer, Symbol]] -- the locals that are more than a receiver somewhere
      :valued, #: Array[String] -- the last name of a module that is more than mixed in where it is named
      :made, #: Array[[String, String?]] -- an instance variable, with the constant whose new it is written from
      :defines, #: Set[Symbol]
      :reruns #: Array[String | Prism::Node | nil] -- the file that a later call may run again, or the local that holds its path, nil for any
    )

    # @rbs @jobs: Array[Parameters::Method]
    # @rbs @mailers: Array[Parameters::Method]
    # @rbs @below: Hash[String, Array[String]]
    # @rbs @homes: Hash[String, Set[String]]
    # @rbs @family: Hash[String, Array[String]]
    # @rbs @lent: Hash[[String, String], String]
    # @rbs @others: Hash[String, Text]
    # @rbs @booted: Set[String]
    # @rbs @gem_paths: bool
    # @rbs @defines: Set[Symbol]
    # @rbs @loose: String?
    # @rbs @run: String?
    # @rbs @lent_job: String?
    # @rbs @free: Set[Parameters::Method]
    # @rbs @actions: Set[String]
    # @rbs @indexed: Hash[String, String]
    # @rbs @possible_parents: Set[String]
    # @rbs @late_classes: Set[String]
    # @rbs @record_unions: bool
    # @rbs @records: Hash[String, Set[String]]
    # @rbs @selves: Hash[String, String?]
    # @rbs @home_names: Set[String]
    # @rbs @rooted: Set[String]
    # @rbs @spread: Set[String]
    # @rbs @opened: Hash[String, String]
    # @rbs @own_names: Set[String]
    # @rbs @mixed_names: Set[String]
    # @rbs @made: Hash[String, Array[String?]]
    # @rbs @texts: Hash[String, Text]
    # @rbs @performs: Hash[String, Parameters::Method]
    # @rbs @last: Hash[String, Array[String]]
    # @rbs @closed: Hash[String, String]
    # @rbs @quiet: Hash[[String, Integer, String], Integer]
    # @rbs @wrapped: Hash[String, Array[String]]
    # @rbs @swaps: Hash[String, Swapped]
    # @rbs @alone: Set[[String, Integer]]

    # jobs_of and mailers_of say which classes are jobs and mailers, lent why a
    # library may run a mailer's action once it holds the class, by owner
    # and name, selves the type of self in a def of each class and module of
    # the app whose objects are known, and records the models whose record
    # comes back through Active Record's own find, each with the last names of
    # the classes and modules that the find comes through. unread holds the texts
    # whose calls the checker does not give, and spoken the ones that are no
    # Ruby. wrapped holds, for each job, the place of each block that the
    # booted app runs around it on every run.
    # @rbs jobs: Array[Parameters::Method]
    # @rbs mailers: Array[Parameters::Method]
    # @rbs jobs_of: Family
    # @rbs mailers_of: Family
    # @rbs lent: Hash[[String, String], String]
    # @rbs selves: Hash[String, String?]
    # @rbs records: Hash[String, Set[String]]
    # @rbs texts: Hash[String, String]
    # @rbs unread: Hash[String, String]
    # @rbs spoken: Hash[String, String]
    # @rbs model_count: Integer
    # @rbs indexed: Hash[String, String]
    # @rbs wrapped: Hash[String, Array[String]]
    #: (jobs: Array[Parameters::Method], mailers: Array[Parameters::Method], jobs_of: Family, mailers_of: Family, lent: Hash[[String, String], String], selves: Hash[String, String?], records: Hash[String, Set[String]], texts: Hash[String, String], unread: Hash[String, String], spoken: Hash[String, String], model_count: Integer, ?indexed: Hash[String, String], ?wrapped: Hash[String, Array[String]]) -> void
    def initialize(jobs:, mailers:, jobs_of:, mailers_of:, lent:, selves:, records:, texts:, unread:, spoken:, model_count:, indexed: {}, wrapped: {})
      @indexed = indexed
      @wrapped = wrapped
      @jobs = jobs
      @mailers = mailers
      @below = jobs_of.below
      @homes = jobs_of.homes.merge(mailers_of.homes)
      @family = jobs_of.below.merge(mailers_of.below)
      @lent = lent
      @selves = selves
      @own_names = selves.keys.to_set { last(_1) } #: Set[String]
      @mixed_names = selves.filter_map { |name, type| last(name) if type != name }.to_set #: Set[String]
      @home_names = @homes.values.flat_map(&:to_a).to_set { last(_1) } #: Set[String]
      @records = records
      @possible_parents = Set.new #: Set[String]
      @late_classes = Set.new #: Set[String]
      @performs = jobs.flat_map { |job| job.callers.filter_map { |name| [name, job] if @below.key?(name) } }.to_h
      @last = @family.keys.group_by { _1.split("::").last.to_s }
      # A page whose Ruby is not known, as one that no render names, is read by
      # its words.
      pages = unread.reject { |_, text| Prism.parse_success?(text) }
      unread = unread.except(*pages.keys)
      spoken = spoken.merge(pages)
      @booted = booted(texts.merge(unread)) #: Set[String]
      # `Gem.bin_path` leads to a file of a gem, unless the app may give Gem
      # another one.
      @gem_paths = texts.merge(unread).values.none? { _1.scrub.gsub(/\bload\b[ (]*Gem\.bin_path\(/, "").match?(/\bbin_path\b|\bGem\s*(?:\|\||&&)?=(?![=~>])|:Gem\b/) } #: bool
      loop do
        @texts = texts.to_h { |path, text| [path, scan(path, text)] }
        @others = unread.to_h { |path, text| [path, scan(path, text)] } #: Hash[String, Text]
        # A file that runs again is no longer one of the boot alone.
        again = run_again([*@texts.values, *@others.values])
        break if again.empty?

        @booted -= again
      end
      every = @texts.merge(@others)
      @opened = every.flat_map { |path, text| text.opened.map { |name, line| [name, "#{path}:#{line}"] } }.reverse.to_h #: Hash[String, String]
      # A class that another constant holds is changed through that one too.
      held = every.values.flat_map(&:held)
      spread(held.map { |constant, klass| [klass, constant] }, @opened.keys.to_set).each do |klass|
        by, = held.find { |constant, one| one == klass && @opened.key?(constant) }
        @opened[klass] ||= @opened.fetch(by.to_s, @opened.values.first.to_s)
      end
      @records = records.reject { |_, names| @opened.key?("ActiveRecord::Base") || names.any? { |name| @opened.key?(name) } }
      # An inherited method can enqueue an instance of a subclass. A
      # change to any known record invalidates that evidence. A subclass
      # introduced after boot may not appear in records at all.
      models = records.values.flat_map(&:to_a).to_set
      parents = models | spread(held, models)
      models.merge(spread(held, models | Set["?"]))
      # A subclass with its own locator may already be missing from
      # found_records before any of the later changes are considered.
      complete = @records.size == model_count && @possible_parents.disjoint?(parents) &&
        @late_classes.disjoint?(models) && !@late_classes.include?("?")
      @record_unions = complete && every.none? do |path, text|
        source = (texts[path] || unread[path]).to_s
        source.include?("to_global_id") ||
          (!text.opened.empty? && text.defines.any? { |name| name == :class || FINDS.include?(name.to_s) })
      end
      mixed = every.values.flat_map(&:mixed).map { |name, host| [known(name), host && known(host)] } #: Array[[String, String?]]
      @rooted = spread(mixed, ROOTS.to_set) | ROOTS
      @spread = spread(mixed, Set[nil]) - @rooted
      # A module that is a value somewhere may be mixed into any object.
      valued = every.except(*every.keys.select { DATA.include?(File.extname(_1)) }).values.flat_map(&:valued).to_set
      @selves = @selves.to_h { |name, type| [name, type == name || !valued.include?(last(name)) ? type : nil] }
      @made = every.values.flat_map(&:made).group_by(&:first).transform_values { |rows| rows.map(&:last).uniq } #: Hash[String, Array[String?]]
      @defines = every.values.flat_map { _1.defines.to_a }.to_set #: Set[Symbol]
      @quiet = quiet
      at = every.find { |_, text| !text.loose.empty? }
      @loose = at && "#{at.first}:#{at.last.loose.first}" #: String?
      @loose ||= pages.find { |_, text| text.scrub.match?(/[.:](?:#{SOURCES.to_a.join("|")})\b/) }&.first
      # The class of a job that goes somewhere may be what a new is sent to too.
      @lent_job = @loose || jobs.filter_map { passed_on(_1) }.first #: String?
      @closed = {} #: Hash[String, String]
      run, = pages.find { |_, text| text.scrub.match?(PAGE_RUNS) }
      run &&= "#{run} may run a job or change its arguments, and the check does not read that file"
      late = added(every, mixed) || @opened["?"]
      run ||= "#{late} may change what Active Job hands on" if late
      @run = run #: String?
      by_name = every.find { |_, text| !text.performs.empty? }
      run ||= "#{by_name.first}:#{by_name.last.performs.first} takes perform as the name of a method, and may run any job" if by_name
      jobs.each { |job| (why = handed(job, spoken) || unread_run(job) || run || changed_late(job)) && @closed[job.owner] = why }
      @free = mailers.reject { handed(_1, spoken) || lent?(_1) }.to_set #: Set[Parameters::Method]
      changed = every.keys.any? { |path| (texts[path] || unread[path]).to_s.scrub.match?(UNWRAPS) } || pages.each_value.any? { _1.scrub.match?(UNWRAPS) }
      @swaps = changed ? {} : swapped(texts) #: Hash[String, Swapped]
      @alone = @swaps.empty? ? Set.new : JobRecords.performed_alone(texts.merge(unread)) #: Set[[String, Integer]]
    end

    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs unread: Hash[String, String] -- each word that a file with no answer of the checker may call a mailer's action by
    # @rbs unchecked: Hash[String, String] -- the same of the files that the checker failed on
    # @rbs defaults: Hash[[String, String, String], String]
    #: (Array[Parameters::Call], Array[Parameters::Name], Hash[String, String], Hash[String, String], Hash[[String, String, String], String]) -> Array[Parameters::Decision]
    def decide(calls, names, unread, unchecked, defaults)
      return [] if @jobs.empty? && @mailers.empty?

      names = without_quiet(names)
      lost = {} #: Hash[String, String]
      uses = changed(calls)
      handed = calls.select { takes_class?(_1) }
      jobs = @jobs.map do |job|
        why = job.open || @closed[job.owner] || named(job, names) || failed(job, unchecked) || uses.fetch([job.owner, nil], nil) || given_out(job, handed)
        job.with(open: why, callers: job.callers.flat_map { [_1, "singleton(#{_1})"] })
      end
      read = calls.find { _1.name == "args" && _1.receiver && _1.arguments.empty? && delivery?(_1) }
      rewritten = remade(calls)
      runs = performed(calls, lost)
      sent = mailed(calls, lost)
      # Most jobs take the same calls, and an app has many jobs.
      sorted = {} #: Hash[Array[Parameters::Call], Parameters::sorted]
      sorted.compare_by_identity
      decided = jobs.flat_map do |job|
        own = on_job(job, runs)
        Parameters.decide_public([job], own, aimed_at(job, names), {}, defaults: defaults, sorted: sorted[own] ||= Parameters.sorted(own))
      end
      decided += @mailers.flat_map do |mailer|
        why = read ? "the call at #{read.path}:#{read.line} takes the arguments of a delivery, which code may change" : rewritten
        if @free.include?(mailer) && !given_out(mailer, handed)
          mailer = mailer.with(open: mailer.open || why || unread_run(mailer) || changed_late(mailer))
          Parameters.decide_public([mailer], on_class(mailer, sent), aimed_at(mailer, names), unchecked, defaults: defaults)
        else
          mailer = mailer.with(open: @lent[[mailer.owner, mailer.name]] || mailer.open || why || changed_late(mailer))
          Parameters.decide_public([mailer], sent, names, unread, defaults: defaults, sorted: sorted[sent] ||= Parameters.sorted(sent))
        end
      end
      decided.map do |row|
        why = uses.fetch([row.owner, row.parameter], nil)
        next row.with(type: nil, reason: "#{why}, so sigfactory leaves it untyped") if why && row.type

        place = row.reason.to_s[/\Athe value passed at (\S+) is untyped/, 1]
        klass = place && lost.fetch(place, nil)
        klass ? row.with(reason: "the value passed at #{place} goes through Active Job, which sigfactory does not know to give back #{klass}, so sigfactory leaves it untyped") : row
      end
    end

    private

    # The calls as calls of `perform`: one for each method that a call on the
    # way runs, and one with no known receiver for a call that may name any
    # job. A call that the method cannot take raises before the body runs.
    # @rbs calls: Array[Parameters::Call]
    # @rbs lost: Hash[String, String]
    #: (Array[Parameters::Call], Hash[String, String]) -> Array[Parameters::Call]
    def performed(calls, lost)
      calls + calls.flat_map do |call|
        next [] unless ROAD.include?(call.name)

        classes, loose = named_by(call)
        named = classes.filter_map { @performs[_1] }.uniq
        # A block that writes an argument the call left out makes it one. An
        # unknown receiver is a job that is made already, or a class that
        # goes somewhere, which closes the job. Self may be any job's class.
        # One that only gets perform itself runs no block.
        alone = call.name == "new" && @alone.include?([call.path, call.line])
        short = (loose && (call.receiver.nil? || call.receiver == "self") ? @jobs : named).select { |job| !alone && !call.spread && @swaps.key?(job.owner) && call.arguments.size <= @swaps.fetch(job.owner).swap.at }
        # The id that a call on an unknown class passes comes as the record
        # to each job that finds one by it.
        found = loose ? @jobs.select { |job| @swaps.key?(job.owner) && finds?(job, call) } : [] #: Array[Parameters::Method]
        methods = (named | found).select { Parameters.takes?(_1, call) } - short
        next [] if methods.empty? && short.empty? && !loose

        call = own_self(call)
        # Active Job takes a job that it is handed in place of a new one.
        first = call.arguments.first&.last
        call = call.with(spread: "a job") if call.name != "new" && first && Results.arms(first).any? { @below.key?(_1) || _1 == "::ActiveJob::Base" }
        run = through(call, lost, call.name)
        rows = methods.map { |job| with_record(job, run).with(name: "perform", kind: "typed", reached: ["#{job.owner}#perform"], receiver: "const", receiver_type: job.owner) }
        rows += short.map { |job| run.with(name: "perform", kind: "typed", reached: ["#{job.owner}#perform"], receiver: "const", receiver_type: job.owner, spread: "fewer arguments than a callback of the job writes") }
        rows << run.with(name: "perform", kind: "untyped", reached: [], receiver: "const", receiver_type: "untyped") if loose
        rows
      end
    end

    # The calls with what a mailer's action gets: a delivery runs it now with
    # what the call passed, or later with what Active Job gives back.
    # @rbs calls: Array[Parameters::Call]
    # @rbs lost: Hash[String, String]
    #: (Array[Parameters::Call], Hash[String, String]) -> Array[Parameters::Call]
    def mailed(calls, lost)
      actions = @mailers.to_h { [_1.name, _1.forwarders] }
      ways = @mailers.group_by(&:name).transform_values { |all| all.flat_map(&:forwarders).to_set }
      return calls if actions.empty?

      calls.map do |call|
        forwarders = ways[call.name] or next call
        next call unless call.kind != "typed" || call.reached.empty? || call.reached.any? { forwarders.include?(_1) }

        through(own_self(call), lost, "mail").with(receiver: "const")
      end
    end

    # The block of each job, by the owner of its perform, that puts a record
    # in the place of an id. The booted app runs it around every class that
    # has the perform, one block a job, and the names it reads are Ruby's
    # class and the one model.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, Swapped]
    def swapped(texts)
      return {} if @defines.include?(:is_a?)

      places = @wrapped.values.flatten.to_set
      found = texts.flat_map do |path, text|
        JobRecords.scan(text).filter_map do |swap|
          next unless places.include?("#{path}:#{swap.line}") && @texts.fetch(path).uses.count { _1.line == swap.written } == 1
          next unless (model = model_named(swap.model)) && !named_again?(swap.id)

          Swapped.new(path:, swap:, model:)
        end
      end
      around = {} #: Hash[String, Swapped]
      @jobs.each do |job|
        one, *more = found.select { |each| job.callers.all? { |klass| runs?(klass, each) } }
        around[job.owner] = one if one && more.empty?
      end
      around
    end

    # @rbs klass: String
    # @rbs one: Swapped
    #: (String, Swapped) -> bool
    def runs?(klass, one) = @wrapped.fetch(klass, []).include?("#{one.path}:#{one.swap.line}") #: bool

    # The model that a constant in a job's class names, nil where another
    # class or a constant that code writes may have the name.
    # @rbs written: String
    #: (String) -> String?
    def model_named(written)
      name = "::#{written.delete_prefix("::")}"
      name if @records.key?(name) && !named_again?(name)
    end

    # Whether a job's class, or what it is made of, may hold another constant
    # of the name, or code writes one.
    # @rbs name: String
    #: (String) -> bool
    def named_again?(name)
      short = name.delete_prefix("::").split("::").first.to_s
      inside = @family.keys | @homes.values.flat_map(&:to_a)
      inside.any? { @selves.key?("#{_1}::#{short}") } || @texts.merge(@others).each_value.any? { |text| text.held.any? { |constant, _| last(constant) == short } }
    end

    # The call with what perform gets once the job's block has run: the model
    # for the class of its id, and each other class as it is. A type that
    # may hold an id under another name leaves the argument untyped.
    # @rbs job: Parameters::Method
    # @rbs call: Parameters::Call
    #: (Parameters::Method, Parameters::Call) -> Parameters::Call
    def with_record(job, call)
      swapped = @swaps[job.owner]
      return call if swapped.nil? || call.spread

      swap = swapped.swap
      arguments = call.arguments.each_with_index.map do |(node, type), index|
        next [node, type] unless index == swap.at

        arms = Results.arms(type)
        known = arms.all? { KEPT.include?(_1) || @records.key?(_1[UNSAVED, 1] || _1) }
        [known && !arms.include?(swap.id) ? node : "call", known ? Results.union(arms.map { _1 == swap.id ? swapped.model : _1 }.uniq) : "untyped"] #: [String, String]
      end
      call.with(arguments:)
    end

    # Whether the call passes the id in whose place the job's block puts the
    # record.
    # @rbs job: Parameters::Method
    # @rbs call: Parameters::Call
    #: (Parameters::Method, Parameters::Call) -> bool
    def finds?(job, call)
      swap = @swaps.fetch(job.owner).swap
      type = call.arguments[swap.at]&.last
      type ? Results.arms(type).include?(swap.id) : false
    end

    # The jobs whose class the call names, and whether it may name any.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> [Array[String], bool]
    def named_by(call)
      sites = @texts[call.path]&.sites&.fetch([call.line, call.name], nil) || []
      site = sites.first if sites.uniq.size == 1
      if site&.job
        found = @last.fetch(last(site.job.to_s), []).select { @below.key?(_1) }
        return [found, false] if found.size < 2
      end
      if call.receiver.nil? || call.receiver == "self"
        # Much is made by a bare new, which is a job's only where the class of
        # one goes somewhere, or its own code or a class of Ruby's holds the call.
        far = call.name == "new" && site&.owner && (site.block || on?(@spread, site.owner.to_s))
        classes = run_on(site&.owner)
        classes ||= [] if far && !on?(@rooted, site&.owner.to_s) #: Array[String]?
        return [classes.select { @below.key?(_1) }, true] if far && classes && @lent_job
        return classes ? [classes.select { @below.key?(_1) }, false] : [[], true]
      end

      loose = false
      classes = Results.arms(call.receiver_type || "untyped").flat_map do |arm|
        name = arm[/\Asingleton\((::[\w:]+)\)\z/, 1]
        if name == "::ActiveJob::Base" then @below.keys
        elsif name then call.receiver == "const" ? [name] : @below.fetch(name, [])
        else
          loose ||= !(arm == "nil" || (arm.match?(/\A::[A-Z][\w:]*(?:\[.*\])?\z/) && !UNKNOWN.include?(arm) && !arm.split("::").last.to_s.start_with?("_")))
          []
        end
      end
      # A new on an unknown value makes a job only where the class of one may
      # be a value. A perform_later is a job's all the same.
      [classes.uniq, loose && (call.name != "new" || !@lent_job.nil?)]
    end

    # The classes whose value may be the class of a job, or a job's call.
    UNKNOWN = [*Parameters::ANY, "::Class", "::Module", "::ActiveJob::ConfiguredJob", "::ActiveJob::Core::ClassMethods", "::ActiveJob::Enqueuing::ClassMethods"].freeze #: Array[String]

    # The call with the class in place of the word self, where the text says
    # whose object self is.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> Parameters::Call
    def own_self(call)
      sites = @texts[call.path]&.sites&.fetch([call.line, call.name], nil) || []
      me = @selves[sites.first&.me.to_s] if sites.map(&:me).uniq.size == 1
      return call unless me

      # A rule that holds the line doubts what its values are, never self.
      call.with(arguments: call.arguments.map { |node, type| [node, node == "self" ? me : own_value(type, me, call.name)] },
                keywords: call.keywords.transform_values { own_value(_1, me, call.name) })
    end

    # A local may hold the record itself on just one branch. Resolve only
    # a whole arm, leaving nested types to their own receiver. given_back
    # must still account for every value after deserialization.
    #: (String, String, String) -> String
    def own_value(type, me, name)
      return me if type == "self"
      return type unless @record_unions && name == LATER && @records.key?(me) && type.include?("self")

      arms = Results.arms(type)
      return type unless arms.size > 1 && arms.include?("self")
      arms.each do |arm|
        next if arm == "self" || @records.key?(arm)

        model = arm[UNSAVED, 1]
        return type unless model && @records.key?(model)
      end

      Results.union(arms.map { _1 == "self" ? me : _1 })
    end

    # The call with the types of what the method gets. The value itself
    # arrives by perform_now, what Active Job gives back by perform_later,
    # and either by a job that is only made here and by a mail.
    # @rbs call: Parameters::Call
    # @rbs lost: Hash[String, String]
    # @rbs way: String
    #: (Parameters::Call, Hash[String, String], String) -> Parameters::Call
    def through(call, lost, way)
      return call if way == "perform_now"

      given = lambda do |type|
        next type if Results.unwritten(type)

        back = given_back(type)
        next way == LATER ? back : Results.union([type, back]) if back

        lost["#{call.path}:#{call.line}"] ||= type
        "untyped"
      end
      call.with(arguments: call.arguments.map { |node, type| [node, given.(type)] }, keywords: call.keywords.transform_values { given.(_1) })
    end

    # The type of what Active Job gives back for a value of the type, nil
    # where that is not known.
    # @rbs type: String
    #: (String) -> String?
    def given_back(type)
      back = Results.arms(type).map do |arm|
        arm = arm[1...-1].to_s if Results.wrapped?(arm)
        if KEPT.include?(arm) || @records.include?(arm) then arm
        elsif arm == "::ActiveSupport::SafeBuffer" then "::String"
        elsif (record = arm[UNSAVED, 1]) then record if @records.include?(record)
        elsif (inner = arm[/\A::Array\[(.*)\]\z/m, 1])
          "::Array[#{given_back(inner) || "untyped"}]"
        elsif arm.match?(/\A\[.*\]\z/m) then "::Array[untyped]"
        elsif arm.match?(/\A(?:::Hash\[.*\]|\{.*\})\z/m) then HASH
        end
      end
      Results.union(back.compact) if back.all?
    end

    # Where the texts hand on the class of the method, or name it, so that
    # other code may run it whatever the calls say.
    # @rbs method: Parameters::Method
    # @rbs spoken: Hash[String, String]
    #: (Parameters::Method, Hash[String, String]) -> String?
    def handed(method, spoken)
      why = passed_on(method) and return why

      classes = classes_of(method)
      names = classes.to_set { last(_1) }
      [@texts, @others].each do |texts|
        texts.each do |path, text|
          said, line = text.strings.find { |said, _| names.include?(last(said)) && classes.any? { |one| one.end_with?("::#{said.delete_prefix("::")}") } }
          return "\"#{said}\" at #{path}:#{line} names the class, and something may run it by that name" if said
        end
      end
      [@texts, @others].each do |texts|
        texts.each do |path, text|
          said, line = text.codes.find { |said, _| names.include?(said) }
          return "a string at #{path}:#{line} names #{said} as code does, and something may run it" if said
        end
      end
      word = /(?<!\w)(?:#{names.map { Regexp.escape(_1) }.join("|")})(?!\w)/
      path, = spoken.find { |path, text| !PROSE.include?(File.extname(path)) && text.scrub.match?(word) }
      "#{path} names the class, and what reads that file may run it" if path
    end

    # The last names of the classes and of every class and module whose code
    # runs on one of them.
    # @rbs classes: Array[String]
    #: (Array[String]) -> Set[String]
    def around(classes) = classes.flat_map { @homes.fetch(_1, Set.new).to_a }.to_set { last(_1) }

    # The classes on which, or on whose objects, the code of a class or a
    # module runs, none for the top of a file. nil where the text does not
    # say which class or module it is.
    # @rbs owner: String?
    #: (String?) -> Array[String]?
    def run_on(owner)
      return if owner && (on?(@rooted, owner) || (on?(@spread, owner) && @homes.none? { |_, homes| homes.include?(owner) }))
      return [] if owner && !@home_names.include?(last(owner))

      @homes.filter_map { |name, homes| name if homes.include?(owner) } if owner && @selves.key?(owner)
    end

    # The modules that land on one of the hosts, by the module that holds them
    # too, each as known gives it.
    # @rbs mixed: Array[[String, String?]]
    # @rbs hosts: Set[String?]
    #: (Array[[String, String?]], Set[String?]) -> Set[String]
    def spread(mixed, hosts)
      found = Set.new #: Set[String]
      loop do
        more = mixed.filter_map { |name, host| name if !found.include?(name) && (hosts.include?(host) || (host && found.include?(host))) }
        return found if more.empty?

        found.merge(more)
      end
    end

    # The full name of the class or module, or its last part where the texts do
    # not settle it. Ruby looks in the classes above before the top of the
    # program, so a name found only there may be another one of that name.
    # @rbs names: Array[String]
    #: (Array[String]) -> String
    def known(names)
      short = last(names.first.to_s)
      root = names.last.to_s.delete_prefix("::")
      name = names.find { @selves.key?(_1) }
      return root if ROOTS.include?(root) && (name.nil? || name == names.last)
      return short if name.nil? || (names.size > 1 && name == names.last && @selves.keys.count { last(_1) == short } > 1)

      name
    end

    # Whether one of the names that known gave is the owner's.
    # @rbs names: Set[String]
    # @rbs owner: String
    #: (Set[String], String) -> bool
    def on?(names, owner) = names.include?(owner) || names.include?(last(owner))

    # Where code that may run after the boot changes an object that the text
    # does not show, which may be the class of a job or a part of Rails. Only
    # a change that is shown to put no method between a job and its arguments
    # is left out: a module of the app with no such method, its own and those
    # of the modules it includes, or a method of another name.
    # @rbs every: Hash[String, Text]
    # @rbs mixed: Array[[String, String?]]
    #: (Hash[String, Text], Array[[String, String?]]) -> String?
    def added(every, mixed)
      own = every.values.flat_map(&:module_defs).filter_map { |name, method| name if method == "?" || BETWEEN.include?(method) }.to_set
      between = own | mixed.filter_map { |name, host| host if host && (own.include?(name) || !name.start_with?("::")) }
      loop do
        more = mixed.filter_map { |name, host| host if host && between.include?(name) }.to_set - between
        break if more.empty?

        between |= more
      end
      every.each do |path, text|
        _, _, line = text.added.find do |how, names, _|
          case how
          when "module"
            name = known(names)
            name.start_with?("::") ? between.include?(name) : !@own_names.include?(name) || between.any? { last(_1) == name }
          when "method" then BETWEEN.include?(names.first.to_s)
          else true
          end
        end
        return "#{path}:#{line}" if line
      end
      nil
    end

    # Where code changes the class of the method, or one above it, after the
    # boot, whose state is all that the booted app tells.
    # @rbs method: Parameters::Method
    #: (Parameters::Method) -> String?
    def changed_late(method)
      name = (around(classes_of(method)) | classes_of(method).map { last(_1) }).find { @opened.key?(_1) } or return
      "#{@opened.fetch(name)} may change #{name} after the boot"
    end

    # Whether the code of a class or a module may run on one of the classes.
    # @rbs owner: String?
    # @rbs classes: Array[String]
    #: (String?, Array[String]) -> bool
    def reaches?(owner, classes) = run_on(owner)&.intersect?(classes) != false

    # Where Ruby code hands on the class of the method as a value.
    # @rbs method: Parameters::Method
    #: (Parameters::Method) -> String?
    def passed_on(method)
      above = around(classes_of(method))
      [@texts, @others].each do |texts|
        texts.each do |path, text|
          name, line = (text.handed + text.helped.filter_map { |name, line, helper| [name, line] if @defines.include?(helper) }).find { above.include?(_1.first) }
          return "#{path}:#{line} hands on #{name} as a value, and what takes it may run it" if name
        end
      end
      nil
    end

    # Whether an object of the method's class goes to other code.
    # @rbs method: Parameters::Method
    #: (Parameters::Method) -> bool
    def lent?(method)
      classes = classes_of(method)
      above = around(classes)
      names = classes.to_set { last(_1) }
      [@texts, @others].any? do |texts|
        texts.each_value.any? do |text|
          text.built.intersect?(names) || text.lent.any? { |owner, _| above.include?(last(owner)) && reaches?(owner, classes) }
        end
      end
    end

    # Why a file that the checker does not read may run the method, nil where
    # no call in one can name its class.
    # @rbs method: Parameters::Method
    #: (Parameters::Method) -> String?
    def unread_run(method)
      road = method.name == "perform" ? ROAD + REVIVES : [method.name]
      classes = classes_of(method)
      names = classes.to_set { last(_1) }
      @others.each do |path, text|
        text.sites.each do |(line, name), sites|
          next unless road.include?(name)

          reaches = sites.any? do |site|
            if site.job then names.include?(last(site.job.to_s)) || (REVIVES.include?(name) && last(site.job.to_s) == "Base")
            elsif site.bare then reaches?(site.owner, classes)
            else !(method.name == "perform" ? @lent_job : @loose).nil?
            end
          end
          return "the call of #{name} at #{path}:#{line} may run it, and the check does not read that file" if reaches
        end
        return "#{path} may change the arguments of a job, and the check does not read that file" if method.name == "perform" && !text.uses.empty?
      end
      nil
    end

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # @rbs method: Parameters::Method
    #: (Parameters::Method) -> Array[String]
    def classes_of(method) = method.callers.reject { _1.start_with?("singleton(") }

    # The names in the texts that something may call the method by. A symbol or
    # a string runs a method of the class only where the class, or code that
    # runs on it, takes it: `ShopMailer.send(:packed)`, or `after_action
    # :packed` in its body.
    # @rbs method: Parameters::Method
    # @rbs names: Array[Parameters::Name]
    #: (Parameters::Method, Array[Parameters::Name]) -> Array[Parameters::Name]
    def aimed_at(method, names)
      classes = classes_of(method)
      homes = around(classes)
      names.select do |name|
        next true unless %w[symbol string].include?(name.how)

        text = @texts[name.path] || @texts["#{name.path}.rb"] or next true
        (homes.include?(last(name.owner.to_s)) && reaches?(name.owner, classes)) || text.aimed.any? { |how, line, word, klass| how == name.how && line == name.line && word == name.name && homes.include?(klass) }
      end
    end

    # The calls that may run the job, without a `perform` on an instance
    # variable that every write in the app's texts makes a new object of
    # another class.
    # @rbs job: Parameters::Method
    # @rbs calls: Array[Parameters::Call]
    #: (Parameters::Method, Array[Parameters::Call]) -> Array[Parameters::Call]
    def on_job(job, calls)
      names = classes_of(job).to_set { last(_1) }
      left = calls.reject do |call|
        next false unless call.name == "perform" && call.kind != "typed"

        sites = @texts[call.path]&.sites&.fetch([call.line, "perform"], nil) || []
        next false unless sites.size == 1 && (held = sites.first&.held)

        made = @made.fetch(held, [])
        !made.empty? && made.all? { |klass| klass && !names.include?(last(klass)) }
      end
      left.size == calls.size ? calls : left
    end

    # The calls that may run an action of the mailer: one of its name on
    # another object runs that object's.
    # @rbs mailer: Parameters::Method
    # @rbs calls: Array[Parameters::Call]
    #: (Parameters::Method, Array[Parameters::Call]) -> Array[Parameters::Call]
    def on_class(mailer, calls)
      return calls if @loose

      classes = classes_of(mailer)
      names = classes.to_set { last(_1) }
      calls.reject do |call|
        # A send on an unknown value reaches no class that goes nowhere.
        next true if Parameters::BY_NAME.include?(call.name) && call.receiver && (call.kind != "typed" || Results.arms(call.receiver_type.to_s).all? { Parameters::ANY.include?(_1) }) && @texts.key?(call.path) && call.receiver != "const"
        # The params of another mailer answer for that one alone.
        others = call.reached.map { _1[/\A(.+)::_Parameterized#/, 1] }
        next true if call.kind == "typed" && !others.empty? && others.all? { _1 && !classes.include?(_1) }
        next false unless call.name == mailer.name && (call.kind != "typed" || call.reached.empty?)

        sites = @texts[call.path]&.sites&.fetch([call.line, call.name], nil)
        sites && sites.none? { |site| (site.bare && reaches?(site.owner, classes)) || (site.job && names.include?(last(site.job.to_s))) }
      end
    end

    # @rbs job: Parameters::Method
    # @rbs names: Array[Parameters::Name]
    #: (Parameters::Method, Array[Parameters::Name]) -> String?
    def named(job, names)
      name = aimed_at(job, names).find { %w[symbol string].include?(_1.how) && NAMES.include?(_1.name) } or return
      "#{name.how == "symbol" ? ":" : "a string "}#{name.name} at #{name.path}:#{name.line} may run #{job.owner} or change its arguments"
    end

    # @rbs job: Parameters::Method
    # @rbs unchecked: Hash[String, String]
    #: (Parameters::Method, Hash[String, String]) -> String?
    def failed(job, unchecked)
      word = ["perform", "perform_later", "perform_now", "arguments", *job.callers.map { _1.split("::").last.to_s }].find { unchecked.key?(_1) } or return
      "#{unchecked.fetch(word)} names #{word}, and the checker gave no answer for that file"
    end

    # The changes of a job's arguments, by the owner of the perform that they
    # reach and the parameter that takes the changed one, nil for all.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Hash[[String, String?], String]
    def changed(calls)
      types = calls.select { _1.name.start_with?("arguments") || _1.name == "with" }.group_by { [_1.path, _1.line] }
      found = {} #: Hash[[String, String?], String]
      @texts.each_value do |text|
        text.uses.each do |use|
          classes = @below.keys if use.owner == DELIVERS.first
          classes ||= use.owner ? @below.fetch(use.owner.to_s, []) : held(use, types.fetch([use.path, use.line], []))
          classes.filter_map { @performs[_1] }.uniq.each do |job|
            swapped = @swaps[job.owner]
            next if swapped && swapped.path == use.path && swapped.swap.written == use.line && swapped.swap.at == use.at

            leading = job.parameters.take_while { _1.kind == "req" }
            parameter = use.at && leading[use.at]&.name
            found[[job.owner, parameter]] ||= "#{use.path}:#{use.line} #{use.kind} the arguments of the job"
          end
        end
      end
      calls.each do |call|
        next unless REVIVES.include?(call.name) && (!call.arguments.empty? || call.spread)

        revived(call).filter_map { @performs[_1] }.uniq.each { |job| found[[job.owner, nil]] ||= "#{call.path}:#{call.line} may make the arguments of the job from data" }
      end
      found
    end

    # Where the texts may change what Action Mailer's delivery job hands on,
    # or make such a job themselves.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> String?
    def remade(calls)
      types = calls.select { _1.name.start_with?("arguments") || _1.name == "with" }.group_by { [_1.path, _1.line] }
      @texts.each do |path, text|
        use = text.uses.find { |use| use.owner ? DELIVERS.include?(use.owner) : delivers?(types.fetch([path, use.line], [])) }
        return "#{path}:#{use.line} #{use.kind} the arguments of a job, which may be a delivery" if use
      end
      @others.each { |path, text| return "#{path} may change the arguments of a delivery, and the check does not read that file" unless text.uses.empty? }
      [@texts, @others].each do |texts|
        texts.each do |path, text|
          text.sites.each do |(line, name), sites|
            made = sites.any? { |site| ((ROAD + REVIVES).include?(name) && last(site.job.to_s) == "MailDeliveryJob") || (REVIVES.include?(name) && site.job.to_s.end_with?("ActiveJob::Base")) }
            return "#{path}:#{line} may make a delivery with arguments of its own" if made
          end
        end
      end
      @run
    end

    # Whether a job on which one of the calls is made may be a delivery.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> bool
    def delivers?(calls)
      calls.empty? || calls.any? do |call|
        Results.arms(call.receiver_type || "untyped").any? do |arm|
          DELIVERS.include?(arm) || UNKNOWN.include?(arm) || arm.start_with?("::ActiveJob") || !(arm == "nil" || arm.match?(/\A::[A-Z][\w:]*(?:\[.*\])?\z/))
        end
      end
    end

    # The classes of the jobs that a call of `deserialize` or `execute` may
    # make the arguments of. Much else answers `execute`, so on an unknown
    # value it counts only where the class of a job may be a value.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> Array[String]
    def revived(call)
      any = call.name == "deserialize" || @lent_job ? @below.keys : [] #: Array[String]
      if call.receiver.nil? || call.receiver == "self"
        sites = @texts[call.path]&.sites&.fetch([call.line, call.name], nil) || []
        return sites.empty? ? any : sites.flat_map { run_on(_1.owner) || any }.uniq
      end

      Results.arms(call.receiver_type || "untyped").flat_map do |arm|
        name = arm[/\A(?:singleton\()?(::[\w:]+)\)?\z/, 1].to_s
        if name == "::ActiveJob::Base" then @below.keys
        elsif @below.key?(name) then @below.fetch(name)
        elsif UNKNOWN.include?(arm) then any
        else []
        end
      end.uniq
    end

    # The classes of the jobs whose arguments a use on a receiver may change.
    # @rbs use: Use
    # @rbs calls: Array[Parameters::Call]
    #: (Use, Array[Parameters::Call]) -> Array[String]
    def held(use, calls)
      return @below.keys if calls.empty?

      calls.flat_map do |call|
        Results.arms(call.receiver_type || "untyped").flat_map do |arm|
          next @below.fetch(arm) if @below.key?(arm)

          arm == "nil" || (arm.match?(/\A::[A-Z][\w:]*(?:\[.*\])?\z/) && !UNKNOWN.include?(arm) && !arm.start_with?("::ActiveJob")) ? [] : @below.keys
        end
      end.uniq
    end

    # A call that takes the class of the job as an argument, which the text
    # alone may not show, as `run(self.class)` and `run(job.class)`.
    # @rbs job: Parameters::Method
    # @rbs calls: Array[Parameters::Call] -- the ones that takes_class? names
    #: (Parameters::Method, Array[Parameters::Call]) -> String?
    def given_out(job, calls)
      types = @family.filter_map { |name, classes| "singleton(#{name})" if classes.intersect?(classes_of(job)) }
      call = calls.find do |call|
        [*call.arguments.map(&:last), *call.keywords.values].any? { |type| types.any? { type.include?(_1) } }
      end
      "the call of #{call.name} at #{call.path}:#{call.line} takes the class of a job, and may run it" if call
    end

    # Whether a call takes a class as a value, in a way that may run it.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def takes_class?(call)
      return false unless call.arguments.any? { _1.last.include?("singleton(") } || call.keywords.any? { _2.include?("singleton(") }

      !HELPERS.include?(call.name.to_sym) && !%w[== != === eql? equal?].include?(call.name)
    end

    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> bool
    def delivery?(call)
      call.kind != "typed" || Results.arms(call.receiver_type || "untyped").any? { UNKNOWN.include?(_1) || _1.include?("MessageDelivery") }
    end

    # The symbols that a stub or a matcher takes, which call nothing. Where
    # the app defines a method of such a name itself, they count.
    #: () -> Hash[[String, Integer, String], Integer]
    def quiet
      found = Hash.new(0) #: Hash[[String, Integer, String], Integer]
      @texts.each do |path, text|
        text.quiet.each { |line, name| found[[path, line, name]] += 1 } unless @defines.intersect?(MAILED)
        text.stubbed.each { |line, name, stub| found[[path, line, name]] += 1 unless @defines.include?(stub) }
      end
      found
    end

    # @rbs names: Array[Parameters::Name]
    #: (Array[Parameters::Name]) -> Array[Parameters::Name]
    def without_quiet(names)
      left = @quiet.dup
      names.reject do |name|
        key = [name.path, name.line, name.name.to_s] #: [String, Integer, String]
        next false unless name.how == "symbol" && left.fetch(key, 0).positive?

        left[key] = left.fetch(key) - 1
        true
      end
    end

    # What a walk carries down the tree: the names of the classes around the
    # node, whether self is an object of the innermost one, a parameter of a
    # callback's block that holds the job, and the call whose argument the
    # node is part of.
    Frame = Data.define(
      :nesting, #: Array[String]
      :kind, #: String -- "class", "module", or "top"
      :me, #: bool
      :body, #: bool
      :block, #: bool -- in a block that may run on another object than the one around it
      :own, #: bool -- in a block that the class of a job or a mailer is handed
      :late, #: bool -- in code that may run after the boot
      :fresh, #: bool -- in a block that runs on a class or a module that the call makes, or on one of Rails that is no part of the way
      :setup, #: Symbol? -- the parameter that holds RSpec's configuration
      :jobs, #: Array[Symbol]
      :call, #: Symbol?
      :to, #: String? -- the last name of the class that a call around the node is made on
      :scopes #: Array[Integer] -- where each scope of locals around the node starts
    )

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Text
    def scan(path, text)
      found = Text.new(sites: {}, handed: [], uses: [], quiet: [], helped: [], stubbed: [], strings: [], codes: [], performs: [], opened: [], held: [], mixed: [], added: [], module_defs: [], loose: [], aimed: [], lent: [], built: Set.new, kept: [], passed: Set.new, valued: [], made: [], defines: Set.new, reruns: [])
      tree = Trees.parse(text).value
      return found if schema?(tree)

      walk(tree, nil, Frame.new(nesting: [], kind: "top", me: false, body: true, block: false, own: false, late: false, fresh: false, setup: nil, jobs: [], call: nil, to: nil, scopes: []), path, text.include?("and_wrap_original"), found)
      found.reruns.map! { _1.is_a?(Prism::LocalVariableReadNode) ? file_of(only_value(tree, _1)) : _1 }
      found.kept.each { |local, line| found.loose << line if found.passed.include?(local) }
      found
    end

    # Whether a text is a schema as Rails writes one, whose strings name
    # tables and columns: a table of a queue has a column "arguments".
    # @rbs tree: Prism::ProgramNode
    #: (Prism::ProgramNode) -> bool
    def schema?(tree)
      call = tree.statements.body.first
      return false unless tree.statements.body.size == 1 && call.is_a?(Prism::CallNode) && call.name == :define && call.block.is_a?(Prism::BlockNode)
      return false unless call.receiver&.slice.to_s.match?(/\A(?:::)?ActiveRecord::Schema(?:\[[\d.]+\])?\z/)

      left = [] #: Array[Prism::Node]
      left.push(call.block)
      left.push(call.arguments) if call.arguments
      left.all? do |node|
        left.concat(node.compact_child_nodes)
        case node
        when Prism::CallNode then node.receiver.nil? ? TABLE_CALLS.include?(node.name) : node.receiver.is_a?(Prism::LocalVariableReadNode) && COLUMN_CALLS.include?(node.name)
        else !constant?(node) && !node.is_a?(Prism::DefNode) && !node.is_a?(Prism::SingletonClassNode) && !node.is_a?(Prism::ClassNode) && !node.is_a?(Prism::ModuleNode)
        end
      end
    end

    # A def that code gives to one object, as a row of the changes. The object
    # may be a job or the class of one, and a call on self in such a def is
    # then one of the calls between it and its arguments. So is one by a name
    # that the def computes. A call on a constant is read as anywhere else.
    # @rbs node: Prism::DefNode
    # @rbs line: Integer
    #: (Prism::DefNode, Integer) -> [String, Array[String], Integer]
    def on_object(node, line)
      own = node.slice.gsub(/(?<![\w.])[A-Z][\w:]*\.\w+/, "")
      own.match?(/arguments|\b(?:#{Regexp.union(ROAD + REVIVES)})\b/) || node.slice.include?("arguments") || computes?(node) ? ["other", [], line] : ["method", [node.name.to_s], line]
    end

    # Whether code in the def runs a method, or takes one, by a name that is
    # not written there, or by one that itself takes a name.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def computes?(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.any? do |each|
        nodes.concat(each.compact_child_nodes)
        next false unless each.is_a?(Prism::CallNode) && NAMED.include?(each.name)

        first = each.arguments&.arguments&.first or next false
        name = first.unescaped if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
        name.nil? || NAMED.include?(name.to_sym)
      end
    end

    # The one value that a text gives a local which it then hands to File and
    # to `load` alone, as Bundler's scripts do with the path of their own.
    # @rbs tree: Prism::Node
    # @rbs read: Prism::LocalVariableReadNode
    #: (Prism::Node, Prism::LocalVariableReadNode) -> Prism::Node?
    def only_value(tree, read)
      nodes = [tree] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      every = nodes #: Array[untyped]
      named = every.select { _1.respond_to?(:name) && _1.name == read.name }
      writes, reads = named.partition { !_1.is_a?(Prism::LocalVariableReadNode) }
      calls = nodes.grep(Prism::CallNode) #: Array[Prism::CallNode]
      given = calls.select { _1.receiver.nil? ? _1.name == :load : _1.receiver&.slice == "File" }.flat_map { _1.arguments&.arguments.to_a }
      plain = calls.none? { _1.name == :binding || _1.name.end_with?("eval") } && reads.all? { |each| given.any? { _1.equal?(each) } }
      writes.first.value if plain && writes.size == 1 && writes.first.is_a?(Prism::LocalVariableWriteNode)
    end

    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs frame: Frame
    # @rbs path: String
    # @rbs wraps: bool
    # @rbs found: Text
    #: (Prism::Node, Prism::Node?, Frame, String, bool, Text) -> void
    def walk(node, parent, frame, path, wraps, found)
      line = node.location.start_line
      frame = frame.with(scopes: [*frame.scopes, node.location.start_offset]) if node.respond_to?(:locals)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        nesting = name.start_with?("::") ? [name.delete_prefix("::")] : frame.nesting + [name]
        inner = Frame.new(nesting:, kind: node.is_a?(Prism::ClassNode) ? "class" : "module", me: false, body: true, block: false, own: false, late: false, fresh: false, setup: nil, jobs: [], call: nil, to: nil, scopes: [])
        # Opening an existing model or inheriting from one after boot can
        # redirect lookup by an alias or a generated method with no def.
        unless boot?(path, frame)
          @late_classes << last(name)
          if node.is_a?(Prism::ClassNode) && (base = node.superclass)
            if constant?(base)
              @late_classes << last(base.slice)
            else
              # Only a versioned migration that the boot resolved to a
              # Rails migration class has a known non-record superclass.
              indexed = frame.nesting.empty? ? Outline.indexed(base) : nil
              resolved = indexed ? @indexed[indexed] : nil
              @late_classes << "?" unless indexed && indexed.match?(/\AActiveRecord::Migration\[\d+\.\d+\]\z/) &&
                resolved && resolved.match?(/\AActiveRecord::Migration::(?:Current|Compatibility::V\d+_\d+)\z/)
            end
          end
        end
        if HOLDERS.match?(nesting.join("::")) && !boot?(path, frame) && node.body
          found.uses << late(path, line)
        end
        # A file that the boot leaves out may open a class of the app again.
        found.opened << [opened_name(node.constant_path, frame), line] if !boot?(path, frame) && node.body && node.body.slice.scan(/\bdef (?:self\.)?([a-z_]\w*[!?=]?)/).any? { |word,| BETWEEN.include?(word) }
        inner = inner.with(late: frame.late)
        walk(node.superclass, node, frame, path, wraps, found) if node.is_a?(Prism::ClassNode) && node.superclass && !constant?(node.superclass)
        walk(node.body, node, inner, path, wraps, found) if node.body
        return
      when Prism::SingletonClassNode
        unless constant?(node.expression) || node.expression.is_a?(Prism::SelfNode) || boot?(path, frame)
          inside = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body]
          # The object of the app itself is no job, whatever its methods are called.
          inside = inside.reject { _1.is_a?(Prism::DefNode) && on_object(_1, line).first == "method" } if node.expression.slice.delete_prefix("::") == "Rails.application"
          inside.each { |each| found.added << (each.is_a?(Prism::DefNode) && each.receiver.nil? ? on_object(each, line) : ["other", [], line]) }
        end
        frame = frame.with(me: false, body: false)
      when Prism::DefNode
        found.defines << node.name
        found.module_defs << ["::#{frame.nesting.join("::")}", node.name.to_s] if frame.kind == "module"
        held = node.receiver
        held = held.body if held.is_a?(Prism::ParenthesesNode)
        held = held.body.first if held.is_a?(Prism::StatementsNode)
        found.opened << [opened_name(held, frame), line] if constant?(held) && !boot?(path, frame)
        found.added << on_object(node, line) if held && !constant?(held) && !held.is_a?(Prism::SelfNode) && !boot?(path, frame)
        frame = frame.with(late: true, fresh: false, me: frame.kind != "top" && frame.body && node.receiver.nil?, body: false, block: frame.block, jobs: [], call: nil)
      when Prism::ConstantWriteNode, Prism::ConstantPathWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantPathOrWriteNode
        to = node.is_a?(Prism::ConstantPathWriteNode) || node.is_a?(Prism::ConstantPathOrWriteNode) ? last(node.target.slice) : node.name.to_s
        named = named_in(node.value)
        named.each { |one| found.held << [to, opened_name(one, frame)] }
        made = node.value.is_a?(Prism::CallNode) && constant?(node.value.receiver) && %i[new define].include?(node.value.name)
        found.held << [to, "?"] if named.empty? && !made
        # What a call makes the module of is not read.
        found.module_defs << ["::#{[*frame.nesting, to].join("::")}", "?"] unless constant?(node.value)
      when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
        found.held << [last(node.slice), "?"]
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        constant(node, parent, frame, path, found)
        node.compact_child_nodes.each { walk(_1, node, frame, path, wraps, found) unless constant?(_1) }
        return
      when Prism::SelfNode
        receives = parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
        found.uses << late(path, line) if !receives && frame.kind != "top" && frame.body && HOLDERS.match?(frame.nesting.join("::")) && !parent.is_a?(Prism::SingletonClassNode) && !parent.is_a?(Prism::DefNode)
        plain = receives || parent.is_a?(Prism::SingletonClassNode) || parent.is_a?(Prism::DefNode)
        found.lent << ["::#{frame.nesting.join("::")}", line] if frame.me && !plain
        found.handed << [last(frame.nesting.last.to_s), line] if frame.kind != "top" && !frame.me && !plain && @home_names.include?(last(frame.nesting.last.to_s))
      when Prism::SymbolNode
        reflected(node, parent, path, line, frame, found)
        found.aimed << ["symbol", line, node.unescaped, frame.to.to_s] if frame.to
      when Prism::StringNode
        reflected(node, parent, path, line, frame, found)
        found.aimed << ["string", line, node.unescaped, frame.to.to_s] if frame.to
        coded(node, path, line, frame, found)
        found.uses << late(path, line) if RAILS.match?(node.unescaped.scrub.strip) && !boot?(path, frame) && !(frame.call && (HELPERS | TITLES).include?(frame.call))
        found.strings << [node.unescaped.scrub.strip, line] if node.unescaped.scrub.strip.match?(/\A(?:::)?[A-Z][\w:]*\z/)
      when Prism::XStringNode
        coded(node, path, line, frame, found)
      when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode,
           Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
        unless node.is_a?(Prism::InstanceVariableReadNode)
          value = node.is_a?(Prism::InstanceVariableTargetNode) ? nil : node.value
          found.made << [node.name.to_s, (value.receiver&.slice if value.is_a?(Prism::CallNode) && value.name == :new && constant?(value.receiver))]
        end
        found.uses << use(path, line, frame, "may change", nil) if %i[@arguments @serialized_arguments].include?(node.name)
      when Prism::CallTargetNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
        name = node.is_a?(Prism::CallTargetNode) ? node.name.to_s.delete_suffix("=") : node.read_name.to_s
        found.uses << use(path, line, frame.with(kind: job?(node.receiver, frame) ? frame.kind : "other"), "changes", nil) if %w[arguments serialized_arguments].include?(name)
      when Prism::CallNode
        called(node, parent, frame, path, wraps, found)
        block = node.block
        node.compact_child_nodes.each do |child|
          if child.equal?(block) && block.is_a?(Prism::BlockNode)
            walk(child, node, in_block(node, block, frame, path), path, wraps, found)
          else
            walk(child, node, child.equal?(node.arguments) ? frame.with(call: node.name, to: (to = job_of(node.receiver)) ? last(to) : frame.to) : frame.with(call: nil), path, wraps, found)
          end
        end
        return
      when Prism::LocalVariableReadNode
        found.passed << local(node, frame) unless parent.is_a?(Prism::EmbeddedStatementsNode) || (parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !hands?(parent))
      when Prism::EmbeddedStatementsNode
        # A string takes the text of a value, and hands nothing on.
        node.statements&.body.to_a.each { walk(_1, node, frame, path, wraps, found) }
        return
      when Prism::LambdaNode
        frame = frame.with(me: false, body: false, late: true, call: nil)
      end
      node.compact_child_nodes.each { walk(_1, node, frame, path, wraps, found) }
    end

    # @rbs call: Prism::CallNode
    # @rbs block: Prism::BlockNode
    # @rbs frame: Frame
    # @rbs path: String
    #: (Prism::CallNode, Prism::BlockNode, Frame, String) -> Frame
    def in_block(call, block, frame, path)
      plain = frame.me && PLAIN_BLOCKS.include?(call.name)
      jobs = frame.jobs
      if CALLBACKS.include?(call.name) && call.receiver.nil? && frame.body && frame.kind == "class"
        given = block.parameters
        first = given.parameters&.requireds&.first if given.is_a?(Prism::BlockParametersNode)
        jobs = [first.name] if first.is_a?(Prism::RequiredParameterNode)
      end
      plainly = PLAIN_BLOCKS.include?(call.name)
      own = frame.own || (!plainly && constant?(call.receiver) && @last.key?(last(call.receiver&.slice.to_s)))
      if call.name == :configure && groups?(call, frame, path) && block.parameters.is_a?(Prism::BlockParametersNode)
        setup = block.parameters.parameters&.requireds&.first
      end
      frame.with(setup: setup.is_a?(Prism::RequiredParameterNode) ? setup.name : frame.setup, own: own, fresh: makes?(call) || groups?(call, frame, path) || aside?(call) || (frame.fresh && plainly), late: frame.late || !at_once?(call, path), me: plain, body: false, block: frame.block || !PLAIN_BLOCKS.include?(call.name), jobs: jobs, call: nil)
    end

    # Whether the block runs at once, or while the app boots. A method of the
    # app may keep the block of a call by any of these names, so it counts only
    # on what is Ruby's or Rails' own.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def at_once?(call, path)
      root = innermost(call.receiver)
      name = last(root&.slice.to_s) if constant?(root)
      return true if makes?(call)
      return !call.receiver.nil? if ON_CLASS.include?(call.name)
      if PLAIN_BLOCKS.include?(call.name)
        return LISTS.include?(name.to_s) || root.is_a?(Prism::ArrayNode) || root.is_a?(Prism::HashNode) || root.is_a?(Prism::ParenthesesNode) || root.is_a?(Prism::IntegerNode)
      end
      return false unless BOOTS.include?(call.name)
      return true if %w[Rails Application Reloader].include?(name.to_s)
      return hooked?(call) if call.name == :on_load

      path.start_with?("config/") && root.is_a?(Prism::CallNode) && root.name == :config && root.receiver.nil?
    end

    # Whether the block runs on a class or a module that the call makes, which
    # is no part of the way until something names it.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def makes?(call)
      name = call.receiver&.slice.to_s.delete_prefix("::")
      call.name == :new ? %w[Class Module Struct].include?(name) : call.name == :define && name == "Data"
    end

    # Whether the block runs in a group of RSpec or in its configuration: on a
    # class that RSpec makes, on an object of that class, or on RSpec's own.
    # @rbs call: Prism::CallNode
    # @rbs frame: Frame
    # @rbs path: String
    #: (Prism::CallNode, Frame, String) -> bool
    def groups?(call, frame, path)
      return false unless path.start_with?("spec/")

      top = call.receiver&.slice.to_s.delete_prefix("::") == "RSpec"
      return top || (call.receiver.nil? && (frame.fresh || frame.kind == "top")) if GROUPS.include?(call.name)
      return top if call.name == :configure

      frame.fresh && call.receiver.nil? && EXAMPLES.include?(call.name)
    end

    # Whether the call gives a block to a load hook that ran while the app
    # booted.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def hooked?(call)
      hook = call.arguments&.arguments&.first
      constant?(call.receiver) && last(call.receiver&.slice.to_s) == "ActiveSupport" && hook.is_a?(Prism::SymbolNode) && HOOKS.include?(hook.unescaped)
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def aside?(call)
      hook = call.arguments&.arguments&.first
      call.name == :on_load && call.receiver&.slice.to_s.delete_prefix("::") == "ActiveSupport" && hook.is_a?(Prism::SymbolNode) && ASIDE.include?(hook.unescaped)
    end

    # Whether the block of a load hook keeps the class that it runs on.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def keeps_self?(call)
      block = call.block
      return !block.nil? unless block.is_a?(Prism::BlockNode)

      given = block.parameters.is_a?(Prism::BlockParametersNode) ? block.parameters.parameters&.requireds.to_a : [] #: Array[Prism::Node]
      names = given.filter_map { _1.name if _1.is_a?(Prism::RequiredParameterNode) } #: Array[Symbol]
      left = [[block.body, nil]] #: Array[[Prism::Node?, Prism::Node?]]
      until left.empty?
        node, parent = left.pop
        next unless node

        own = node.is_a?(Prism::SelfNode) || (node.is_a?(Prism::LocalVariableReadNode) && names.include?(node.name)) || node.is_a?(Prism::ItLocalVariableReadNode)
        return true if own && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !ITSELF.include?(parent.name)) && !parent.is_a?(Prism::SingletonClassNode) && !parent.is_a?(Prism::DefNode)

        node.compact_child_nodes.each { left << [_1, node] }
      end
      false
    end

    # The classes that a value may hold: the constants in it that are no
    # receiver.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def named_in(node)
      return [node] if constant?(node)
      return [] if node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)

      left = node.receiver if node.is_a?(Prism::CallNode) && !KEEPS.include?(node.name) && !%i[singleton_class freeze].include?(node.name)
      node.compact_child_nodes.flat_map { |child| child.equal?(left) ? [] : named_in(child) }
    end

    # A name that a call by a name may reach the arguments of a job with.
    # @rbs node: Prism::SymbolNode | Prism::StringNode
    # @rbs parent: Prism::Node?
    # @rbs path: String
    # @rbs line: Integer
    # @rbs frame: Frame
    # @rbs found: Text
    #: (Prism::SymbolNode | Prism::StringNode, Prism::Node?, String, Integer, Frame, Text) -> void
    def reflected(node, parent, path, line, frame, found)
      word = node.unescaped
      key = parent.is_a?(Prism::AssocNode) && parent.key.equal?(node)
      passed = !key && !(frame.call && (STUBS | WORDS).include?(frame.call))
      found.performs << line if word == "perform" && passed && !(frame.call && (HELPERS | TITLES).include?(frame.call))
      return unless CHANGES.include?(word) || (word == "arguments" && passed)

      found.uses << use(path, line, frame.with(kind: "other"), "may change", nil)
    end

    # The words of a string that may be code, or a line for a shell: the
    # classes it calls something on or hands on, and all that it names where
    # a call runs it. "PackJob failed" is a sentence.
    # @rbs node: Prism::StringNode | Prism::XStringNode
    # @rbs path: String
    # @rbs line: Integer
    # @rbs frame: Frame
    # @rbs found: Text
    #: (Prism::StringNode | Prism::XStringNode, String, Integer, Frame, Text) -> void
    def coded(node, path, line, frame, found)
      return if frame.call && TITLES.include?(frame.call)

      said = node.unescaped.scrub
      runs = frame.call && ClosedWorld::STRING_EVALS.include?(frame.call)
      words = said.scan(runs ? /(?<!\w)([A-Z]\w*)/ : /(?<!\w)([A-Z]\w*)(?=\s*(?:&?\.\s*[a-z_]|[,)\]}|]))|(?<=[(,=\[{|&]|[(,=\[{|&]\s)([A-Z]\w*)/).flatten.compact
      found.uses << late(path, line) if runs && said.match?(/\b(?:ActiveJob|ActionMailer|GlobalID)\b/)
      words.uniq.each { found.codes << [_1, line] if @last.key?(_1) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

    # A constant that may be a job's class: as a receiver it runs what the
    # call says, and as an argument of a test's helper nothing.
    # @rbs node: Prism::ConstantReadNode | Prism::ConstantPathNode
    # @rbs parent: Prism::Node?
    # @rbs frame: Frame
    # @rbs path: String
    # @rbs found: Text
    #: (Prism::ConstantReadNode | Prism::ConstantPathNode, Prism::Node?, Frame, String, Text) -> void
    def constant(node, parent, frame, path, found)
      name = node.name.to_s
      if parent.is_a?(Prism::LocalVariableWriteNode) || parent.is_a?(Prism::InstanceVariableWriteNode)
        @possible_parents << name
      end
      # Once Class escapes, a constructor on an alias can build a
      # subclass. Class.new with no parent only builds below Object.
      if name == "Class" && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) &&
          parent.name == :new && parent.arguments.nil?)
        @late_classes << "?"
      end
      unless boot?(path, frame)
        found.uses << late(path, node.location.start_line) if RAILS.match?(node.slice) && !steady?(node, parent, frame)
        found.opened << [opened_name(node, frame), node.location.start_line] if opens?(node, parent)
      end
      found.uses << late(path, node.location.start_line) if RAILS.match?(node.slice) && boot?(path, frame) && kept?(node, parent, frame)
      if @mixed_names.include?(name)
        read = parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !Parameters::BY_NAME.include?(parent.name.to_s)
        found.valued << name unless read || frame.call == :include || frame.call == :prepend || parent.is_a?(Prism::ConstantPathNode)
      end
      return unless @last.key?(name)
      # What a block runs on that the class takes as a value is not known.
      return if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && !ON_CLASS.include?(parent.name) && !ADDS.include?(parent.name) &&
                !(parent.block.is_a?(Prism::BlockArgumentNode) && !CALLBACKS.include?(parent.name))
      return if parent.is_a?(Prism::WhenNode) || parent.is_a?(Prism::RescueNode)

      line = node.location.start_line
      helper = frame.call if frame.call && HELPERS.include?(frame.call)
      helper ? found.helped << [name, line, helper] : found.handed << [name, line]
    end

    # Whether the code runs while the app boots, so that the booted app shows
    # what it does.
    # @rbs path: String
    # @rbs frame: Frame
    #: (String, Frame) -> bool
    def boot?(path, frame) = !frame.late && @booted.include?(path)

    # The files that run while the app boots: the ones Rails loads, and each
    # that such a file requires by a literal outside of any def and block.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def booted(texts)
      found = texts.keys.grep(BOOTED).to_set
      left = found.to_a
      while (path = left.pop)
        text = texts.fetch(path)
        next unless text.include?("require")

        required(Trees.parse(text).value).each do |how, name|
          file = how == :require ? "lib/#{name}" : File.join(File.dirname(path), name)
          file = Pathname.new(file).cleanpath.to_s.delete_suffix(".rb") + ".rb"
          left << file if texts.key?(file) && found.add?(file)
        end
      end
      found
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[[Symbol, String]]
    def required(node)
      case node
      when Prism::CallNode
        name = node.arguments&.arguments&.first
        node.receiver.nil? && %i[require require_relative].include?(node.name) && name.is_a?(Prism::StringNode) ? [[node.name, name.unescaped]] : []
      when Prism::ProgramNode, Prism::StatementsNode, Prism::ClassNode, Prism::ModuleNode then node.compact_child_nodes.flat_map { required(_1) }
      else []
      end
    end

    # The files among them that a call after the boot may run again, as `load`
    # does: the ones of the name that its text ends with, or every one where
    # it ends with no literal.
    # @rbs texts: Array[Text]
    #: (Array[Text]) -> Set[String]
    def run_again(texts)
      named = texts.flat_map(&:reruns)
      named.include?(nil) ? @booted : @booted.select { named.include?(File.basename(_1)) }.to_set
    end

    # Whether a call may run a file or a block of the boot.
    # @rbs node: Prism::CallNode
    # @rbs name: String
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, String, Array[Prism::Node]) -> bool
    def reruns?(node, name, given)
      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) || node.receiver&.slice.to_s.delete_prefix("::") == "Kernel"
      word = given.first
      case name
      when "load" then own && !given.empty?
      when "reload!" then !own
      when "run_load_hooks" then !word.is_a?(Prism::SymbolNode) || HOOKS.include?(word.unescaped)
      else false
      end
    end

    # The name of the file that a path leads to, where the text ends it with
    # a literal.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def file_of(node)
      case node
      when Prism::StringNode
        File.basename(node.unescaped) unless node.unescaped.empty? || node.unescaped.match?(/[*?\[{]/)
      when Prism::InterpolatedStringNode
        ending = node.parts.last
        file_of(ending) if ending.is_a?(Prism::StringNode) && ending.unescaped.include?("/")
      when Prism::CallNode
        case node.name
        when :to_s, :to_path then file_of(node.receiver)
        when :bin_path then node.arguments&.arguments&.last&.slice if @gem_paths && Redefined.gem_bin?(node)
        when :join then file_of(node.arguments&.arguments&.last)
        when :expand_path then file_of(node.arguments&.arguments&.first)
        end
      end
    end

    # The name of a class that code opens: its last part, and Base for any
    # part of Active Record, since a record comes back through many of them.
    # @rbs node: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node?, Frame) -> String
    def opened_name(node, frame)
      name = node&.slice.to_s.delete_prefix("::")
      return name if TABLES.match?(name)

      name.start_with?("ActiveRecord::") || frame.nesting.first.to_s.match?(/\AActiveRecord(?:::|\z)/) ? "ActiveRecord::Base" : last(name)
    end

    # A change of what Active Job and Action Mailer hand on.
    # @rbs path: String
    # @rbs line: Integer
    #: (String, Integer) -> Use
    def late(path, line) = Use.new(path:, line:, owner: DELIVERS.first, kind: "may change", at: nil)

    # Whether a class is only read, or called in a way that changes nothing
    # between a job and its arguments.
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node, Prism::Node?, Frame) -> bool
    def steady?(node, parent, frame)
      case parent
      when Prism::CallNode
        return STEADY.include?(parent.name) if parent.receiver.equal?(node)
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then return STEADY.include?(parent.read_name)
      when Prism::WhenNode, Prism::RescueNode, Prism::DefinedNode then return true
      end
      !frame.call.nil? && (HELPERS.include?(frame.call) || CALLBACKS.include?(frame.call) || %i[include extend prepend == === < <= rescue_from].include?(frame.call))
    end

    # Whether code that runs at the boot keeps the class as a value, so that
    # later code may change it under another name.
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node, Prism::Node?, Frame) -> bool
    def kept?(node, parent, frame)
      return true if NAMESPACES.include?(node.slice.delete_prefix("::")) && %i[include extend prepend].include?(frame.call)
      return ITSELF.include?(parent.name) if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
      return false if parent.is_a?(Prism::SingletonClassNode) || parent.is_a?(Prism::DefNode) || parent.is_a?(Prism::ParenthesesNode) || parent.is_a?(Prism::StatementsNode)

      !steady?(node, parent, frame)
    end

    # Whether the constant is a class that the code gives other methods.
    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    #: (Prism::Node, Prism::Node?) -> bool
    def opens?(node, parent)
      return true if parent.is_a?(Prism::SingletonClassNode)
      return false unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)

      name = parent.name
      if Parameters::IMMEDIATE.include?(name.to_s)
        word = parent.arguments&.arguments&.first
        name = word.unescaped.to_sym if word.is_a?(Prism::SymbolNode) || word.is_a?(Prism::StringNode)
      end
      # What the class's own singleton gets is asked at the next call.
      return ON_CLASS.include?(name) && name != :singleton_class unless ADDS.include?(name)

      !aside_name?(node, name, (parent.name == name ? parent.arguments&.arguments : parent.arguments&.arguments&.drop(1)).to_a)
    end

    # Whether the call only gives or takes a method of another name, which
    # leaves a model's own on the way as they are. A job or a mailer may run
    # one that calls it.
    # @rbs node: Prism::Node
    # @rbs how: Symbol
    # @rbs given: Array[Prism::Node]
    #: (Prism::Node, Symbol, Array[Prism::Node]) -> bool
    def aside_name?(node, how, given)
      short = last(node.slice)
      return false if %i[include extend prepend].include?(how) || ROOTS.include?(short) || @home_names.include?(short) || @last.key?(short)

      named = %i[define_method define_singleton_method alias_method].include?(how) ? given.first(1) : given
      !named.empty? && named.all? { |each| (each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode)) && !BETWEEN.include?(each.unescaped) }
    end

    # The names that a constant may have where the text writes it.
    # @rbs node: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node?, Frame) -> Array[String]
    def named_here(node, frame)
      name = node&.slice.to_s
      return [name] if name.start_with?("::")

      frame.nesting.size.downto(0).map { |size| "::#{[*frame.nesting.first(size), name].join("::")}" }
    end

    # What a call that gives a class or an object a method says, but for the
    # ones in the body of a class, which the booted app shows.
    # @rbs node: Prism::CallNode
    # @rbs how: Symbol
    # @rbs given: Array[Prism::Node]
    # @rbs frame: Frame
    # @rbs path: String
    # @rbs found: Text
    #: (Prism::CallNode, Symbol, Array[Prism::Node], Frame, String, Text) -> void
    def adds(node, how, given, frame, path, found)
      line = node.location.start_line
      own = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      holder = frame.nesting.last && last(frame.nesting.last.to_s)
      return if own && (frame.fresh || (frame.body && !holder))
      # RSpec's own configuration takes the modules of its groups.
      return if frame.setup && node.receiver.is_a?(Prism::LocalVariableReadNode) && node.receiver.name == frame.setup

      host = ["::#{frame.nesting.join("::")}"] if own && !frame.block && holder
      on = node.receiver
      on = on.receiver if on.is_a?(Prism::CallNode) && on.name == :singleton_class && constant?(on.receiver)
      host = named_here(on, frame) if constant?(on)
      # A module on the class of a job runs its bare calls there.
      host = ROOTS.first(1) if constant?(on) && @home_names.include?(last(on&.slice.to_s))
      found.opened << [holder, line] if own && holder && !frame.body && !frame.block && !boot?(path, frame)
      # A class that the call itself makes is no part of the way.
      root = innermost(node.receiver)
      return if constant?(root) && !constant?(on) && %w[Class Module].include?(root&.slice.to_s.delete_prefix("::"))

      if %i[include extend prepend].include?(how)
        # A module that the text does not name may be any one of the app. A
        # string has a prepend of its own.
        unnamed = given.any? { !constant?(_1) && !_1.is_a?(Prism::StringNode) && !_1.is_a?(Prism::InterpolatedStringNode) }
        found.uses << late(path, line) if unnamed && host && ROOTS.include?(last(host.first.to_s))
        found.added << ["other", [], line] if unnamed && !host && !boot?(path, frame)
        given.each do |each|
          next unless constant?(each)

          found.mixed << [named_here(each, frame), host] unless own && frame.body && frame.kind == "class" && !ROOTS.include?(holder.to_s)
          found.added << ["module", named_here(each, frame), line] unless host || boot?(path, frame)
        end
      elsif !host && !boot?(path, frame)
        named = %i[define_method define_singleton_method alias_method].include?(how) ? given.first(1) : given
        found.added << ["other", [], line] if named.empty?
        named.each { |each| found.added << (each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) ? ["method", [each.unescaped], line] : ["other", [], line]) }
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs parent: Prism::Node?
    # @rbs frame: Frame
    # @rbs path: String
    # @rbs wraps: bool
    # @rbs found: Text
    #: (Prism::CallNode, Prism::Node?, Frame, String, bool, Text) -> void
    def called(node, parent, frame, path, wraps, found)
      name = node.name.to_s
      line = node.location.start_line
      given = node.arguments&.arguments.to_a
      if STUBS.include?(node.name) && !wraps
        given.each { |each| found.stubbed << [each.location.start_line, each.unescaped, node.name] if each.is_a?(Prism::SymbolNode) }
      end
      if MAILED.include?(node.name) && constant?(given[0]) && (action = given[1]).is_a?(Prism::SymbolNode)
        found.quiet << [action.location.start_line, action.unescaped]
      end
      if ADDS.include?(node.name) && !frame.body && @home_names.include?(last(frame.nesting.last.to_s)) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        found.handed << [last(frame.nesting.last.to_s), line]
      end
      how, *rest = given if Parameters::IMMEDIATE.include?(name)
      sent = how.unescaped.to_sym if how.is_a?(Prism::SymbolNode) || how.is_a?(Prism::StringNode)
      if ADDS.include?(node.name) then adds(node, node.name, given, frame, path, found)
      elsif sent && ADDS.include?(sent) then adds(node, sent, rest.to_a, frame, path, found)
      end
      run = sent || node.name
      single = node.receiver if node.receiver.is_a?(Prism::CallNode) && node.receiver.name == :singleton_class
      klass = single&.receiver
      if klass && constant?(klass) && !boot?(path, frame) && !(ADDS.include?(run) && aside_name?(klass, run, (sent ? rest : given).to_a))
        found.opened << [opened_name(klass, frame), line]
      end
      if node.name == :singleton_class && constant?(node.receiver) && !boot?(path, frame) && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node))
        found.opened << [opened_name(node.receiver, frame), line]
      end
      if !boot?(path, frame) && node.receiver && !node.receiver.is_a?(Prism::SelfNode)
        unknown = !constant?(node.receiver) && ON_CLASS.include?(run) && run != :singleton_class && gives?(node, (sent ? rest : given).to_a)
        found.added << ["other", [], line] if unknown || %i[const_set remove_const].include?(run)
      end
      again = (sent ? rest : given).to_a
      # The scripts of a browser read as Ruby too.
      found.reruns << (again.first.is_a?(Prism::LocalVariableReadNode) ? again.first : file_of(again.first)) if !boot?(path, frame) && reruns?(node, run.to_s, again) && !path.match?(/\.[mc]?[jt]sx?\z/)
      # The receiver need not spell Class. A model passed as the first
      # argument may be the superclass even on an indirect call to new.
      if run == :new && (base = again.first)
        @possible_parents << last(base.slice) if constant?(base)
        @late_classes << "?" if base.is_a?(Prism::ParenthesesNode)
        @late_classes << "?" if node.receiver.is_a?(Prism::CallNode) && node.receiver.name == :class
      end
      # A class below one of the app's that no name shows may hand on another
      # value with super.
      if run == :new && node.receiver&.slice.to_s.delete_prefix("::") == "Class" && (above = (sent ? rest : given).to_a.first)
        @late_classes << "?"
        if !constant?(above) then found.opened << ["?", line]
        elsif @last.key?(last(above.slice)) then found.opened << [last(above.slice), line]
        end
      end
      if node.name == :singleton_class && RAILS.match?(node.receiver&.slice.to_s) && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node))
        found.uses << late(path, line)
      end
      found.uses << late(path, line) if node.name == :on_load && hooked?(node) && keeps_self?(node)
      if name == "with" && !constant?(node.receiver) && sets?(node)
        found.uses << use(path, line, job?(node.receiver, frame) ? frame : frame.with(kind: "other"), "may change", nil)
      end
      found.uses << late(path, line) if name == "instance_values" || (name == "delivery_job=" && !boot?(path, frame))
      if name == "on_load" && frame.late && (hook = given.first).is_a?(Prism::SymbolNode) && HOOKS.include?(hook.unescaped)
        found.uses << late(path, line)
      end
      if %i[subclasses descendants].include?(node.name) && constant?(node.receiver)
        found.handed << [node.receiver&.slice.to_s.split("::").last.to_s, line]
      end
      if source?(node, parent, frame)
        parent.is_a?(Prism::LocalVariableWriteNode) ? found.kept << [local(parent, frame), line] : found.loose << line
      end
      # A mailer with its params that is kept is a value like its class.
      kept = name == "with" && constant?(node.receiver) && !(parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && mailer?(parent.name.to_s))
      found.handed << [node.receiver&.slice.to_s.split("::").last.to_s, line] if kept
      if name == "arguments" && given.empty? && node.block.nil?
        at = place(node, parent)
        read = at && parent.is_a?(Prism::CallNode) && parent.name == :[]
        own = job?(node.receiver, frame)
        found.uses << use(path, line, own ? frame : frame.with(kind: "other"), "may change", at) unless read
      elsif %w[arguments= serialized_arguments=].include?(name)
        found.uses << use(path, line, job?(node.receiver, frame) ? frame : frame.with(kind: "other"), "changes", nil)
      end
      # Any method runs on a mailer that is made by hand, by any name.
      if %w[new allocate].include?(name)
        if constant?(node.receiver) then found.built << last(node.receiver&.slice.to_s)
        elsif node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) then found.lent << ["::#{frame.nesting.join("::")}", line]
        end
      end
      return unless ROAD.include?(name) || REVIVES.include?(name) || name == "perform" || mailer?(name)

      key = [line, name] #: [Integer, String]
      # A block may run on any object, a job's class among them. The checker
      # knows the self of the most, and reads a bare new as that one's. The
      # `new Cart()` of a script for the browser reads as Ruby's too.
      owner = if frame.kind == "top" then "" if frame.body || (name == "new" && path.match?(/\.[mc]?[jt]sx?\z/))
              elsif (name == "new" && !frame.own) || !frame.block then "::#{frame.nesting.join("::")}"
              end
      site = Site.new(job: job_of(node.receiver), me: frame.me ? owner : nil, owner: owner, bare: node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode), block: frame.block,
        held: (node.receiver.slice if node.receiver.is_a?(Prism::InstanceVariableReadNode)))
      (found.sites[key] ||= []) << site
    end

    # Whether a call that runs code on an object may give it a method on the
    # way: code that the text does not show, or a def in the block. A call in
    # the block is asked on its own.
    # @rbs node: Prism::CallNode
    # @rbs given: Array[Prism::Node]
    #: (Prism::CallNode, Array[Prism::Node]) -> bool
    def gives?(node, given)
      block = node.block
      return true unless block.is_a?(Prism::BlockNode)
      return true if given.first.is_a?(Prism::StringNode) || given.first.is_a?(Prism::InterpolatedStringNode)

      left = [block.body] #: Array[Prism::Node?]
      until left.empty?
        inner = left.pop or next
        return true if inner.is_a?(Prism::DefNode) && BETWEEN.include?(inner.name.to_s)

        left.concat(inner.compact_child_nodes)
      end
      false
    end

    # Whether a call of `with` may write the list of a job: Ruby's own calls
    # the writer of each keyword.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def sets?(node)
      return false if stubs?(node.receiver)

      words = node.arguments&.arguments&.last
      return false unless words.is_a?(Prism::KeywordHashNode)

      words.elements.any? do |each|
        next true if each.is_a?(Prism::AssocSplatNode)

        key = each.key
        !key.is_a?(Prism::SymbolNode) || %w[arguments serialized_arguments].include?(key.unescaped)
      end
    end

    # Whether the chain of calls starts from a stub.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def stubs?(node) = node.is_a?(Prism::CallNode) && (STUBS.include?(node.name) || stubs?(node.receiver))

    # @rbs node: Prism::LocalVariableReadNode | Prism::LocalVariableWriteNode
    # @rbs frame: Frame
    #: (Prism::LocalVariableReadNode | Prism::LocalVariableWriteNode, Frame) -> [Integer, Symbol]
    def local(node, frame) = [frame.scopes[-1 - node.depth] || 0, node.name]

    # Whether a call on a class may run a job or a mailer's action, or give
    # the class on.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def hands?(call)
      name = call.name.to_s
      ROAD.include?(name) || mailer?(name) || Parameters::BY_NAME.include?(name) || ON_CLASS.include?(call.name) || KEEPS.include?(call.name) || !call.block.nil?
    end

    # Whether the call may give the class of a job or a mailer to code that
    # the text does not show: the class of a value, a class by a computed
    # name, or a list of classes. One that only takes another call, as
    # `error.class.name`, hands nothing on.
    # @rbs node: Prism::CallNode
    # @rbs parent: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::CallNode, Prism::Node?, Frame) -> bool
    def source?(node, parent, frame)
      return false unless SOURCES.include?(node.name)
      return false if parent.is_a?(Prism::EmbeddedStatementsNode)

      receiver = node.receiver
      if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
        return false unless hands?(parent)
      end
      case node.name
      when :class
        # In a class that is no job, self is none.
        # Nor does a library give a job of the app from its own constant.
        root = innermost(receiver)
        return false if constant?(root) && !@own_names.include?(last(root&.slice.to_s))
        return false if (receiver.nil? || receiver.is_a?(Prism::SelfNode)) && frame.me && !@home_names.include?(last(frame.nesting.last.to_s))
      when :const_get
        text = node.arguments&.arguments&.first
        text = text.parts.first if text.is_a?(Prism::InterpolatedStringNode)
        start = text.unescaped.delete_prefix("::") if text.is_a?(Prism::StringNode) || text.is_a?(Prism::SymbolNode)
        return false if start && !start.empty? && @family.keys.none? { |name| name.include?("::#{start}") }
      when :descendants, :subclasses
        return false if constant?(receiver) && !@last.key?(last(receiver&.slice.to_s)) && !%w[Base Object BasicObject Class].include?(last(receiver&.slice.to_s))
      when :job_class then return true
      end
      true
    end

    # The receiver that a chain of calls starts from.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def innermost(node)
      inner = node.receiver if node.is_a?(Prism::CallNode)
      inner ? innermost(inner) : node
    end

    # @rbs name: String
    #: (String) -> bool
    def mailer?(name)
      @actions ||= @mailers.to_set(&:name) #: Set[String]
      @actions.include?(name)
    end

    # The constant that a call on the way names, through `set` and `with` too.
    # @rbs receiver: Prism::Node?
    #: (Prism::Node?) -> String?
    def job_of(receiver)
      receiver = receiver.receiver if receiver.is_a?(Prism::CallNode) && %i[set with].include?(receiver.name)
      receiver&.slice if constant?(receiver)
    end

    # The place that `arguments[0]` reads or writes, nil for any other use.
    # @rbs node: Prism::CallNode
    # @rbs parent: Prism::Node?
    #: (Prism::CallNode, Prism::Node?) -> Integer?
    def place(node, parent)
      return unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && %i[[] []=].include?(parent.name)

      index = parent.arguments&.arguments&.first
      written = parent.name == :[] ? 1 : 2
      index.value if index.is_a?(Prism::IntegerNode) && index.value >= 0 && parent.arguments&.arguments&.size == written
    end

    # Whether the receiver is an object of the class around it: self, or the
    # job that a callback's block takes.
    # @rbs receiver: Prism::Node?
    # @rbs frame: Frame
    #: (Prism::Node?, Frame) -> bool
    def job?(receiver, frame)
      receiver.nil? || receiver.is_a?(Prism::SelfNode) || (receiver.is_a?(Prism::LocalVariableReadNode) && frame.jobs.include?(receiver.name))
    end

    # @rbs path: String
    # @rbs line: Integer
    # @rbs frame: Frame
    # @rbs kind: String
    # @rbs at: Integer?
    #: (String, Integer, Frame, String, Integer?) -> Use
    def use(path, line, frame, kind, at)
      Use.new(path:, line:, owner: frame.kind == "class" ? "::#{frame.nesting.join("::")}" : nil, kind:, at:)
    end
  end
end
