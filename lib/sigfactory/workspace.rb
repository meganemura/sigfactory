# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "rbconfig"
require_relative "argument_answers"
require_relative "assigned"
require_relative "baseline"
require_relative "ends/call_shapes"
require_relative "ends/called_ends"
require_relative "doubts/collection_flow"
require_relative "contracts"
require_relative "declarations"
require_relative "facts"
require_relative "false_signatures"
require_relative "init"
require_relative "association_writes"
require_relative "block_answers"
require_relative "names/builder_keys"
require_relative "names/computed_files"
require_relative "names/delegation_macros"
require_relative "block_types"
require_relative "interfaces"
require_relative "rails/apart_calls"
require_relative "rails/record_calls"
require_relative "partial_locals"
require_relative "rails/late_changes"
require_relative "rails/record_mails"
require_relative "leaks"
require_relative "ledger"
require_relative "names/let_names"
require_relative "names/listed_loads"
require_relative "names/loaded_blocks"
require_relative "names/loaded_files"
require_relative "names/foreign_classes"
require_relative "steady_results"
require_relative "inputs"
require_relative "needed_files"
require_relative "outline"
require_relative "doubts/reassigned"
require_relative "doubts/frame_writes"
require_relative "next_values"
require_relative "doubts/rest_keys"
require_relative "rests"
require_relative "repeated_reads"
require_relative "normalizers"
require_relative "overrides"
require_relative "every_value"
require_relative "nil_calls"
require_relative "nil_stops"
require_relative "current_attributes"
require_relative "keyed_writers"
require_relative "other_bodies"
require_relative "parameters"
require_relative "performed"
require_relative "passed_on"
require_relative "plain"
require_relative "overridden_calls"
require_relative "page_holds"
require_relative "plain_shadows"
require_relative "query_names"
require_relative "raises"
require_relative "reading"
require_relative "doubts/element_choices"
require_relative "doubts/shared_collections"
require_relative "signed_lists"
require_relative "rails/earlier_values"
require_relative "rails/model_lists"
require_relative "rails/projected_scopes"
require_relative "rails/pending_associations"
require_relative "rails/kept_records"
require_relative "refusals/kept_in_memory"
require_relative "replaced_calls"
require_relative "doubts/clear_exits"
require_relative "class_tests"
require_relative "duration_sums"
require_relative "closed_world"
require_relative "controller_tests"
require_relative "redefined"
require_relative "inline_templates"
require_relative "names/renamed"
require_relative "names/tool_files"
require_relative "class_checks"
require_relative "stand_ins"
require_relative "literal_constants"
require_relative "literal_arguments"
require_relative "next_arguments"
require_relative "picked_values"
require_relative "request_conversions"
require_relative "placed_arguments"
require_relative "trees"
require_relative "unshared_objects"
require_relative "library_calls"
require_relative "names/data_names"
require_relative "default_values"
require_relative "names/handed_classes"
require_relative "self_arguments"
require_relative "same_named"
require_relative "names/settled_sends"
require_relative "names/table_sends"
require_relative "doubts/local_notes"
require_relative "doubts/unsaid_writes"
require_relative "written_out"
require_relative "concerns"
require_relative "checker/library_files"
require_relative "library_objects"
require_relative "plain_hashes"
require_relative "library_places"
require_relative "checker/rake_files"
require_relative "endpoint_params"
require_relative "rails/form_writes"
require_relative "rails/graphql_uses"
require_relative "rails/conversions"
require_relative "required_constants"
require_relative "refusals/compact_names"
require_relative "receivers"
require_relative "replaced"
require_relative "doubts/listed_records"
require_relative "doubts/nil_readers"
require_relative "doubts/ruby_signatures"
require_relative "spec_constants"
require_relative "super_reads"
require_relative "spec_loads"
require_relative "core/observations"
require_relative "results"
require_relative "class_named"
require_relative "value_copies"
require_relative "route_reach"
require_relative "signatures"
require_relative "ends/record_ends"
require_relative "ends/text_ends"
require_relative "ends/tuple_ends"
require_relative "unsaid_methods"
require_relative "ends/literal_ends"
require_relative "ends/same_ends"
require_relative "new_lines"
require_relative "doubts/block_selves"
require_relative "doubts/captured_self"
require_relative "view_variables"
require_relative "block_self"
require_relative "ends/bot_results"
require_relative "void_results"
require_relative "written_first"
require_relative "doubts/written_values"
require_relative "rails/jar_writes"
require_relative "request_values"
require_relative "request_writes"
require_relative "rails/tested_views"
require_relative "rails/view_holders"
require_relative "rails/view_writes"
require_relative "rails/url_helper_uses"
require_relative "kept_arguments"
require_relative "ends/memo_ends"
require_relative "yielded_values"
require_relative "doubts/condition_values"
require_relative "doubts/misread_forms"
require_relative "doubts/date_writes"
require_relative "doubts/spread_blocks"
require_relative "doubts/spec_views"
require_relative "doubts/unsure_callbacks"
require_relative "doubts/view_assigns"
require_relative "class_state"
require_relative "placed"
require_relative "refusals/old_migrations"

module Sigfactory
  # The files sigfactory owns in an app: .sigfactory/facts.json with the
  # files of the gems in .sigfactory/facts/,
  # .sigfactory/baseline.json, the signatures under sig/sigfactory/, and the
  # caches under .sigfactory/cache/: the library signatures, which only
  # Declarations reads and writes, and what Steep said of the refused calls
  # (KeptRefusals). It knows when each is stale and how to
  # bring it up to date; it boots the app only in a child process, and only
  # when a file the facts depend on changed.
  class Workspace
    FACTS = ".sigfactory/facts.json" #: String
    # What git leaves out of a new app: the files a run makes again from the
    # app and its code. The baseline and the signatures are not among them.
    IGNORED = <<~TEXT #: String
      # sigfactory makes these again from the app. Commit the rest of this
      # folder and sig/sigfactory/.
      /facts.json
      /facts/
      /facts.*.json
      /request.*.json
      /results.json
      /cache/
    TEXT
    BASELINE = ".sigfactory/baseline.json" #: String
    RESULTS = ".sigfactory/results.json" #: String
    # Research (SIGFACTORY_LEDGER=1): each decision with what it stands on
    # (Ledger), and the untyped rows where a type is first lost.
    LEDGER = ".sigfactory/ledger.tsv" #: String
    LEDGER_ROOTS = ".sigfactory/ledger_roots.tsv" #: String
    CACHE = ".sigfactory/cache/declarations.json" #: String
    REFUSALS = ".sigfactory/cache/refusals.json" #: String
    SIGNATURES = "sig/sigfactory" #: String
    RUNNER = File.expand_path("runner.rb", File.dirname(__FILE__)) #: String

    # The file that process loads before bin/rails. RUBYOPT names it, and
    # not only ruby's -r: where the app's lock names another version of
    # Bundler than the one that runs, Bundler starts the process again
    # with the script and its arguments alone, and what the app loads
    # eagerly would go unrecorded.
    BOOT = File.expand_path("boot.rb", File.dirname(__FILE__)) #: String

    # The file that process runs where the app's bin/rails is no Ruby.
    RAILS_COMMAND = File.expand_path("rails_command.rb", File.dirname(__FILE__)) #: String

    # The app did not boot, or Reflect failed inside it.
    class BootFailed < StandardError
      attr_reader :output #: String

      # @rbs message: String
      # @rbs output: String
      def initialize(message, output) #: void
        super(message)
        @output = output
      end
    end

    # A file under sig/sigfactory/ that sigfactory did not write, where the
    # next write would replace or remove it.
    class NotOurs < StandardError; end

    attr_reader :root #: String

    # The types of library methods that the app gets where their
    # contracts stand in it: the app is asked about the methods they
    # stand on, and the signatures are written by its answers.
    attr_reader :contracts #: Array[Contracts::Contract]

    # The defs that other code may put another in the place of, by path and
    # line, as the rounds found them. The guards read them, since what the
    # def halts says nothing of the one that takes its place.
    attr_reader :replaceable #: Set[[String, Integer]]

    # @rbs @page_views: ViewVariables::Decision? -- the pages, as the last rounds read them
    # @rbs @written_first: WrittenFirst? -- what the last rounds read of the controllers
    # @rbs @program: Reading::Program?
    # @rbs @unheld: String?
    # @rbs @class_named: Hash[[String, Integer], Hash[String, String]] -- as the rounds found them
    # @rbs @raising_calls: [Hash[String, String], Hash[String, String], NilCalls?]?
    # @rbs @written_out: Hash[String, String]
    # @rbs @closed_world: bool
    # @rbs @library_names: bool
    # @rbs @literal_constants: bool
    # @rbs @asked_classes: bool
    # @rbs @partial_locals: bool
    # @rbs @outside_code: bool
    # @rbs @unread_premises: Set[Symbol]
    # @rbs @hypotheses: Array[String]
    # @rbs @closed_world_unread: Hash[String, String]?
    # @rbs @other_texts: Hash[String, String]?
    # @rbs @file_pages: Set[String]
    # @rbs @code_texts: [Hash[String, String], Set[String]]?
    # @rbs @evaluations: Hash[String, Array[String]]
    # @rbs @renamed: Renamed?
    # @rbs @kernels_raises: [[Array[String], Integer, Integer], [Array[String], Set[[String, Symbol]], Hash[String, String], bool]]?
    # @rbs @loaded_blocks: bool?
    # @rbs @replaced: String?
    # @rbs @code_files: [Hash[String, String], Hash[String, String], Hash[String, String]]?
    # @rbs @command_files: Hash[String, String] -- the shell scripts and the JSON that Ruby cannot read, whose lines may still start a job
    # @rbs @linked: bool
    # @rbs @all_definitions: [Hash[String, String], Array[Redefined::Definition]]?
    # @rbs @replaced_halts: [Facts, Hash[String, String], Set[Symbol]]?
    # @rbs @made: Array[Redefined::Definition]
    # @rbs @shared_late: Set[String]
    # @rbs @written_variables: [Facts, Hash[String, String], Hash[String, String]]?
    # @rbs @known_names: [Facts, Array[String], bool, GivenNames::Known]?
    # @rbs @foreign: [Hash[String, String], String?]?

    # The contracts given, with those that assume a premise the app says
    # does not hold (`Sigfactory.does_not_hold` in config/sigfactory.rb)
    # marked withdrawn: they never stand, so their types stay untyped. A config that cannot be read that way, or
    # a sentence no contract assumes, stops the next read of the facts.
    # @rbs root: String
    # @rbs contracts: Array[Contracts::Contract]
    def initialize(root, contracts: Contracts.shipped) #: void
      @root = File.expand_path(root)
      @file_pages = Set.new
      @shared_late = Set.new
      @body_signatures = {}
      @contracts = contracts
      @unheld = nil
      # The files that the rounds read with the methods of the app's macros
      # written out.
      @written_out = {} #: Hash[String, String]
      @evaluations = {} #: Hash[String, Array[String]]
      # Whether a link leads to some of the files that code_files read.
      @linked = false
      # The hypotheses the types of a run stand on, recorded with them.
      @hypotheses = [] #: Array[String]
      @replaceable = Set.new
      @class_named = {}
      @written_first = nil
      @made = []
      # Whether every caller of a public method is known, so that its
      # parameters are decided (Parameters.decide_public). A gem has callers
      # that nobody reads.
      @closed_world = !plain? #: bool
      # Whether the premise of GivenNames#sent holds in the app.
      @library_names = true #: bool
      # Those of Reading::Premises that do not.
      @unread_premises = Set.new #: Set[Symbol]
      # Whether that of LiteralConstants does.
      @literal_constants = true #: bool
      # Whether that of ClassChecks does.
      @asked_classes = true #: bool
      @partial_locals = true #: bool
      # Whether that of ClosedWorld::OUTSIDE does.
      @outside_code = true #: bool
      config = File.join(@root, Init::CONFIG)
      return unless File.file?(config)

      # A version it cannot read stops the run here, with the premises.
      migrations_after
      withdrawn = Plain.withdrawn(Inputs.text(config))
      @closed_world &&= !withdrawn.any? { _1.last == Parameters::CLOSED_WORLD }
      @library_names = withdrawn.none? { _1.last == GivenNames::PREMISE }
      @literal_constants = withdrawn.none? { _1.last == LiteralConstants::PREMISE }
      @asked_classes = withdrawn.none? { _1.last == ClassChecks::PREMISE }
      @partial_locals = withdrawn.none? { _1.last == PartialLocals::PREMISE }
      @outside_code = withdrawn.none? { _1.last == ClosedWorld::OUTSIDE }
      @unread_premises = Reading::Premises.withdrawn(withdrawn.map(&:last))
      @contracts, unknown = Contracts.withdraw(contracts, withdrawn.map(&:last) - [Parameters::CLOSED_WORLD, ClosedWorld::OUTSIDE, GivenNames::PREMISE, LiteralConstants::PREMISE, ClassChecks::PREMISE, PartialLocals::PREMISE, *Reading::Premises::SENTENCES.values])
      line = withdrawn.find { unknown.include?(_1.last) }&.first
      @unheld = "config/sigfactory.rb:#{line}: no type sigfactory ships assumes #{unknown.first.inspect}; copy the sentence from sigfactory assumed" if line
    rescue Plain::Unreadable => e
      @unheld = e.message
    end

    # The facts as written, or nil when there are none this sigfactory can read.
    #: (?Facts::Snapshot?) -> Facts?
    def facts(snapshot = nil)
      path = File.join(@root, FACTS)
      return unless File.file?(path)

      standing(snapshot ? snapshot.read(path) : Facts.load(path))
    rescue Facts::Invalid
      nil
    end

    # The facts of an app that says that code from outside changes its types
    # (ClosedWorld::OUTSIDE), as those of one that asks for no types from
    # bodies: each of those types stands on that.
    # @rbs facts: Facts
    #: (Facts) -> Facts
    def standing(facts) = @outside_code ? facts : facts.with(infer_types: false)

    # Writes the files of the facts that changed, and removes the file of
    # each gem that gives nothing now. facts.json goes first and comes back
    # last: a run that stops halfway leaves no facts, which the next run
    # reads again from the app, and never those of two runs.
    # @rbs facts: Facts
    #: (Facts) -> void
    def write_facts(facts)
      folder = File.dirname(File.join(@root, FACTS))
      FileUtils.mkdir_p(folder)
      File.write(File.join(folder, ".gitignore"), IGNORED) unless File.exist?(File.join(folder, ".gitignore"))
      files = facts.files
      gone = Dir.glob("facts/*.json", base: folder) - files.keys
      changed = files.reject { |path, text| (full = File.join(folder, path)) && File.file?(full) && File.read(full, encoding: "UTF-8") == text }
      gems = changed.except("facts.json")
      FileUtils.mkdir_p(File.join(folder, "facts")) unless gems.empty?
      FileUtils.rm_f(File.join(@root, FACTS)) unless gems.empty? && gone.empty?
      gone.each { FileUtils.rm_f(File.join(folder, _1)) }
      gems.each { |path, text| File.write(File.join(folder, path), text) }
      File.write(File.join(@root, FACTS), files.fetch("facts.json")) unless changed.empty? && gone.empty?
    end

    # The shelf as committed, or nil when the app has none. A file this
    # sigfactory cannot read raises Baseline::Invalid.
    #: () -> Baseline?
    def baseline
      path = File.join(@root, BASELINE)
      File.file?(path) ? Baseline.parse(File.read(path, encoding: "UTF-8")) : nil
    end

    # The version up to which the app has put its migrations behind it
    # (OldMigrations), where config/sigfactory.rb names one. Read at each
    # call, since init writes that file.
    #: () -> Integer?
    def migrations_after
      config = File.join(@root, Init::CONFIG)
      Plain.migrations_after(Inputs.text(config)) if File.file?(config)
    end

    # The names of the files in the folder of a path from the root.
    # @rbs path: String
    #: (String) -> Array[String]
    def names_beside(path)
      folder = File.dirname(File.expand_path(path, @root))
      File.directory?(folder) ? Dir.children(folder) : []
    end

    # The version of the newest migration under db/, or nil where there is
    # none.
    #: () -> Integer?
    def newest_migration
      Dir.glob("db/**/*.rb", base: @root).filter_map { |path| OldMigrations.version(path) { Inputs.text(File.join(@root, _1)) } }.max
    end

    # Writes the shelf unless the file already holds it, and says whether it
    # wrote. The text goes to a scratch file first, so a run that stops
    # halfway leaves the old shelf, not half of a new one.
    # @rbs shelf: Baseline
    #: (Baseline) -> bool
    def write_baseline(shelf)
      path = File.join(@root, BASELINE)
      text = shelf.to_json
      return false if File.file?(path) && File.read(path, encoding: "UTF-8") == text

      FileUtils.mkdir_p(File.dirname(path))
      scratch = "#{path}.#{Process.pid}"
      File.write(scratch, text)
      File.rename(scratch, path)
      true
    end

    # A path as the app root sees it, for a path given from where the
    # command runs.
    # @rbs path: String
    #: (String) -> String
    def relative(path)
      full = File.expand_path(path, Dir.pwd)
      full.start_with?("#{@root}/") ? full.delete_prefix("#{@root}/") : path
    end

    # Whether another Ruby wrote the facts than the one that runs now.
    # sigfactory boots the app on the Ruby it runs on itself, so this is
    # the Ruby a read of the app would see. No file among the inputs says
    # it: an app can name its Ruby in many places or in none.
    # @rbs facts: Facts
    #: (Facts) -> bool
    def other_ruby?(facts) = facts.ruby != Inputs::RUBY

    # Whether a checked file defines Rake's tasks: a Rake file, or a `.rb`
    # file that calls `task` at its top level, which a Rake file requires.
    # @rbs checked: Array[String]
    #: (Array[String]) -> bool
    def tasks?(checked)
      checked.any? { RakeFiles.file?(_1) } ||
        checked.any? { |path| path.end_with?(".rb") && RakeFiles::DEFINES.match?(Inputs.text(File.join(@root, path))) }
    end

    # Boots the app in a child process, reads its models, asks it about
    # each name the claims of the app's own signature files name, and
    # writes the facts. The child writes to a scratch file, and the facts
    # file is replaced only by facts that parse.
    # declared names the classes and modules the signatures the app reads
    # declare; with it, the facts describe the ones the app's code leans on
    # that none of them declares. nil leaves those out.
    # referenced lists the constants the app's checked code names that
    # nothing sigfactory read defines, and the classes and modules it
    # defines that no signature declares, which the app is asked about too.
    # read names the standard libraries whose signatures are among the
    # declared ones. With declared, the app is asked which of RBS's
    # standard libraries it can call.
    # @rbs claims: FalseSignatures::Claims
    # @rbs declared: Array[String]?
    # @rbs referenced: Array[Facts::Reference]?
    # The app is also asked which body each method the contracts stand
    # on has, and whether Ruby runs it.
    # @rbs read: Array[String]
    # checked names the files the Steepfile checks, from the root: a
    # plain project is read from them.
    # @rbs checked: Array[String]
    # helpers lists each file a test helper requires, with the helper.
    # @rbs helpers: Array[[String, String]]
    # rake says whether the checked files hold a Rake file, so Reflect
    # reads how Rake runs one.
    # @rbs rake: bool
    # requires lists each file a checked file requires at its top.
    # @rbs requires: Array[String]
    # brief leaves out what the texts of the libraries say and what every
    # class answers, whose reading takes most of the time. No such facts
    # stand: without core_places, fresh_facts reads the app again.
    # @rbs brief: bool
    #: (FalseSignatures::Claims, ?Array[String]?, ?Array[Facts::Reference]?, ?Array[String], ?checked: Array[String], ?helpers: Array[[String, String]], ?rake: bool, ?requires: Array[String], ?brief: bool) -> Facts
    def reflect(claims, declared = nil, referenced = nil, read = [], checked: [], helpers: test_requires, rake: tasks?(checked), requires: own_requires(checked), brief: false)
      reason = unbootable
      raise BootFailed.new(reason, "") if reason
      return read_text(declared, referenced, read, checked) if plain?

      rails = ruby_file?(File.join(@root, "bin/rails")) ? File.join(@root, "bin/rails") : RAILS_COMMAND
      FileUtils.mkdir_p(File.join(@root, ".sigfactory"))
      scratch = File.join(@root, ".sigfactory", "facts.#{Process.pid}.json")
      request = File.join(@root, ".sigfactory", "request.#{Process.pid}.json")
      begin
        libraries = ({ asked: Signatures::STANDARD_LIBRARIES.sort, read: read.sort } if declared)
        groups = @contracts.select { !_1.spec_groups.empty? }
        delegates = @contracts.select { _1.answered.any?(&:on_include) }.map do |contract|
          { sources: contract.answered.filter_map(&:on_include), bodies: Contracts.asked([contract]).map(&:to_h) }
        end
        group_names = groups.flat_map { _1.spec_groups.values }
        group_rules = @contracts.select { (_1.helper_tests + _1.routed_tests + _1.tested_views).intersect?(group_names) }
        lets = @contracts.select { _1.forwards.include?(Specs::LET) }
        matchers = @contracts.select { _1.forwards.include?(Specs::DECLARATION) || _1.answered.any? { |answer| %w[custom_matchers negated_matchers].include?(answer.expands.to_s) } }
        bodies = Contracts.asked(@contracts).map(&:to_h)
        answering = Contracts.answering(@contracts)
        compiled = Contracts.compiled(@contracts)
        forwarded = @contracts.flat_map(&:answered).filter_map(&:forwards_to).to_set
        typed = Contracts.typed(@contracts).map { |owner, name, expands| { owner: owner, name: name, expands: expands, answered_by: answering[[owner, name]], compiled: compiled[[owner, name]], public_call: (true if forwarded.include?("#{owner}##{name}")) }.compact }
        typed += Contracts.core(@contracts).map { |owner, name| { owner: owner, name: name, core: true } }
        # The child needs only the contracts of modules a require adds.
        # Keep templates and singleton methods with the boot that fills them.
        patches = @contracts.filter_map do |contract|
          member = contract.typed.first
          next unless member && contract.typed.one? && !member.expands && !member.owner.end_with?(Signatures::SINGLETON)

          { owner: member.owner, name: member.name, bodies: Contracts.asked([contract]).map(&:to_h) }
        end
        expanded = Contracts.expanded(@contracts)
        expanded = expanded | ["current_instance_keys"] if @contracts.any? { _1.forwards.include?(Signatures::CURRENT_METHOD_ADDED) }
        closed = @closed_world && !brief
        sent = brief ? [] : sent_by_parameter #: Array[String]
        # What an earlier boot answered says nothing of this one.
        FileUtils.rm_f(lookup)
        deferred = test_references(checked, referenced) if referenced && helpers.any? { |feature, _| feature == "rails/test_help" }
        File.write(request, JSON.generate({ brief: brief, answers: claims.request.transform_values(&:to_h), declared: declared, referenced: referenced&.map(&:to_h), test_references: deferred, libraries: libraries,
                                            bodies: (bodies unless bodies.empty?), typed_methods: (typed unless typed.empty?),
                                            named_classes: Contracts.named_classes(@contracts),
                                            expansions: (expanded unless expanded.empty?),
                                            test_libraries: ({ patches: patches, requires: helpers.map { |feature, helper| { feature: feature, helper: helper } }, modules: Specs::FRAMEWORKS.keys,
                                                               matcher_bodies: Contracts.asked(matchers).map(&:to_h), groups: groups.flat_map { _1.spec_groups.to_a }.to_h, shared: groups.flat_map(&:spec_shared), delegates: delegates, folders: groups.flat_map { _1.spec_folders.to_a }.to_h, group_bodies: Contracts.asked(groups + group_rules + lets).map(&:to_h) } if declared),
                                            requires: requires, library_calls: sent, library_runs: (taking(checked).map { |each| [each.name, each.parameters.map { [_1.kind, _1.name] }] } if closed), outside: sent.empty? && !closed ? sent : outside_requires,
                                            rake_files: ({ feature: RakeFiles::FEATURE } if declared && rake),
                                            library_files: (LibraryFiles.among(checked) if declared),
                                            lookup: (lookup unless brief),
                                            core_places: { asked: LibraryPlaces::ASKED, methods: LibraryPlaces::METHODS } }),
                   encoding: "UTF-8")
        output, status = unbundled { Open3.capture2e(boot_options, RbConfig.ruby, "-r", BOOT, rails, "runner", RUNNER, scratch, request, chdir: @root) }
        unless status.success? && File.file?(scratch)
          raise BootFailed.new("bin/rails runner failed while sigfactory read the app's models (exit #{status.exitstatus})", output)
        end

        # What Reflect could not load, which the app's owner may want to know.
        output.scrub.lines(chomp: true).grep(/\Asigfactory: /).uniq.each { warn _1 }
        facts = Facts.given(scratch)
        # A missing SQLite file is created empty, and the boot still
        # succeeds. Every model then fails table_exists?, so the facts
        # hold no models. Writing that boot over facts that already held
        # models replaces each model signature with an empty class, and
        # check then reports nothing. Keep the previous facts and stop.
        kept = facts()
        # facts() returns nil both when the file is missing and when it
        # cannot be read. Either way the signatures already written can
        # still describe models. An empty boot would replace those
        # signatures, and check would then report nothing. A readable
        # facts file that already held no models is the one empty boot
        # that may rewrite them.
        if facts.models.empty? && !(kept && kept.models.empty?) && (kept || !written_signatures.empty?)
          held = if kept
            "#{FACTS} still holds #{kept.models.size}"
          elsif File.file?(File.join(@root, FACTS))
            "#{FACTS} could not be read"
          else
            "#{SIGNATURES} already holds signatures"
          end
          raise BootFailed.new(
            "the boot found no models, and #{held}; sigfactory left the facts and the signatures as they were",
            output
          )
        end
        write_facts(facts)
        facts
      ensure
        FileUtils.rm_f([scratch, request])
      end
    end

    # Where the booted app's answers lie that a type is read by from the
    # bodies it runs (Reading).
    #: () -> String
    def lookup = File.join(@root, Reading::LOOKUP)

    # Whether Ruby takes the file as its own: a first line that starts another
    # program, as `#!/bin/sh`, makes it look for a later line that names ruby.
    # @rbs path: String
    #: (String) -> bool
    def ruby_file?(path)
      first = File.open(path, "rb", &:gets).to_s
      !first.start_with?("#!") || first.include?("ruby")
    end

    # The environment bin/rails runner boots the app in, as Rails picks it.
    #: () -> String
    def environment = [ENV["RAILS_ENV"], ENV["RACK_ENV"]].compact.reject(&:empty?).first || "development"

    # Whether the root is a Rails app, which sigfactory starts to read it.
    #: () -> bool
    def rails? = File.file?(File.join(@root, "bin/rails"))

    # Why sigfactory can read neither a Rails app nor a plain project
    # here, nil when it can.
    #: () -> String?
    def unbootable
      return nil if rails? || plain?

      gemspecs = Dir.glob("*.gemspec", base: @root)
      if gemspecs.size > 1
        "there is no bin/rails in #{@root}, and #{gemspecs.size} gemspecs; sigfactory reads a project with exactly one"
      else
        "there is no bin/rails and no gemspec in #{@root}; run sigfactory from the root of a Rails app or of a gem"
      end
    end

    # Whether the root is a project with no Rails app: one gemspec and no
    # bin/rails. sigfactory reads its code as text and runs none of it,
    # neither the project's own nor its gems'.
    #: () -> bool
    def plain? = !rails? && Dir.glob("*.gemspec", base: @root).size == 1

    # What the booted app says of the libraries that run its code, which
    # Assigned judges a block and a load of YAML by.
    # Read names the files whose texts the caller reads itself. The app's
    # other files, such as an initializer or a Rake task, may call its
    # methods too.
    # @rbs facts: Facts
    # @rbs read: Array[String]
    #: (Facts, Array[String]) -> Assigned::Library
    def library(facts, read)
      lock = File.join(@root, "Gemfile.lock")
      unread = facts.templates.reject(&:code).map { File.join(@root, _1.path) }.select { File.file?(_1) }
      found = Assigned.library(facts, File.file?(lock) ? Inputs.text(lock) : nil, unread.map { Inputs.text(_1) }, left_out(read + facts.templates.map(&:path)))
      # A method whose callers are not known gives its sends any name.
      @library_names ? found : found.with(callers: {})
    end

    # Whether a gem holds a native extension, whose code defines methods
    # that no Ruby text shows.
    #: () -> bool
    def extension? = Dir.glob("{ext,lib}/**/*.{c,cc,cpp,rs,zig,java,so,bundle,jar}", base: @root).any?

    # A file of a bundle installed inside the app, as under vendor/bundle:
    # a library's code, where the rest of vendor/ is the app's to load.
    INSTALLED_GEMS = %r{(?:\A|/)ruby/\d+\.\d+\.\d+/(?:bin|build_info|bundler|cache|doc|extensions|gems|plugins|specifications)/} #: Regexp

    # The picks from a list written out whose value is one of its elements
    # (PickedValues): the ones that no text of the app gives another body.
    #: () -> Array[Symbol]
    def picks
      texts = other_texts([])
      own = ClosedWorld.defined_names(Redefined.definitions(texts), texts, PickedValues::NAMES.map(&:to_s))
      PickedValues::NAMES.reject { own.key?(_1.to_s) }
    end

    # The endings of the files that hold the app's code by their kind.
    CODE_KINDS = %w[.rb .erb .rake .haml .slim .jbuilder .builder .ru .rabl].freeze #: Array[String]

    # The app's files with code that the caller does not read, each with its
    # text: Ruby that the check leaves out, templates, and a file of any
    # other name that Ruby would run, since a load takes it all the same. In
    # a folder where tools write, a file counts once one of the texts names
    # it, or runs a file that it does not name. Every reader that asks who else calls a method reads this one list.
    # @rbs read: Array[String]
    #: (Array[String]) -> Hash[String, String]
    def other_texts(read)
      texts = @other_texts ||= begin
        texts, apart = code_texts
        found = texts.except(*apart.to_a)
        pages = file_pages(found)
        @file_pages = pages.keys.to_set
        found = found.merge(InlineTemplates.texts(found), pages)
        renamed = Renamed.new(found, @evaluations)
        @renamed = renamed
        found = renamed.plain(found)
        @loaded_blocks = LoadedBlocks.plain?(found)
        @loaded_blocks ? LoadedBlocks.named(found) : found
      end
      taken = read.to_set
      texts.reject { |path, _| taken.include?(path) }
    end

    # Keep the files as written. A caller may also read one as a template,
    # in which case its Ruby counts as a separate unchecked file.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def file_pages(texts)
      pages = {} #: Hash[String, String]
      return pages unless InlineTemplates.reads_files?(texts)

      stores = local_gems
      each_file(@root) do |path, real|
        next if real.start_with?(*stores) || real.match?(INSTALLED_GEMS)
        next if WRITTEN.include?(path.split("/").first) && !path.end_with?(".erb")

        code = InlineTemplates.compiled(File.read(File.join(@root, path), encoding: "UTF-8"))
        next unless code

        key = "ERB/#{real}.rb"
        key += ".rb" while texts.key?(key) || pages.key?(key)
        pages[key] = code
      end
      pages
    end

    # The app's files that never run beside its code (ToolFiles).
    #: () -> Set[String]
    def tool_files = code_texts.last

    # Every file of other_texts with its text as written, and the ones of
    # them that never run beside the app.
    #: () -> [Hash[String, String], Set[String]]
    def code_texts
      @code_texts ||= begin
        files = Dir.glob("**/*", File::FNM_DOTMATCH, base: @root).sort.reject { %w[.git .sigfactory].include?(_1.split("/").first) }
        # As with gems outside the workspace, an unresolved load alone
        # does not turn a bundle store into application source.
        roots = local_gems
        stored, files = files.partition { _1.start_with?(*roots) }
        locked = ToolFiles.locked(bundled)
        libraries, files = files.partition { _1.start_with?(*locked) }
        files.reject! { _1.match?(INSTALLED_GEMS) }
        if !libraries.empty? && (files + libraries).any? { File.symlink?(File.join(@root, _1)) }
          files.concat(libraries)
          libraries.clear
        end
        written = files.select { File.basename(_1) == CALLS }.flat_map { copies(File.dirname(_1)) }.to_set
        gone = @replaced
        files = files.reject { written.include?(_1) || (gone && _1.start_with?(gone)) }
        # RBS that names a class alone parses as Ruby.
        apart, own = files.partition { %w[node_modules tmp log coverage sig].include?(_1.split("/").first) || _1.end_with?(".rbs") }
        found = own.filter_map { |path| (text = code_of(path)) && [path, text] }.to_h
        added = found #: Hash[String, String]
        listing = false
        until added.empty?
          paths = LoadedFiles.named(apart, added.values)
          listing = true if added.each_value.any? { LoadedFiles.unspelled?(_1) }
          paths |= listed(apart) if listing
          apart -= paths
          unless stored.empty?
            direct = stored_files(added, stored, roots) & stored
            paths.concat(direct)
            stored -= direct
          end
          loaded = ToolFiles.loaded_gems(libraries, added, INSTALLED_GEMS)
          libraries -= loaded
          paths.concat(loaded)
          added = paths.filter_map { |path| (text = code_of(path)) && [path, text] }.to_h
          found.merge!(added)
        end
        # The texts hold a shell script as the Ruby in it, or as Ruby where
        # it happens to parse, so ToolFiles gets it as it is written too.
        commands = files.select { _1.match?(ToolFiles::COMMANDS) && File.extname(_1) != ".rb" && File.file?(File.join(@root, _1)) }.map { File.binread(File.join(@root, _1)) }.grep_v(/\A#!.*ruby/)
        [found, ToolFiles.of(found, commands:).merge(libraries).merge(stored)] #: [Hash[String, String], Set[String]]
      end
    end

    # Follow written paths from the caller and the project root. Use
    # the real path so a directory link inside or outside a gem counts.
    # @rbs texts: Hash[String, String]
    # @rbs stored: Array[String]
    # @rbs roots: Array[String]
    #: (Hash[String, String], Array[String], Array[String]) -> Array[String]
    def stored_files(texts, stored, roots)
      root = File.realpath(@root)
      found = [] #: Array[String]
      endings = Set.new #: Set[String]
      mentioned = Set.new #: Set[String]
      texts.each do |file, text|
        next unless text.include?("/") || text.match?(LoadedFiles::WORDS)

        tree = Trees.of(text)
        fragments = Set.new #: Set[String]
        names = text.scan(/[^\s"'\x60(){}\[\],;]+/).grep(/\//).map(&:to_s)
        if tree.success?
          directory = File.dirname(File.join(root, file))
          nodes = [tree.value] #: Array[Prism::Node]
          nodes.each do |node|
            nodes.concat(node.compact_child_nodes)
            # Array operations and user helpers can put written path
            # components together in many ways. Keep every matching
            # basename when the call spells parts of a computed path.
            if node.is_a?(Prism::CallNode) && %i[load require_relative require autoload].include?(node.name)
              arg = node.arguments&.arguments&.at(node.name == :autoload ? 1 : 0)
              if arg && !arg.is_a?(Prism::StringNode)
                parts = [arg] #: Array[Prism::Node]
                literals = [] #: Array[Prism::StringNode]
                parts.each do |part|
                  parts.concat(part.compact_child_nodes)
                  literals << part if part.is_a?(Prism::StringNode)
                  value = RunPatterns.written_path(part, directory)
                  next unless value && !value.include?("\0")

                  fragments << value
                  endings << File.basename(value)
                end
                # File names can be computed by arbitrary helpers. When
                # the argument spells a stored gem's location, keep that
                # gem as a candidate, even if the leaf name is unknown.
                unless literals.empty?
                  words = literals.sort_by { _1.location.start_offset }.map(&:unescaped)
                  components = words.flat_map { _1.split("/") }
                  spelling = words.join.delete("/")
                  roots.each do |prefix|
                    if (prefix.split("/") - components).empty? || spelling.include?(prefix.delete("/"))
                      mentioned << prefix
                    end
                  end
                end
              end
            end
            name = RunPatterns.written_path(node, directory)
            names << name if name
          end
        end
        names.uniq.each do |name|
          next if name.empty? || name.start_with?("~") || name.include?("\0") || name.include?("\n")
          [root, File.dirname(File.join(root, file))].each do |base|
            full = File.expand_path(name, base)
            next unless full.start_with?("#{root}/")

            # A directory link can name a subdirectory of a stored gem.
            if fragments.include?(name) && File.directory?(full)
              prefix = "#{File.realpath(full).delete_prefix("#{root}/")}/"
              mentioned << prefix if prefix.start_with?(*roots)
            end
            [full, "#{full}.rb"].each do |candidate|
              next unless File.file?(candidate)

              found << File.realpath(candidate).delete_prefix("#{root}/")
            end
          rescue SystemCallError, ArgumentError
            next
          end
        end
      end
      prefixes = mentioned.to_a
      found.concat(stored.select { _1.start_with?(*prefixes) }) unless prefixes.empty?
      unless endings.empty?
        found.concat(stored.select do |candidate|
          !candidate.match?(INSTALLED_GEMS) &&
            (endings.include?(File.basename(candidate)) || endings.include?(File.basename(candidate, ".rb")))
        end)
      end
      found.uniq
    end

    # Reflect.library_folders reads each activated gem at its full path.
    # Only count a copy in this bundle's store, never the store itself,
    # an unrelated checkout, or a directory named vendor/cache alone.
    #: () -> Array[String]
    def local_gems
      return [] unless defined?(Bundler) && Bundler.respond_to?(:app_cache)

      root = File.realpath(@root)
      return [] unless File.realpath(Bundler.root.to_s) == root

      stores = [Bundler.app_cache, Bundler.bundle_path].map { File.expand_path(_1.to_s) }
      stores.select! { |dir| dir.start_with?("#{root}/") && File.directory?(dir) && File.realpath(dir) == dir }
      return [] if stores.empty?

      lock = bundled
      return [] unless lock

      locked = Bundler::LockfileParser.new(lock).specs.map(&:full_name).to_set
      Gem.loaded_specs.values.filter_map do |spec|
        next unless locked.include?(spec.full_name)
        path = File.expand_path(spec.full_gem_path)
        next unless stores.any? { path.start_with?("#{_1}/") }
        next unless File.directory?(path) && File.realpath(path) == path
        next if path.start_with?("#{Bundler.app_cache}/") && !File.file?(File.join(path, ".bundlecache"))

        "#{path.delete_prefix("#{root}/")}/"
      end
    rescue SystemCallError, ArgumentError, Bundler::BundlerError
      []
    end

    # The text of the lock that Bundler reads in the app's folder.
    #: () -> String?
    def bundled
      path = %w[Gemfile.lock gems.locked].map { File.join(@root, _1) }.find { File.file?(_1) }
      Inputs.text(path) if path
    end

    # The files of other_texts whose code runs with the checked files. The
    # tests, scripts, and examples of a plain project run apart from what a
    # user of the gem loads, and a user's own code can do the same things
    # unseen. A file beside the checked ones, which the Steepfile ignores or
    # no target names, is a part of the gem like them.
    # @rbs read: Array[String]
    #: (Array[String]) -> Hash[String, String]
    def left_out(read)
      texts = other_texts(read)
      return texts unless plain?

      folders = read.filter_map { |path| path.split("/").first if path.include?("/") }.to_set
      beside = texts.select { |path, _| @file_pages.include?(path) || (path.include?("/") && folders.include?(path.split("/").first)) }
      return beside if beside.size == texts.size

      sources = other_texts([]).slice(*read).values + beside.values
      beside.merge(ToolFiles.loaded(sources, texts.except(*beside.keys)))
    end

    # The secret that Rails writes for one machine and reads as a string. A
    # secret of letters alone parses as Ruby.
    LOCAL_SECRET = "tmp/local_secret.txt" #: String

    # The files, of a folder where tools write, that a text may run without
    # naming them. A listing can reach any folder (`Dir["**/*.rules"]`), so the
    # folder is not asked. The packages of a script language and the pages of
    # a coverage report are too many to read, and a log is too long, so there
    # the kind decides.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Array[String]
    def listed(paths)
      paths.select do |path|
        Workspace.code_kind?(path) || !(path.start_with?("node_modules/", "coverage/") || path.end_with?(".log", ".rbs") || path == LOCAL_SECRET)
      end
    end

    # Leaves a folder out of the app's texts, for a command that is about to
    # delete it and write it again.
    # @rbs folder: String
    #: (String) -> void
    def replacing(folder)
      @replaced = "#{folder.delete_prefix("#{File.expand_path(@root)}/")}/"
      @other_texts = @code_texts = nil
      @renamed = nil
    end

    # The files by which a folder that the templates and checked commands
    # wrote is known: the list of its texts, and the checker's calls over
    # them.
    COMPILED = "templates.json" #: String
    CALLS = "calls.json" #: String
    CALLS_HEAD = '{"version":1,"files":[' #: String

    # The files of a folder that hold nothing the app's own files do not:
    # the two lists, which are data, and each noted copy that still says what
    # the app's file says now. Anything else there counts as the app's: a
    # program may load a file that someone added, or a copy of an older text.
    # @rbs folder: String
    #: (String) -> Array[String]
    def copies(folder)
      list = File.join(folder, COMPILED)
      calls = File.join(folder, CALLS)
      return [] unless File.file?(File.join(@root, list)) && File.binread(File.join(@root, calls), CALLS_HEAD.size) == CALLS_HEAD

      JSON.parse(File.read(File.join(@root, calls), encoding: "UTF-8"))
      noted = JSON.parse(File.read(File.join(@root, list), encoding: "UTF-8")).to_h.fetch("noted", nil).to_a #: Array[Hash[String, String]]
      same = noted.select { |entry| digest_of(entry["path"]) == entry["original"] && digest_of(File.join(folder, entry["text"].to_s)) == entry["digest"] }
      [list, calls] + same.map { File.join(folder, _1.fetch("text")) }
    rescue JSON::ParserError, TypeError
      []
    end

    # The digest of the bytes of a file of the app, or nil where it is gone.
    # @rbs path: String?
    #: (String?) -> String?
    def digest_of(path)
      full = File.join(@root, path.to_s)
      Digest::SHA256.file(full).hexdigest if File.file?(full)
    end

    # The texts as the readers of what the app may replace read them: with
    # Ruby's own names where the app gives another to one of Ruby's methods
    # that change a class (Renamed), and with a class that a loader hands to
    # a block under its own name (LoadedBlocks), as other_texts are already.
    # lists is false for a reader that hands the texts to the checker.
    # @rbs texts: Hash[String, String]
    # @rbs lists: bool
    #: (Hash[String, String], ?lists: bool) -> Hash[String, String]
    def by_own_names(texts, lists: true)
      other_texts([]) unless @renamed
      texts = @renamed&.plain(texts, lists:) || texts
      @loaded_blocks ? LoadedBlocks.named(texts) : texts
    end

    # The checker's calls with the names that the texts of by_own_names have.
    # A mail that a record of Devise sends has the mailer for its receiver.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Parameters::Call]
    def calls_by_own_names(calls) = RecordMails.received(GivenNames.known.mailed, @renamed&.called(calls) || calls, GivenNames.known.beside)

    # Whether a file holds code by its kind.
    # @rbs path: String
    #: (String) -> bool
    def self.code_kind?(path)
      CODE_KINDS.include?(File.extname(path)) || File.basename(path) == "Rakefile" ||
        (File.extname(path).empty? && %w[bin script exe].include?(path.split("/").first))
    end

    # Rails runs ERB in configuration files and constructs objects for
    # tags that name classes.
    #: (String, String) -> bool
    def self.yaml_code?(path, text)
      path.end_with?(".yml", ".yaml") && (text.include?("<%") || text.match?(Loaders::TAG))
    end

    # The text of a file that holds code, or nil.
    # @rbs path: String
    #: (String) -> String?
    def code_of(path)
      full = File.join(@root, path)
      return unless File.file?(full)
      return @written_out.fetch(path) if @written_out.key?(path)

      by_kind = Workspace.code_kind?(path)
      return if !by_kind && File.binread(full, 200).to_s.include?("\0")

      text = Inputs.text(full)
      return text if by_kind || Workspace.yaml_code?(path, text) || LoadedFiles.code?(text)

      LoadedFiles.commands(path, text)
    end

    # The facts of a plain project, from its text alone, written as
    # reflect writes a booted app's. Its classes and modules come from the
    # checked files on every run (outlines), so the facts hold none, and
    # the parts that only a booted Rails app answers are empty. The
    # answers about its own signature files stay empty too: nothing but a
    # run of the code could say whether one is false, so FalseSignatures
    # says nothing of them. The methods the contracts stand on are not
    # answered either, so no contract stands.
    # @rbs declared: Array[String]?
    # @rbs referenced: Array[Facts::Reference]?
    # @rbs read: Array[String]
    # @rbs checked: Array[String]
    #: (Array[String]?, Array[Facts::Reference]?, Array[String], Array[String]) -> Facts
    def read_text(declared, referenced, read, checked)
      config = File.join(@root, Init::CONFIG)
      switches = Plain.switches(File.file?(config) ? Inputs.text(config) : nil)
    rescue Plain::Unreadable => e
      raise BootFailed.new(e.message, "")
    else
      libraries = if declared
                    asked = Signatures::STANDARD_LIBRARIES.sort
                    texts = checked.select { Project.ruby?(_1) }.sort.map { Inputs.text(File.join(@root, _1)) }
                    lock = File.join(@root, "Gemfile.lock")
                    loaded = Plain.libraries(texts, File.file?(lock) ? Inputs.text(lock) : nil, asked)
                    Facts::Libraries.new(asked: asked, loaded: loaded, read: loaded & read)
                  end
      empty = [] #: Array[untyped]
      facts = Facts.new(
        read_from: "text", ruby: Inputs::RUBY, rails: "", inputs: Inputs.read(@root, [*Inputs::PLAIN, *Inputs::SIGNATURES]),
        routes: empty, route_extensions: empty, route_helpers: empty, route_overrides: {}, named_route_helpers: empty, namespaces: empty, models: empty, tableless: empty, unloaded: empty, required: empty,
        outside: (empty if declared), referenced: referenced, indexed: {}, lineages: {}, installations: {}, libraries: libraries, bodies: nil, typed_methods: nil, expansions: nil,
        patches: empty, views: empty, tested_view: nil, controllers: empty, templates: empty, config_options: empty, load_hooks: empty, binding_writer: nil, block_binding_writer: nil, other_raises: empty, class_named: empty, association_targets: {}, polymorphic_readers: {}, posers: empty, stand_ins: empty, class_checks: nil, other_holders: empty, odd_defaults: empty, evaluations: {}, library_writes: {}, core_places: nil, nil_answers: nil, class_answers: nil, literal_answers: nil, every_answers: nil, name_definers: empty, answers: empty,
        infer_types: switches.fetch("infer_types"), check_templates: switches.fetch("check_templates"), check_tests: switches.fetch("check_tests"), check_db: switches.fetch("check_db"), check_scripts: switches.fetch("check_scripts"),
        untyped_constants: empty, constants: empty, held_constants: {}, beside_constants: {}, held_elements: {}, anonymous_concerns: empty, application_object: nil, endpoints: nil, forms: nil, graphql: nil, test_libraries: nil, rake_files: nil, required_constants: {}, library_files: nil, library_calls: {}, library_runs: nil, library_delegators: nil
      )
      write_facts(facts)
      facts
    end

    # Single non-receiver result types declared in the app's own sig/ files
    # for method names that a delegate forwards to. Also returns the set of
    # [owner, name] keys declared ambiguously or with an unusable return type
    # so ancestor walks stop at the first declaring class/module instead of
    # falling through to a parent's simpler return type.
    # @rbs names: Set[String]
    #: (Set[String]) -> [Hash[[String, String], String], Set[[String, String]]]
    def declared_delegate_results(names)
      found = {} #: Hash[[String, String], String]
      ambiguous = Set.new #: Set[[String, String]]
      all_decls = [] #: Array[RBS::AST::Declarations::t]
      Dir.glob(File.join(@root, "sig", "**", "*.rbs")).sort.each do |path|
        next if path.include?("/sig/sigfactory/")

        _, _, decls = RBS::Parser.parse_signature(Inputs.text(path))
        all_decls.concat(decls)
      rescue RBS::ParsingError
        return [{}, Set.new]
      end
      nested_names = collect_declared_names(all_decls, [])
      collect_declared_returns(all_decls, [], names, nested_names, found, ambiguous)
      ambiguous.each { found.delete(_1) }
      [found, ambiguous]
    end

    # @rbs decls: Array[RBS::AST::Declarations::t]
    # @rbs nesting: Array[String]
    #: (Array[RBS::AST::Declarations::t], Array[String]) -> Set[String]
    def collect_declared_names(decls, nesting)
      seen = Set.new #: Set[String]
      decls.each do |decl|
        type_name =
          case decl
          when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module then decl.name
          when RBS::AST::Declarations::ClassAlias, RBS::AST::Declarations::ModuleAlias then decl.new_name
          else next
          end
        parts = type_name.namespace.path.map(&:to_s) + [type_name.name.to_s]
        inner = type_name.absolute? ? parts : nesting + parts
        seen << inner.join("::")
        if decl.is_a?(RBS::AST::Declarations::Class) || decl.is_a?(RBS::AST::Declarations::Module)
          nested = decl.members.filter_map { _1 if _1.is_a?(RBS::AST::Declarations::Class) || _1.is_a?(RBS::AST::Declarations::Module) || _1.is_a?(RBS::AST::Declarations::ClassAlias) || _1.is_a?(RBS::AST::Declarations::ModuleAlias) } #: Array[RBS::AST::Declarations::t]
          seen.merge(collect_declared_names(nested, inner))
        end
      end
      seen
    end

    # @rbs decls: Array[RBS::AST::Declarations::t]
    # @rbs nesting: Array[String]
    # @rbs names: Set[String]
    # @rbs declared_names: Set[String]
    # @rbs found: Hash[[String, String], String]
    # @rbs ambiguous: Set[[String, String]]
    #: (Array[RBS::AST::Declarations::t], Array[String], Set[String], Set[String], Hash[[String, String], String], Set[[String, String]]) -> void
    def collect_declared_returns(decls, nesting, names, declared_names, found, ambiguous)
      decls.each do |decl|
        case decl
        when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
          parts = decl.name.namespace.path.map(&:to_s) + [decl.name.name.to_s]
          inner = decl.name.absolute? ? parts : nesting + parts
          owner = inner.join("::")
          decl.members.each do |member|
            next unless member.is_a?(RBS::AST::Members::MethodDefinition) && member.kind == :instance

            mname = member.name.to_s
            next unless names.include?(mname)

            key = [owner, mname] #: [String, String]
            if member.overloading?
              ambiguous << key
              next
            end

            results = member.overloads.map do |ov|
              next nil unless ov.method_type.type_params.empty?

              rt = ov.method_type.type.return_type
              next nil unless rt.is_a?(RBS::Types::ClassInstance) && rt.args.empty?

              if rt.name.absolute?
                rt.name.to_s
              else
                rel = rt.name.to_s
                next nil if rel.include?("::") || inner.include?(rel)

                shadowed = (1..inner.size).any? { |len| declared_names.include?([*inner.first(len), rel].join("::")) }
                next nil if shadowed

                "::#{rel}"
              end
            end
            if results.empty? || results.any?(&:nil?) || results.uniq.size != 1 || (found.key?(key) && found[key] != results.first)
              ambiguous << key
            elsif (one = results.first)
              found[key] = one
            end
          end
          nested = decl.members.filter_map { _1 if _1.is_a?(RBS::AST::Declarations::Class) || _1.is_a?(RBS::AST::Declarations::Module) } #: Array[RBS::AST::Declarations::t]
          collect_declared_returns(nested, inner, names, declared_names, found, ambiguous)
        end
      end
    end

    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    #: (Facts, Hash[String, String]) -> Facts
    def library_facts(facts, texts)
      delegators = DelegationMacros.macros(texts)
      delegators.empty? ? facts : facts.with(library_delegators: delegators)
    end

    # The facts, read again from the app when they are missing, when a
    # file they depend on changed, or when the claims of the app's own
    # signature files name something the facts do not answer. When only a
    # signature input changed, such as one of the app's own signature
    # files, and the facts answer every name the claims name, the facts
    # stand without a boot: their record of the inputs is brought up to
    # date, and they keep the answers the claims still ask for.
    # Facts read with no declarations to hold the classes and modules
    # outside the app's code against, as sigfactory facts reads them, are
    # read again too, and so are facts that another Ruby wrote.
    # libraries says the declarations hold the libraries the Steepfile
    # names; without them, nothing says which classes outside the app's
    # code have a signature, so the facts describe none.
    # The constants the checked files name that nothing sigfactory read
    # defines are asked about too, and facts that were not asked about one
    # of them are read again: the checked files include ones, such as the
    # tests, that are no input of the facts.
    # reading names the standard libraries whose signatures the
    # declarations hold. Facts read with others of the ones the app can
    # call are read again: the app says what a gem added to a class of
    # Ruby's only for a class that was declared when it was asked, as Date
    # is once the date library is read. So are facts that were not asked
    # about a standard library this RBS ships.
    # @rbs declared: Declarations
    # @rbs libraries: bool
    # @rbs checked: Array[String]
    # So are facts that do not answer for a method a contract stands on,
    # as the facts an older sigfactory wrote do not.
    # @rbs reading: Array[String]
    # brief says that the caller asks again, so a first boot may leave out
    # what takes most of its time (reflect).
    # @rbs brief: bool
    #: (Declarations, libraries: bool, ?checked: Array[String], ?reading: Array[String], ?brief: bool, ?snapshot: Facts::Snapshot?) -> Facts
    def fresh_facts(declared, libraries:, checked: [], reading: [], brief: false, snapshot: nil) = standing(facts_now(declared, libraries:, checked:, reading:, brief:, snapshot:))

    # @rbs declared: Declarations
    # @rbs libraries: bool
    # @rbs checked: Array[String]
    # @rbs reading: Array[String]
    # @rbs brief: bool
    # @rbs snapshot: Facts::Snapshot?
    #: (Declarations, libraries: bool, checked: Array[String], reading: Array[String], brief: bool, snapshot: Facts::Snapshot?) -> Facts
    def facts_now(declared, libraries:, checked:, reading:, brief:, snapshot:)
      unheld = @unheld
      raise BootFailed.new(unheld, "") if unheld

      claims = asking(declared, checked)
      names = (declared.names if libraries)
      # The text of a plain project is read again on every run: it costs a
      # parse of the checked files, as the outlines do, and boots nothing.
      return reflect(claims, names, (unknown_references(checked, declared) if libraries), reading, checked: checked) if plain?
      current = facts(snapshot)
      referenced = (unknown_references(checked, declared) if libraries)
      asked = current&.referenced
      unasked = referenced && (asked.nil? || !(referenced - asked).empty?)
      known = current&.libraries
      unread = libraries && (known.nil? || known.read != (known.loaded & reading) || known.asked.to_set != Signatures::STANDARD_LIBRARIES)
      helpers = test_requires
      # The facts follow each test helper's literal requires, in order.
      unrequired = libraries && current&.test_libraries&.map { [_1.feature, _1.helper] } != helpers
      # The helper is an input only while every entry loads it directly.
      # Check this boundary again on additions, edits and removals without
      # making every test body a reason to boot Rails.
      if libraries && current && helpers.any? { |feature, _| feature == "rails/test_help" }
        unrequired ||= current.inputs.patterns.include?(Inputs::QUERY_HELPER) != Inputs.direct_test_loads?(@root)
      end
      # And whether a checked file is a Rake file, which no input names either.
      rake = libraries && tasks?(checked)
      unraked = current && current.rake_files.nil? == rake
      # And the requires of the checked files, which are not all inputs.
      requires = own_requires(checked)
      unbrought = libraries && current && !(requires - current.required_constants.keys).empty?
      # And of the calls of the libraries that may reach a method of theirs.
      sent = libraries && current ? sent_by_parameter : [] #: Array[String]
      # And whether one may run a method that no boot loads, as a test's.
      unworded = libraries && current && @closed_world && current.infer_types && (current.library_runs.nil? || !(taking(checked) - current.library_runs.map { _1.with(place: nil) }).empty?)
      uncalled = current && (unworded || !(sent - current.library_calls.keys).empty? || (!sent.empty? && !(outside_requires - current.inputs.files.keys).empty?))
      # And of each file a library runs, which object it runs on.
      unrun = libraries && LibraryFiles.among(checked) != (current&.library_files&.files || []).map(&:path)
      # Reflect records a patch only for a declared owner. Removing its
      # last declaration can move it back to outside. Keeping the previous
      # patch would leave a different ancestor chain from a fresh boot.
      removed_patch = names && current && current.patches.any? { !names.include?(_1.name) }
      return reflect(claims, names, referenced, reading, checked: checked, helpers: helpers, rake: rake, requires: requires, brief: brief && current.nil?) if current.nil? || removed_patch || unbrought || uncalled || other_ruby?(current) || (libraries && current.outside.nil?) || unasked || unread || unrequired || unraked || unrun || (libraries && current.infer_types && !File.file?(lookup)) || current.core_places&.asked != LibraryPlaces::ASKED || claims.unanswered(current.answers) || Contracts.unanswered?(@contracts, current.bodies, current.typed_methods, current.expansions)

      inputs = current.inputs.reread(@root)
      changes = inputs.changes_since(current.inputs)
      return current if changes.empty?
      return reflect(claims, names, referenced, reading, checked: checked, helpers: helpers, rake: rake, requires: requires) unless changes.all? { Inputs.signature_only?(_1) }

      refreshed = current.with(inputs: inputs, answers: claims.kept(current.answers))
      write_facts(refreshed)
      refreshed
    end

    # What the app is asked: whether what its own signature files claim is
    # so, and what the methods take that the checked code calls on a class of
    # a library and no signature declares (UnsaidMethods).
    # @rbs declared: Declarations
    # @rbs checked: Array[String]
    #: (Declarations, Array[String]) -> FalseSignatures::Claims
    def asking(declared, checked)
      return declared.claims if plain?

      texts = checked.select { Project.ruby?(_1) }.sort.to_h { [_1, Inputs.text(File.join(@root, _1))] }
      declared.claims.with(unsaid: UnsaidMethods.of(texts, declared))
    end

    # What gives the action of a request another name while it runs, as
    # `self.action_name = "show"`: Rails asks that name which callbacks to run.
    RENAMES_ACTION = /\baction_name\s*=(?![=~>])|\bdef\s+(?:self\.)?action_name\b|:action_name=?(?![\w?!:])|["']action_name=?["']|_action_name\b/ #: Regexp

    # The facts of an app whose code may give a request another action's name
    # say of no callback that it runs for some actions alone: any of them may
    # run it, and none surely does. A test names an action before the request
    # has one, and Rails then writes the name itself.
    # @rbs facts: Facts
    # @rbs checked: Array[String]
    #: (Facts, Array[String]) -> Facts
    def without_filters(facts, checked)
      return facts if facts.controllers.none? { |one| [*one.callbacks, *one.arounds].any? { _1.only || !_1.except.empty? } } || !renames_action(checked)

      facts.with(controllers: facts.controllers.map do |one|
        one.with(callbacks: one.callbacks.map { _1.only || !_1.except.empty? ? _1.with(only: nil, except: [], conditional: true) : _1 },
                 arounds: one.arounds.map { _1.with(only: nil, except: []) })
      end)
    end

    # The place of the app's code that may name the action of a request.
    # @rbs checked: Array[String]
    #: (Array[String]) -> String?
    def renames_action(checked)
      texts = checked.to_h { [_1, Inputs.text(File.join(@root, _1))] } #: Hash[String, String]
      [texts, other_texts(checked)].each do |some|
        some.each do |path, text|
          at = path.start_with?("test/", "spec/", "features/") ? nil : text.index(RENAMES_ACTION)
          return "#{path}:#{text[0, at].to_s.count("\n") + 1}" if at
        end
      end
      nil
    end

    # The facts with the values a run fills from the checked files
    # (Contracts::CHECKED_EXPANSIONS), which the facts never keep: the
    # spec constants and names of dynamic matchers in those files. Signatures
    # keeps the ones whose predicate a class or module holds.
    # @rbs facts: Facts
    # @rbs checked: Array[String]
    # @rbs declared: Declarations
    #: (Facts, Array[String], Declarations) -> Facts
    def with_checked(facts, checked, declared)
      facts = without_filters(facts, checked)
      texts = checked.select { Project.ruby?(_1) }.to_h { [_1, Inputs.text(File.join(@root, _1))] } #: Hash[String, String]
      facts = UnsureCallbacks.apply(facts, texts.merge(other_texts(checked))) unless facts.controllers.empty?
      before = facts
      facts = facts.with(held_constants: knowing(checked, facts, declared) { without_same_named(literal_constants(facts), facts) })
      local = SpecConstants.new if facts.reads_tests?
      names = [] #: Array[String]
      tags = [] #: Array[String]
      keys = facts.templates.filter_map(&:code).flat_map { BuilderKeys.of(_1) }
      rows = {} #: Hash[String, Array[Hash[String, String]]]
      checked.sort.each do |path|
        next unless local || Project.ruby?(path)
        text = Inputs.text(File.join(@root, path))
        local&.read(path, text)
        next unless Project.ruby?(path)

        names.concat(Outline.matchers(text))
        tags.concat(Outline.tags(text))
        keys.concat(BuilderKeys.of(text))
        Outline.environment_questions(text).each { (rows["environment_questions"] ||= []) << { "accessor" => _1 } }
        Outline.custom_matchers(text).each do |source, name, line|
          entry = name ? { "accessor" => name } : { "place" => "#{path}:#{line}" }
          (rows[source] ||= []) << entry
        end
      end
      questions = text_questions(checked)
      rows["text_questions"] = questions.map { { "accessor" => _1 } } unless questions.empty?
      tags = tags.uniq.sort.reject { before.read_from == "text" || any_object_answers?(before, _1) }
      rows["custom_tags"] = tags.map { { "accessor" => _1 } } unless tags.empty?
      rows["builder_keys"] = keys.uniq.sort.map { { "accessor" => _1 } } unless keys.empty?
      rows["predicate_matchers"] = names.uniq.sort.map { { "accessor" => _1 } } unless names.empty?
      if local
        names_to_add = local.names.reject { declared.declared?(_1) || facts.namespace(_1) || facts.untyped_constants.include?(_1) }
        facts = facts.with(constants: facts.constants | names_to_add) unless names_to_add.empty?
      end
      facts = facts.with(expansions: (facts.expansions || {}).merge(rows.transform_values(&:uniq))) unless rows.empty?
      # known_names reads nothing that changed here, and takes seconds in a
      # large app, so what it found stands for these facts too.
      kept = @known_names
      @known_names = [facts, kept[1], kept[2], kept[3]] if kept && kept[0].equal?(before)
      facts
    end

    # The questions the checked files ask of any value (Outline.questions),
    # where one of them makes a text that answers each. No text says which
    # value is asked, and such a text answers every one.
    # @rbs checked: Array[String]
    #: (Array[String]) -> Array[String]
    def text_questions(checked)
      texts = checked.select { Project.ruby?(_1) }.map { Inputs.text(File.join(@root, _1)) }
      texts.any? { _1.match?(INQUIRY) } ? texts.flat_map { Outline.questions(_1) }.uniq.sort : []
    end

    # What a text says that makes a text which answers questions.
    INQUIRY = /\binquiry\b|\bStringInquirer\b/ #: Regexp

    # The files that Ruby reads as they are, by their ending and by their name.
    RUBY_KINDS = %w[.rb .rake .ru .gemspec .thor].freeze #: Array[String]
    RUBY_NAMES = %w[Rakefile Gemfile Thorfile Guardfile Capfile Steepfile Vagrantfile .irbrc .pryrc].freeze #: Array[String]
    # The folders that hold no code of the app, and those where the app and
    # its tools write, which count by their Ruby files alone: a script there
    # may still be required.
    NOT_CODE = %w[.git .sigfactory node_modules sig vendor/bundle vendor/cache].freeze #: Array[String]
    WRITTEN = %w[tmp log storage public coverage].freeze #: Array[String]
    TEMPLATES = %w[.erb .haml .slim .jbuilder .builder .rabl .ruby .arb .axlsx .prawn .jb].freeze #: Array[String]
    SHELL = %r{\A#!.*/(?:env )?(?:ba|z|da)?sh\b}n #: Regexp
    # The endings of files that no template handler and no Ruby reads.
    ASSETS = %w[.js .mjs .ts .css .scss .sass .map .json .svg .png .jpg .jpeg .gif .webp .ico .woff .woff2 .ttf .md .txt .pdf .zip .mp3 .mp4 .webm .mov .avif .sqlite3 .lock .rbs .coffee .less .ignore].freeze #: Array[String]

    # The type of each constant the booted app holds that the app's texts
    # settle (LiteralConstants), where the class of the value agrees. Every
    # Ruby file of the app is read, checked or not, since each may write the
    # constant, as a test that stubs it does. It stands on
    # LiteralConstants::PREMISE.
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, String]
    def literal_constants(facts)
      none = {} #: Hash[String, String]
      return none if facts.held_constants.empty? || !@literal_constants

      texts, templates, others = code_files
      held = facts.held_constants
      types = LiteralConstants.types(texts, templates.values, others.values, skipped: NOT_CODE, linked: @linked, readable: held.keys - facts.beside_constants.keys, held:, elements: facts.held_elements,
                                                                             answered: ->(name, owners, itself) { answered?(texts, facts, name, owners, itself) })
      held.filter_map { |path, name| (type = types[path]) && (type == "bool" ? name.match?(/\A(?:True|False)Class\z/) : type.match?(/\A::#{name}(?!\w|::)/)) ? [path, type] : nil }.to_h
    end

    # Whether a definition of the texts may answer a method that Ruby or a
    # library defines, on an object of one of the classes, or with itself on
    # the class itself. The definition of a module may, as code may mix it
    # in, and that of a class of the app's own only where the classes descend
    # from it. A module of the texts that code prepends answers with its own
    # definitions, which count alone.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs name: String
    # @rbs owners: Array[String]
    # @rbs itself: bool
    #: (Hash[String, String], Facts, String, Array[String], bool, ?definitions: Array[Redefined::Definition]) -> bool
    def answered?(texts, facts, name, owners, itself, definitions: Redefined.definitions(texts))
      line = owners.dup
      line.each { |each| (above = facts.namespace(each)&.superclass) && !line.include?(above) && line << above }
      definitions.any? do |each|
        next if each.names.nil? && (given = each.label[/\Aprepend of (\S+)/, 1]) && module_text?(texts, given)
        next unless ClosedWorld.gives_in_sight?(each, name) { Outline.spelled_in(texts.fetch(each.path, ""), [name]).to_set }

        each.owners.nil? || each.owners.any? do |owner|
          owner = owner.delete_prefix("::")
          next true if owner == Redefined::ANY || module_text?(texts, owner)
          next !itself || each.singleton != true if %w[Object Kernel BasicObject].include?(owner)
          next each.singleton != true if itself && %w[Class Module].include?(owner)

          each.singleton != !itself && (line.include?(owner) || (itself && facts.namespace(owner).nil?))
        end
      end
    end

    # Whether the texts open a module of the name.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    #: (Hash[String, String], String) -> bool
    def module_text?(texts, name)
      last = Regexp.escape(name.split("::").last.to_s)
      texts.each_value.any? { _1.b.match?(/\bmodule\s+(?:\w+::)*#{last}\b/n) }
    end

    # The same constants, less each that shares its name with one of a library
    # where a read may give that one: a text reads the name in a place that
    # the booted app did not show (SameNamed), or mixes in after the boot a
    # module that brings one of the two.
    # @rbs found: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Hash[String, String]
    def without_same_named(found, facts)
      beside = facts.beside_constants.slice(*found.keys)
      return found if beside.empty?

      texts, templates, others = code_files
      every = texts.merge(templates, others).transform_values(&:scrub)
      unplaced = SameNamed.unplaced(every.except(*templates.keys).values, every.slice(*templates.keys).values,
        names: beside.keys.to_set { _1.split("::").last.to_s }, held: facts.namespaces.to_set(&:name))
      boot = ClosedWorld.boot(every, facts.load_hooks.to_h { [_1.name, _1.base] }, Redefined.definitions(every))
      mixed = ClosedWorld.mixed_later(every, ran: ran(facts), held: booted_names(facts), boot:)
      found.reject do |path, _|
        names = beside[path] or next false
        mixed.nil? || names.any? { mixed.include?(_1) } || unplaced.include?(path.split("::").last.to_s)
      end
    end

    # Every file of the app that can hold code, each with its text: the Ruby
    # ones, the templates, and the rest. The rest counts too: a file no list
    # names, such as `config/limits.rules`, may be loaded all the same, so a
    # file of any kind that Ruby would run is in it. The path is the file's
    # own, not that of a link to it, as `__dir__` gives it. An asset counts
    # only where another file spells its name, since a load of any path that
    # is no Ruby file of the app takes every type away: `import "menu"` in a
    # script for the browser is no import of Rake. The text keeps
    # bytes that are no UTF-8, as they may say that it is read wrong. This
    # is not the list of other_texts: a file there can take a type or a
    # finding of another rule away, so only this rule reads the wider one.
    #: () -> [Hash[String, String], Hash[String, String], Hash[String, String]]
    def code_files
      @code_files ||= begin
        found = [{}, {}, {}] #: [Hash[String, String], Hash[String, String], Hash[String, String]]
        @command_files = {} #: Hash[String, String]
        ruby, templates, rest = found
        assets = {} #: Hash[String, String]
        each_file(@root) do |path, real|
          full = File.join(@root, path)
          kind = File.extname(path)
          head = File.binread(full, 200).to_s
          if RUBY_KINDS.include?(kind) || RUBY_NAMES.include?(File.basename(path)) || head.match?(/\A#!.*(?:ruby|rails)/n)
            ruby[real] = File.read(full, encoding: "UTF-8")
          elsif !WRITTEN.include?(path.split("/").first)
            text = File.read(full, encoding: "UTF-8")
            if ASSETS.include?(kind)
              if LiteralConstants.ruby?(text) then assets[real] = text
              elsif kind == ".json" then @command_files[real] = text
              end
            elsif head.include?("\0") || head.match?(SHELL)
              if LiteralConstants.ruby?(text) then rest[real] = text
              elsif head.match?(SHELL) then @command_files[real] = text
              end
            else
              # Rails runs a config file as an ERB template too.
              (TEMPLATES.include?(kind) || path.include?("views/") || text.include?("<%") ? templates : rest)[real] = text
            end
          end
        end
        # config/importmap.rb names the modules of the browser.
        naming = found.flat_map { |texts| texts.except("config/importmap.rb").values }.map(&:scrub)
        assets.each { |real, text| rest[real] = text if naming.any? { _1.include?(File.basename(real)) } }
        found
      end
    end

    # The texts of the app that are no Ruby and may name a class to be run:
    # a schedule, a shell script, a line of a Procfile.
    #: () -> Hash[String, String]
    def spoken_files
      _ruby, _templates, rest = code_files
      rest.merge(@command_files)
    end

    # Each file under a folder, through links to folders too, which a glob
    # does not follow: its path from the root as it is reached, and its real
    # one, which starts with `../` where a link leads out of the app.
    # @rbs folder: String
    # @rbs seen: Set[String]
    #: (String, ?Set[String]) { (String, String) -> void } -> void
    def each_file(folder, seen = Set.new, &block)
      return unless seen.add?(File.realpath(folder))

      root = Pathname(File.realpath(@root))
      Dir.children(folder).sort.each do |name|
        full = File.join(folder, name)
        path = full.delete_prefix("#{@root}/")
        next if NOT_CODE.include?(path)

        @linked ||= File.symlink?(full)
        if File.directory?(full) then each_file(full, seen, &block)
        elsif File.file?(full) then yield path, Pathname(File.realpath(full)).relative_path_from(root).to_s
        end
      end
    end

    # The files the checked Ruby files require at their top, by the name
    # `require` takes, and the names that only the booted app can place
    # (CompactNames).
    # @rbs checked: Array[String]
    #: (Array[String]) -> Array[String]
    def own_requires(checked)
      checked.select { Project.ruby?(_1) }.flat_map { |path| (text = Inputs.text(File.join(@root, path))) && [*RequiredConstants.requires(text).keys, *CompactNames.asked(text)] }.uniq.sort
    end

    # The class methods and the private methods of the app's files that call
    # by a name a parameter holds, and the macros of the app: the libraries
    # may call one through an object of its class. A file that the check
    # leaves out counts too, since the readers of the whole app read its
    # calls.
    #: () -> Array[String]
    def sent_by_parameter
      texts = other_texts([]).filter_map { |path, text| text if Project.ruby?(path) }
      GivenNames.asked(texts) | WrittenOut.asked(texts) | SettledSends.asked(texts)
    end

    # What the types read from the bodies of methods take for granted here.
    #: () -> Array[String]
    def reading_premises = Reading::Premises::SENTENCES.reject { |name, _| @unread_premises.include?(name) }.values

    # The parameters of public methods that have their type from the callers,
    # each of which stands on the premise CLOSED_WORLD.
    # @rbs facts: Facts
    # @rbs decisions: Results::Decisions
    #: (Facts, Results::Decisions) -> Array[Parameters::Decision]
    def typed_by_callers(facts, decisions)
      return [] unless @closed_world

      hidden = facts.namespaces.flat_map { |space| space.defined_methods.reject { _1.visibility == "public" && _1.name != "initialize" }.map { ["::#{space.name}", _1.singleton ? "self.#{_1.name}" : _1.name] } }.to_set
      decisions.parameters.select { _1.type && !hidden.include?([_1.owner, _1.method]) }
    end

    # The methods of the checked files that take an argument and that code
    # outside the app may run, public ones and a class's own private ones, as
    # Reflect is asked about them (Facts::LibraryRun). It knows by itself
    # the ones that a boot loads.
    # @rbs checked: Array[String]
    #: (Array[String]) -> Array[Facts::LibraryRun]
    def taking(checked)
      found = checked.select { Project.ruby?(_1) && File.file?(File.join(@root, _1)) }.flat_map { Outline.of(Inputs.text(File.join(@root, _1)), hooks: HOOKS, path: _1) }
      methods = found.flat_map(&:defined_methods).select { (_1.visibility == "public" || (_1.visibility == "private" && _1.singleton)) && !_1.parameters.empty? }
      methods.map { Facts::LibraryRun.new(name: _1.name, parameters: _1.parameters, place: nil) }.uniq
    end

    # The files outside the app that one of its files requires by a path it
    # writes, as seen from the root. The calls in them are a library's, which
    # Reflect reads, and it makes each an input.
    #: () -> Array[String]
    def outside_requires
      root = File.realpath(@root)
      found = other_texts([]).flat_map do |path, text|
        LibraryCalls.requires(text).flat_map do |kind, written|
          next [] unless kind == :require_relative || written.match?(%r{\A(?:~?/|\.\.?/)})

          from = kind == :require_relative ? File.dirname(File.realpath(File.join(@root, path))) : root
          [written, "#{written}.rb"].map { File.expand_path(_1, from) }
        end
      end
      found.uniq.select { File.file?(_1) && !_1.end_with?(".so") }.map { Pathname(File.realpath(_1)).relative_path_from(Pathname(root)).to_s }.select { _1.start_with?("../") }.uniq.sort
    end

    # The test helpers that load the libraries of the tests, from the root.
    TEST_HELPERS = %w[test/test_helper.rb spec/spec_helper.rb spec/rails_helper.rb].freeze #: Array[String]

    # Each file the test helpers require by a literal name, with the first
    # helper that does, from the root, in the order they are read: the
    # helpers, and each file under test/ or spec/ they require_relative by
    # a literal path. Nothing of them runs.
    #: () -> Array[[String, String]]
    def test_requires
      found = {} #: Hash[String, String]
      mocks = {} #: Hash[String, Symbol]
      queue = TEST_HELPERS.select { File.file?(File.join(@root, _1)) }
      read = Set.new #: Set[String]
      while (path = queue.shift)
        next unless read.add?(path)

        program = Prism.parse_file(File.join(@root, path)).value
        choice = Specs.mock_choice(program)
        mocks[path] = choice if choice
        Specs.requires(program).each do |kind, name|
          if kind == :require
            found[name] ||= path
          else
            full = File.expand_path(name.end_with?(".rb") ? name : "#{name}.rb", File.dirname(File.join(@root, path)))
            relative = full.delete_prefix("#{File.expand_path(@root)}/")
            # The app's boot loads config/environment.rb and what it requires.
            queue << relative if relative != full && relative.start_with?("test/", "spec/") && File.file?(full)
          end
        end
      end
      # Ask for the file the chosen adapter loads in the same isolated
      # reader as the literal requires. Its presence in the lock says
      # nothing about the choice.
      helper = mocks.keys.first
      if helper && mocks.values == [:rspec] && (found.key?("rspec/rails") || found.key?("rspec/core"))
        found["rspec/core/mocking_adapters/rspec"] ||= helper
      end
      named = Specs::REQUIRES
      Dir.glob("{spec,test}/**/*.rb", base: @root).sort.each do |path|
        next if read.include?(path)

        text = Inputs.text(File.join(@root, path))
        next unless text.valid_encoding? && text.scan(named).any? { |feature,| !found.key?(feature.to_s) && !TEST_HELPERS.include?("spec/#{feature}.rb") && !TEST_HELPERS.include?("test/#{feature}.rb") }

        Specs.requires(Trees.of(text).value).each do |kind, name|
          found[name] ||= path if kind == :require && %w[spec test].none? { File.file?(File.join(@root, _1, "#{name}.rb")) }
        end
      end
      found.to_a
    end

    # The constants the checked files name that neither a signature nor
    # the source sigfactory reads defines, by where they are written. A
    # name in a path counts once it means a class or module that one of
    # those defines, as Signatures resolves it.
    # The facts do not count as defining a name. A constant that means a
    # model of a library was left out of a later request once the facts
    # held the model, so two reads of one app wrote facts that differed
    # by the command that ran, and a later read dropped what an earlier
    # one had asked. The request follows from the files alone, so every
    # read of the same files asks the same, and the outside classes and
    # modules the facts describe are asked about again. The price is one
    # more read of the app when a checked file first names a class that
    # only the booted app defines.
    # The classes of Rails that a model's signature names are asked about
    # in the same way where no signature declares them, as in an app with
    # no RBS collection.
    # So is every class and module the source defines that no signature
    # declares: the text does not say whether `class ActiveSupport::TestCase`
    # in a test helper opens a class of a library or makes a new one, and
    # the booted app does.
    # So is every class and module that only the app's own signature files
    # declare: they may give a few methods of a library's class, and the
    # booted app knows the rest.
    # So is every class and module that a contract's type names: the type
    # can be written only where the signatures know them. And so is the
    # owner of each method a contract types: a module that answers the
    # name ahead of another owner, as a test helper ahead of a
    # controller's, keeps that one untyped unless it has the same type.
    # @rbs checked: Array[String]
    # @rbs declared: Declarations
    #: (Array[String], Declarations) -> Array[Facts::Reference]
    def unknown_references(checked, declared)
      # A Rake file names the classes of Rake, which the boot does not load.
      sources = checked.select { Project.ruby?(_1) }.sort.map { Inputs.text(File.join(@root, _1)) }
      outlines = sources.flat_map { Outline.of(_1, hooks: HOOKS) }
      outlined = outlines.map(&:name).uniq
      defined = Set.new(outlined)
      known = ->(name) { defined.include?(name) || declared.declared?(name) } #: ^(String) -> bool
      written = sources.flat_map { Outline.references(_1) }.uniq.filter_map do |reference|
        next if known.call(Signatures.resolve(reference, known).delete_prefix("::"))

        Facts::Reference.new(path: reference.path, nesting: reference.nesting)
      end
      none = [] #: Array[String]
      # A mailer's action called on the class returns the delivery, which
      # no checked code names. Without a declaration Signatures writes the
      # action untyped, so the booted app is asked for the delivery and the
      # message it hands calls to, as for the classes a model names.
      mailer = outlines.any? { _1.superclass&.path&.delete_prefix("::") == Signatures::MAILER_BASE }
      library = mailer ? Signatures::LIBRARY_CLASSES + Signatures::MAILER_CLASSES : Signatures::LIBRARY_CLASSES
      named = library.reject { declared.declared?(_1) }.map { Facts::Reference.new(path: _1, nesting: none) }
      # A parameter that is handed a value of a request may hold a file.
      named << Facts::Reference.new(path: "::#{RequestValues::UPLOAD}", nesting: none) if !declared.declared?(RequestValues::UPLOAD) && sources.any? { !RequestValues.of(_1).empty? }
      # A block that a loader runs with a class it loads names the class in a
      # string, and only the booted app knows whether that is its name. An
      # initializer, which is not checked, holds most of them.
      loaded = (sources + other_texts(checked).values).flat_map { LoadedBlocks.paths(_1) }.uniq.reject { declared.declared?(_1) || defined.include?(_1) }.map { Facts::Reference.new(path: "::#{_1}", nesting: none) }
      # The block of a load hook runs on a class that only the booted app
      # knows, and the code in it is read on that class (Reflect.hooked).
      hooked = sources.flat_map { |text| text.scan(/\bActiveSupport\.on_load\W+(\w+)/).flatten }.uniq.map { Facts::Reference.new(path: "::#{Implements::ON_LOAD}#{_1}>", nesting: none) }
      # A collection may declare both classes without the calls that
      # the delivery delegates. Read both method tables even then.
      own = declared.names.select { declared.own?(_1) }
      own |= [Signatures::DELIVERY, Signatures::MESSAGE].select { declared.declared?(_1) } if mailer
      opened = (outlined.reject { declared.declared?(_1) } | own).map { Facts::Reference.new(path: "::#{_1}", nesting: none) }
      members = @contracts.flat_map(&:typed)
      # A member made for each value of the app names its owner with a key,
      # such as a model of the app, which the app's own code already names.
      # A guard and a name a library answers name their owner and the
      # classes their type names.
      guards = @contracts.flat_map(&:guards)
      # A forwarded method needs a skeleton only where the checked code
      # names its owner. Loading a test class just for that method also
      # mixes the testing modules into an otherwise ordinary controller.
      answered = @contracts.flat_map(&:answered).reject { _1.reads || _1.forwards_to || _1.on_include }
      owners = members.map { _1.owner.delete_suffix(Signatures::SINGLETON) } | guards.map(&:owner) | guards.flat_map { _1.type.scan(Contracts::NAMED).flatten } |
               answered.map(&:owner) | answered.flat_map { _1.type.scan(Contracts::NAMED).flatten }
      typed = (Contracts.names(members) | owners).reject { declared.declared?(_1) || _1.include?("%{") }.map { Facts::Reference.new(path: "::#{_1}", nesting: none) }
      # The class of an example group's class is RSpec's, which the checked
      # code never names (Specs).
      grouped = sources.any? { |text| Specs::GROUPS.any? { text.include?(_1) } && Outline.of(text, path: "spec").any? { _1.name.start_with?("#{Specs::NAMESPACE}::") } }
      groups = grouped && !declared.declared?(Specs::EXAMPLE_GROUP) ? [Facts::Reference.new(path: "::#{Specs::EXAMPLE_GROUP}", nesting: none)] : [] #: Array[Facts::Reference]
      (written + named + opened + typed + groups + loaded + hooked).uniq.sort_by { [_1.path, _1.nesting] }
    end

    # Resolving an integration test class can load action_controller/test_case,
    # which installs test methods on real controllers. Leave names written
    # only in tests until after reading the application's controllers.
    # ActiveJob::TestHelper likewise extends the base job with a test adapter.
    #: (Array[String], Array[Facts::Reference]) -> Array[String]
    def test_references(checked, referenced)
      names = referenced.map { _1.path.delete_prefix("::") }.uniq.grep(%r{
        \A(?:
          ActionDispatch::(?:Integration(?:Test)?|SystemTestCase|TestProcess|TestRequest)
          |Action(?:View|Controller|Mailer)::TestCase
          |ActionMailer::TestHelper
          |ActiveJob::(?:TestCase|TestHelper)
        )(?:::|\z)
      }x)
      return [] if names.empty?

      tests, app = checked.select { Project.ruby?(_1) }.partition { _1.start_with?("test/", "spec/") }
      written = lambda do |files|
        files.flat_map do |path|
          text = Inputs.text(File.join(@root, path))
          next [] unless text.match?(/Action(?:Dispatch|View|Controller|Mailer)|ActiveJob/)

          Outline.references(text).map { _1.path.delete_prefix("::") }
        end
      end #: ^(Array[String]) -> Array[String]
      (names & written.call(tests)) - written.call(app)
    end

    # The calls whose block Rails runs once the framework it names loads,
    # or before each request in development and once at boot otherwise.
    # An app defines a class there, such as one that extends Action Text,
    # so the class is there whenever the code that uses it runs.
    HOOKS = %w[
      ActiveSupport.on_load
      Rails.application.config.to_prepare Rails.application.reloader.to_prepare Rails.configuration.to_prepare
      Rails.application.config.after_initialize Rails.configuration.after_initialize
    ].freeze #: Array[String]

    # The classes and modules of the checked files, paths from the root,
    # that the app's autoloaders do not load, such as its tests: Reflect
    # never sees them. They are read from the files as they are now, on
    # every run, and the facts do not keep them, so they cannot go stale.
    # In a loaded file the text supplies private constants and the
    # spelling of a mixin Ruby knows only as an anonymous module.
    # @rbs facts: Facts
    # @rbs checked: Array[String]
    # @rbs group_reasons: Hash[String, String]
    #: (Facts, Array[String], ?group_reasons: Hash[String, String]) -> Array[Outline::Namespace]
    def outlines(facts, checked, group_reasons: {})
      tags = [] #: Array[String]
      matchers = facts.reads_tests? && Contracts.unforwarded(@contracts, (facts.test_libraries || []).flat_map(&:group_bodies), Specs::DECLARATION).nil?
      # The autoloaders can load a host outside the checker's paths.
      checking = checked.to_set
      included = {} #: Hash[String, Array[Specs::Included]]
      homes = {} #: Hash[String, String]
      types = {} #: Hash[String, String]
      derived = false
      inferring = Set.new #: Set[String]
      groups = {} #: Hash[String, [String, Specs::Group]]
      others = [] #: Array[Symbol]
      empty = [] #: Array[String]
      extra = facts.route_extensions.empty? ? empty : facts.inputs.files.keys.select { _1.end_with?(".rb") && facts.inputs.autoloaded?(_1) } - facts.unloaded
      mixed = [] #: Array[[String, String, Outline::Reference]]
      prepended = [] #: Array[String]
      found = (checked | extra).sort.flat_map do |path|
        text = Inputs.text(File.join(@root, path))
        prepended.concat(Outline.prepended(text))
        tags.concat(Outline.tags(text)) if checking.include?(path)
        if checking.include?(path) && text.include?("configure")
          program = Trees.of(text).value
          included[path] = Specs.included(program)
          others.concat(Specs.other_frameworks(program))
          others << :mock_with if text.include?("mock_with") && Specs.mock_choice(program) == :unknown
          inferring << path if Specs.inference?(program)
        end
        derived ||= checking.include?(path) && text.include?("define_derived_metadata")
        if !facts.inputs.autoloaded?(path) || facts.unloaded.include?(path)
          if checking.include?(path) && (path.start_with?("spec/") || text.include?("type"))
            parsed = Trees.of(text)
            if parsed.success?
              Specs.groups(parsed.value, path).each do |group|
                types[group.name] = group.type if group.type
                groups[group.name] = [path, group] if path.start_with?("spec/")
              end
            end
          end
          mixed.concat(Outline.mixed_at_top(text))
          Outline.of(text, matchers: matchers && path.start_with?("spec/"), hooks: RakeFiles.file?(path) ? HOOKS + RakeFiles::IN_PLACE : HOOKS, path: path, concerns: plain?).each do |outline|
            homes[outline.name] = path if outline.name.start_with?("#{Specs::NAMESPACE}::")
          end
        elsif (checking.include?(path) && text.include?("private_constant")) || (!facts.route_extensions.empty? && text.include?(Outline::ROUTES))
          Outline.of(text, hooks: HOOKS).filter_map do |found|
            next unless facts.namespace(found.name)

            routes = found.extends.select { _1.path == Outline::ROUTES && facts.route_extensions.include?(found.name) }
            private_names = checking.include?(path) ? found.private_constants : empty
            next if private_names.empty? && routes.empty?

            found.with(superclass: nil, includes: [], extends: routes, private_constants: private_names, constants: [], defined_methods: [], record: nil)
          end
        else
          []
        end
      end
      # Derived metadata can change a group's type after its call is
      # written, so a module chosen by type is read only where none is.
      loads = homes.empty? ? nil : spec_loads
      rails = groups.empty? || !loads ? {} : spec_mixins(facts, found, groups, types, inferring, derived, group_reasons, loads) #: Hash[String, Array[Specs::Included]]
      found = mixed_at_top(found, mixed) unless mixed.empty?
      found = with_concerns(found) if plain?
      # A module prepended to a class comes before its attribute writer,
      # and before the one an alias copies (Outline.prepended), in any file.
      unless prepended.empty?
        found = found.map do |space|
          kept = prepended.include?(Outline::ANY_CLASS) || prepended.include?(space.name.split("::").last.to_s) ? space.defined_methods.map { _1.attribute_writer ? _1.with(attribute_writer: false) : _1 } : space.defined_methods
          space.with(defined_methods: kept)
        end
      end
      # A test library's module joins every group where no file chose
      # another framework for it.
      tested = facts.test_modules.reject { others.include?(Specs::FRAMEWORKS.fetch(_1, :none)) }.map { Specs::Included.new(path: _1, type: nil) }
      if loads
        # What a file's configuration includes is in the groups whose own
        # file loads it.
        mixins = homes.values.uniq.to_h do |path|
          near = rails.fetch(path, []) + loads.files(path).sort.flat_map { included.fetch(_1, []) }
          [path, [*tested, *(derived ? near.reject(&:type) : near)].uniq]
        end
        found = in_every_group(found, mixins, homes, types)
      end
      # A plain project boots no Rails, so no signature it reads declares the
      # tag builder, and reopening it would make the whole environment fail;
      # there a call on `tag` is the project's own method.
      # The contract that types an element declares the ones that no method
      # of the builder makes.
      declares = @contracts.any? { |contract| contract.answered.any? { _1.expands == "custom_tags" } } && facts.outside&.any? { _1.namespace.name == TAG_BUILDER }
      tags = tags.uniq.reject { declares || any_object_answers?(facts, _1) }
      found = with_library_delegators(facts, checked, found) if facts.library_delegators&.any?
      tags.empty? || facts.read_from == "text" ? found : [*found, tag_builder(tags.sort)]
    end

    # Adds instance methods made by verified library delegation macros
    # (DelegationMacros) to their owner outlines so results and RBS see them.
    # @rbs facts: Facts
    # @rbs checked: Array[String]
    # @rbs found: Array[Outline::Namespace]
    #: (Facts, Array[String], Array[Outline::Namespace]) -> Array[Outline::Namespace]
    def with_library_delegators(facts, checked, found)
      names = facts.library_delegators or return found
      texts = checked.to_h { |path| [path, Inputs.text(File.join(@root, path))] }
      by_owner = DelegationMacros.methods_by_owner(DelegationMacros.calls(texts, names))
      return found if by_owner.empty?

      found.map do |space|
        added = by_owner[space.name.delete_prefix("::")]
        next space if added.nil? || added.empty?

        have = space.defined_methods.reject(&:singleton).to_set(&:name)
        fresh = added.reject { have.include?(_1.name) }
        fresh.empty? ? space : space.with(defined_methods: space.defined_methods + fresh)
      end
    end

    # Whether every object of the app answers a public call of the name,
    # through Ruby's own Object or what a gem or the app adds to it. The tag
    # builder then never makes an element of the name: `tag.public_send` runs
    # Object's method, whose signature an element method would hide. Ruby's
    # own methods are the ones with no file, since a gem that sigfactory
    # itself loads may add others that the app does not have.
    # @rbs facts: Facts
    # @rbs name: String
    #: (Facts, String) -> bool
    def any_object_answers?(facts, name)
      if Object.public_method_defined?(name)
        source, = Object.public_instance_method(name).source_location
        return true if source.nil? || source.to_s.start_with?("<internal:")
      end
      owners = %w[Object Kernel]
      added = facts.patches.select { owners.include?(_1.name) }
      mixins = added.flat_map { _1.includes + _1.prepends }
      own = facts.namespaces.select { (owners + mixins).include?(_1.name) }
      (added.flat_map { _1.library_methods + _1.defined_methods } + own.flat_map(&:defined_methods)).any? do |method|
        method.name == name && !method.singleton && method.visibility == "public"
      end
    end

    RSPEC_OPTIONS = ".rspec" #: String

    # Which files and libraries the groups of each spec file run with.
    #: () -> SpecLoads
    def spec_loads
      options = File.join(@root, RSPEC_OPTIONS)
      paths = Dir.glob("{spec,test,lib}/**/*.rb", base: @root).sort
      SpecLoads.new(paths, options: File.file?(options) ? Inputs.text(options) : "") { Inputs.text(File.join(@root, _1)) }
    end

    # The modules a file mixes in at its top into a class another file
    # defines (Outline.mixed_at_top), added to that class's outline. A
    # class no outline defines is left as the facts hold it: the booted
    # app answers its ancestors itself, and a plain project would need a
    # declaration the text does not give.
    # @rbs found: Array[Outline::Namespace]
    # @rbs mixed: Array[[String, String, Outline::Reference]]
    #: (Array[Outline::Namespace], Array[[String, String, Outline::Reference]]) -> Array[Outline::Namespace]
    def mixed_at_top(found, mixed)
      by_target = mixed.group_by(&:first)
      seen = Set.new #: Set[String]
      found.map do |namespace|
        next namespace if seen.include?(namespace.name)

        rows = by_target.fetch(namespace.name, nil) or next namespace
        seen << namespace.name
        includes = rows.select { _2 == "include" }.map(&:last)
        extends = rows.select { _2 == "extend" }.map(&:last)
        namespace.with(includes: namespace.includes | includes, extends: namespace.extends | extends)
      end
    end

    # Nested groups inherit their parent's modules. Only an outer group
    # with no type can take a type from its folder.
    # @rbs facts: Facts
    # @rbs found: Array[Outline::Namespace]
    # @rbs groups: Hash[String, [String, Specs::Group]]
    # @rbs types: Hash[String, String]
    # @rbs inferring: Set[String] -- the files that turn the folder rule on
    # @rbs derived: bool
    # @rbs reasons: Hash[String, String]
    # @rbs loads: SpecLoads
    #: (Facts, Array[Outline::Namespace], Hash[String, [String, Specs::Group]], Hash[String, String], Set[String], bool, Hash[String, String], SpecLoads) -> Hash[String, Array[Specs::Included]]
    def spec_mixins(facts, found, groups, types, inferring, derived, reasons, loads)
      rules = @contracts.select { !_1.spec_groups.empty? }
      all = facts.test_libraries || []
      bodies = all.flat_map(&:group_bodies)
      # The libraries whose require the file reaches: what another spec
      # file requires is not there when this one runs alone.
      near = groups.values.map(&:first).uniq.to_h do |path|
        features = loads.features(path)
        [path, all.select { features.include?(_1.feature) }]
      end
      answers = Contracts.standing(rules, bodies)
      rule = answers.find(&:stands?)&.contract
      missing = answers.first&.broken&.first
      outer = found.select { _1.superclass&.path == "::#{Specs::EXAMPLE_GROUP}" }.to_set(&:name)
      groups.each do |name, pair|
        path, group = pair
        next if !outer.include?(name) && group.infer

        libraries = near.fetch(path)
        modules = libraries.flat_map(&:group_modules)
        inference = loads.files(path).intersect?(inferring)

        type = group.type
        if !derived && rule && inference && group.infer && outer.include?(name)
          folder = path.split("/")[1]
          type = rule.spec_folders[folder] if folder
          types[name] = type if type
        end
        reason = if derived
                   "derived metadata can change the group type"
                 elsif !rule
                   missing && !bodies.empty? ? "#{missing.method_name} #{missing.here}" : "no helper loaded a checked Rails spec configuration"
                 elsif modules.empty?
                   "the file loads no helper that requires the library of the Rails spec groups"
                 elsif !type
                   group.infer ? "no literal type or enabled folder rule gives the group a type" : "the group type is not a literal symbol"
                 elsif !((mod = rule.spec_groups[type]) && modules.include?(mod)) && libraries.none? { |library| library.includes.any? { _1.type == type } }
                   "no checked module for the spec type #{type}"
                 end
        reasons["#{path}:#{group.line}"] = reason if reason
      end
      return {} unless rule

      near.transform_values { |libraries| registered(rule, libraries, derived) }
    end

    # The modules the libraries put into groups, by the type of the group.
    # @rbs rule: Contracts::Contract
    # @rbs libraries: Array[Facts::TestLibrary]
    # @rbs derived: bool
    #: (Contracts::Contract, Array[Facts::TestLibrary], bool) -> Array[Specs::Included]
    def registered(rule, libraries, derived)
      modules = libraries.flat_map(&:group_modules)
      # A derived type can change the conditional modules, but the
      # library includes its matchers even in a group with no type.
      shared = rule.spec_shared.filter_map { |mod| Specs::Included.new(path: mod, type: nil) if modules.include?(mod) }
      return shared | libraries.flat_map(&:includes).select { _1.type.nil? } if derived

      # A group module that is a concern brings the concerns it depends on,
      # which a class includes ahead of it, where the rule's reading of
      # Active Support's include stands with the rest of it.
      dependencies = libraries.map(&:group_dependencies).reduce({}, :merge) #: Hash[String, Array[String]]
      groups = shared + rule.spec_groups.flat_map do |type, mod|
        next [] unless modules.include?(mod)

        [*dependencies.fetch(mod, []), mod].map { Specs::Included.new(path: _1, type: type) }
      end
      joined = libraries.flat_map(&:includes).flat_map do |mixin|
        [*dependencies.fetch(mixin.path, []), mixin.path].map { Specs::Included.new(path: _1, type: mixin.type) }
      end
      groups | joined
    end

    # The outlines with the modules that `config.include` mixes into
    # example groups: a module for every group added to each group that
    # RSpec makes a subclass of its own ExampleGroup, and one chosen by
    # type to each group whose call gives that type (types, by the name of
    # its class). The groups in them inherit them, as their classes are
    # subclasses.
    # @rbs found: Array[Outline::Namespace]
    # @rbs mixins: Hash[String, Array[Specs::Included]] -- by the file of the groups
    # @rbs homes: Hash[String, String] -- the file of each group
    # @rbs types: Hash[String, String]
    #: (Array[Outline::Namespace], Hash[String, Array[Specs::Included]], Hash[String, String], Hash[String, String]) -> Array[Outline::Namespace]
    def in_every_group(found, mixins, homes, types)
      top = "::#{Specs::EXAMPLE_GROUP}"
      found.map do |outline|
        path = homes.fetch(outline.name, nil) or next outline
        type = types[outline.name]
        mixed = mixins.fetch(path).select { |mixin| mixin.type.nil? ? outline.superclass&.path == top : mixin.type == type }
        next outline if mixed.empty?

        outline.with(includes: [*outline.includes, *mixed.map { Outline::Reference.new(path: _1.path, nesting: []) }])
      end
    end

    # The instance methods the app's texts define that a test may answer ahead
    # of the route helpers, which Rails gives it in method_missing: each that
    # may have the name of a helper or of method_missing itself, with its
    # place, keyed as Signatures.ahead_key does. Which test has the owner
    # above it is the writer's to say. A definition that says neither its
    # owner nor its name counts for none: that no code hides one is taken
    # for granted.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Hash[String, String]
    def ahead_of_routes(texts, facts)
      routes = [*facts.route_helpers, *Signatures::POLYMORPHIC_ROUTES, "main_app", Signatures::MISSING]
      found = {} #: Hash[String, String]
      Redefined.definitions(texts).each do |definition|
        owners = definition.owners
        next if (definition.settled && definition.singleton) || (owners.nil? && definition.names.nil?)

        names = definition.names&.select { |name| routes.any? { name.is_a?(Regexp) ? name.match?(_1) : name == _1 } } || [//]
        (owners || ["*"]).product(names).each { |owner, name| found[Signatures.ahead_key(owner.delete_prefix("::"), name)] ||= "#{definition.path}:#{definition.line}" }
      end
      found
    end

    # What the texts do to a controller test's route helpers
    # (ControllerTests), with the first place of each.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Hash[String, String]
    def controller_tests(texts, facts)
      moved = ControllerTests.moved(texts)
      found = ControllerTests.spelled(texts, facts.route_helpers, facts.route_overrides).transform_keys { "#{ControllerTests::SPELLED}#{_1}" }
      found = ControllerTests.loose_defs(texts, facts.route_helpers).transform_keys { "#{ControllerTests::SPELLED}#{_1}" }.merge(found)
      found = found.merge(ControllerTests::MOVED => moved) if moved
      written = Redefined.definitions(texts).select { |each| each.def && facts.route_helpers.any? { |route| each.names&.include?(route) } }
      return found if written.empty?

      named = ControllerTests.named(texts, written.flat_map { _1.owners || [] }.map { |owner| owner.split("::").last.to_s }.uniq).transform_keys { "#{ControllerTests::NAMED}#{_1}" }
      ControllerTests.keys(Raises.lines(texts)).merge(named, found)
    end

    # The instance variables that a contract's reader reads and a checked
    # file writes, and the library's public writers of them that a checked
    # file calls, or its calls that group a relation, each with the first
    # such file, from the root. Read on
    # every run, as the outlines are. A write counts unless Receivers shows
    # that it lands on no object of any reader of its variable, from the
    # booted app and the checked files: the builder of the shipped
    # contracts holds the library's own writes to the same rule. A method
    # that a library made for a value of the app names its variable with
    # that value, which the facts' expansions give. The app's files that the
    # check leaves out run in the same process, so an initializer, a Rake
    # task, or a template writes and calls as a checked file does. What
    # gives a typed method another body on one object, or after the boot,
    # is here too, keyed by the method (replaced_readers).
    #
    # A check asks twice, for the signatures and for the guards, so the last
    # answer is kept while the contracts, the facts, and the texts are the
    # same. The other files are read once for a workspace.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs declared: Declarations?
    #: (Array[String], Facts, ?Declarations?) -> Hash[String, String]
    def written_variables(checked, facts, declared = nil)
      texts = checked.sort.to_h { [_1, Inputs.text(File.join(@root, _1))] }
      kept = @written_variables
      return kept[2] if kept && kept[0].equal?(facts) && kept[1] == texts

      @shared_late.clear
      # These settle the types that sigfactory ships, also where a round asks.
      found = Redefined.from_bodies(on: false) { knowing(checked, facts, declared) { variables_written(by_own_names(texts), facts, declared) } }
      @written_variables = [facts, texts, found]
      found
    end

    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs declared: Declarations?
    #: (Hash[String, String], Facts, ?Declarations?) -> Hash[String, String]
    def variables_written(texts, facts, declared = nil)
      expanded = Contracts.expand(@contracts, facts.expansions)
      typed = expanded.flat_map(&:typed)
      readers = {} #: Hash[String, Array[String]]
      typed.each do |member|
        [member.reads || member.reaches, *member.variables].compact.each { |variable| (readers[variable] ||= []) << member.owner }
      end
      # A guard's reader keeps its value in a variable the same way.
      expanded.flat_map(&:guards).each { |guard| (kept = guard.kept) && (readers[kept] ||= []) << guard.owner }
      writers = (typed.flat_map(&:writers) + expanded.flat_map(&:answered).flat_map(&:overridden_by)).uniq
      # A call that groups a relation takes away what a contract says of a
      # read that a group changes.
      counted = typed.any? { _1.answered_by && Signatures::GROUPED_READS.include?(_1.name) }
      writers |= Signatures::GROUPING_CALLS if counted
      # A member that calls a method of Ruby's own is asked for that call
      # alone where it is not closed: a class of the app may have its own def
      # of the member's name, which the signatures list.
      closed = typed.select { _1.closed || _1.core.any? }
      return {} if typed.empty? && readers.empty? && writers.empty? && facts.models.empty? && facts.forms.nil? && facts.graphql.nil? && (facts.endpoints&.inputs || []).empty? && facts.views.all? { _1.helpers.empty? }

      others, compiled, uncompiled = other_code(texts.keys, facts)
      every = texts.merge(others, compiled)
      # A template with no compiled Ruby can redefine and mix in too.
      whole = every.merge(uncompiled_code(uncompiled))
      definitions = Redefined.definitions(whole)
      boot = ClosedWorld.boot(whole, hooks(facts), definitions)
      mixins = ClosedWorld.mixins_later(whole, ran: ran(facts), held: booted_names(facts), boot:)
      mixed = mixins&.to_set(&:last)
      # Each member's own modules decide which classes are aside from it,
      # so one member's modules take no class away from another's.
      found = {} #: Hash[String, String]
      rebound = ClosedWorld.rebound(whole)
      later = mixed ? (mixed | rebound).to_a.sort.join(" ") : ClosedWorld::ANY_MODULE
      found[ClosedWorld::MIXED] = later unless later.empty?
      holding = ViewHolders.found(facts, whole, mixed: mixins, rebound:, definitions:, ran: ran(facts), helped: helped_later(whole, facts))
      found[ViewHolders::KEY] = holding.join(" ") unless holding.empty?
      grouping = GroupedScopes.found(texts, facts.models, found) if counted
      found[GroupedScopes::KEY] = grouping if grouping
      facts.models.each do |model|
        next if model.enums.empty?

        callbacks = model.unsaved.callbacks.select { _1.chain == "initialize" }
        next if callbacks.empty?

        writers = callbacks.filter_map { plain_enum_initializer(_1, whole, model) }
        found[Signatures::PLAIN_INITIALIZERS + model.name] = writers.uniq.join(" ") if writers.size == callbacks.size
      end
      scopes = facts.models.to_h { [_1.name, Signatures.scope_names(_1)] }
      ProjectedScopes.found(whole, facts.models, scopes).each { |model, path| found[Signatures::PROJECTED + model] = path }
      targets = {} #: Hash[String, String]
      itself = own_writers(PendingAssociations.writers(facts.models), whole.values, facts)
      PendingAssociations.found(whole, facts.models, targets:, apart: itself).each { |member, path| found[Signatures::ASSOCIATION_WRITE + member] = path }
      targets.each { |member, path| found[Signatures::ASSOCIATION_TARGET + member] = path }
      PendingAssociations.emptied(whole, facts.models, apart: itself).each { |member, path| found[Signatures::ASSOCIATION_KEY + member] = path }
      KeptRecords.found(whole, facts.models).each { |member, path| found[Signatures::KEPT_RECORDS + member] = path }
      EarlierValues.found(whole, facts.models).each { |model, place| found[Signatures::EARLIER + model] = place }
      EarlierValues.chosen_list(whole)&.then { found[Signatures::CHOSEN] = _1 }
      ModelLists.found(whole, facts.models.map(&:name)).each { |model, place| found[Signatures::LISTED + model] = place }
      shared_current(facts, whole)&.then { found[Signatures::SHARED_CURRENT] = _1 }
      # Share only the source inventory for this pass. Which definitions
      # can answer still depends on each member's receiver and side.
      # A name that a text computes and does not spell counts for each type
      # but the ones that rest on the premise of a library's values.
      resting = resting_members(expanded)
      # A file that a load runs is code of the checked files too. All of it
      # runs after the boot, so a mixin anywhere in it is a late one.
      loaded = closed.empty? ? Set.new : Redefined.loaded(whole) #: Set[String]
      mixing = (loaded - texts.keys).sort.find { whole.fetch(_1).match?(ClosedWorld::MIXING) }
      # What the texts show of a module is in the definitions below, so one
      # that they show whole says nothing by being mixed in. The files that the
      # check leaves out are asked too: the boot ran an initializer, and what a
      # method there does later, no answer of the booted app holds.
      whole_modules = closed.empty? ? ->(*) { false } : modules_shown(whole, facts)
      late = [true, false].to_h { |in_sight| [in_sight, closed.empty? ? nil : ClosedWorld.late_mixins(whole, in_sight:, &whole_modules).first || mixing] } #: Hash[bool, String?]
      inventory = closed.empty? || late.values.all? ? [] : overriding(whole, definitions) #: Array[Redefined::Definition]
      # A prepend of a module that the texts do not show whole may give any
      # name, also where they show one of its last name.
      inventory = inventory.filter_map do |each|
        name = each.label[ClosedWorld::PREPENDED, 1] or next each
        next each.with(names: nil) unless whole_modules.call(name, each.path, each.offset)

        each unless each.names.nil?
      end
      # All that answered_ahead asks of a definition with no name.
      inventory = ClosedWorld.first_unnamed(inventory) { [_1.path, _1.owners, _1.singleton, _1.label.match?(ClosedWorld::UNSEEN_BODY)] }
      unread, inventory = inventory.partition { others.key?(_1.path) && !loaded.include?(_1.path) }
      # A load of a path that an initializer computes runs a file of the texts,
      # which are all here.
      unread = unread.reject { _1.label.start_with?("load of a computed path") }
      # A test may prepend a patch to a library's driver module. Use
      # the ancestry checks below only when the test cannot also mix
      # the driver into a class that the contract relies on.
      patches, inventory = inventory.partition do |each|
        owners = each.owners
        each.path.start_with?("test/", "spec/") && !loaded.include?(each.path) && each.label.match?(ClosedWorld::PREPENDED) &&
          mixed && owners && owners.none? { mixed.include?(_1.split("::").last.to_s) }
      end
      unread += patches
      elsewhere = unread.empty? ? ->(*) { false } : defined_elsewhere(whole, facts)
      near = {} #: Hash[Array[String], Array[Redefined::Definition]]
      shown = shown_classes(receivers(every.values, facts), texts, others, facts, declared) unless closed.empty? && readers.empty?
      alone = shown.nil? ? [] : plain_classes(shown, every.values) #: Array[String]
      lines = closed.empty? ? {} : ancestries(facts, texts, alone, shown ? derived_classes(shown, facts, every.values) : {}) #: Hash[String, Set[String]]
      plain = facts.namespaces.select { _1.kind == "class" }.map(&:name).reject { MAKERS.include?(_1) }.to_set #: Set[String]
      closed.each do |member|
        # A made object comes from its class's new, which a text may answer
        # on one class or object after the boot.
        made = member.makes.map { [Contracts.factory(_1), "new"] }
        reached = member.core.map { _1.split("#", 2) }
        reached += [[member.owner, member.name], *member.calls.map { _1.split("#", 2) }, *made] if member.closed
        owners = reached.map { _1.first.to_s }.uniq
        apart = aside(facts, lines, owners)
        in_sight = resting.include?(member.method_name)
        # A method of a class's own object is asked for apart, so a
        # `def self.day` of the app takes no type from the day of a time.
        reached.group_by { !_1.first.to_s.include?(Signatures::SINGLETON) }.each do |instance, pairs|
          names = pairs.map { _1.last.to_s }.uniq
          answered_ahead(whole, names, apart, near[owners] ||= inventory + unread.reject { elsewhere.call(_1, owners) }, late[in_sight], in_sight:, instance:, plain:).each { |name, place| found[Signatures.call_key(member, name)] ||= place }
        end
      end
      found.merge!(replaced_readers(typed, resting, whole, facts, definitions, boot, mixed, alone, expanded.flat_map(&:answered).select(&:where_typed))) unless typed.empty? && facts.forms.nil? && facts.graphql.nil? && !Signatures.rich_texts?(facts)
      changed_params(every, compiled, uncompiled, facts).each { |name, place| found[name] ||= place }
      changed_forms(every, uncompiled, facts, boot, mixed).each { |name, place| found[name] ||= place }
      found.merge!(ahead_of_routes(whole, facts), controller_tests(whole, facts))
      if facts.tested_view && @contracts.any? { !_1.tested_views.empty? } && (place = TestedViews.opened(texts.merge(others)))
        found[Signatures::TESTED_VIEW] = place
      end
      graphql_uses(every, uncompiled, facts, boot, mixed).each { |name, place| found[name] ||= place }
      ClosedWorld.defined_names(definitions, whole, typed.flat_map(&:kept_names).uniq).each { |name, place| found["def #{name}"] = place }
      # A member that a macro makes keeps the name of its own reader, which
      # each model of it has.
      made_by_models(facts, typed.reject(&:defined_by).flat_map(&:kept_names).uniq).each { |name, place| found["def #{name}"] ||= place }
      # What a record holds comes from its builder, or from data that a text
      # loads into an object of any class.
      if typed.any? { _1.kept_names.include?(RECORD_BUILDER) } && (place = filled_unnamed(every.merge(uncompiled)))
        found["def #{RECORD_BUILDER}"] ||= place
      end
      makers = typed.reject { _1.makes.empty? }
      sources = every.merge(uncompiled)
      if typed.any? { _1.kept_names.include?(BuilderKeys::HANDED) }
        path, text = sources.find { |_, source| BuilderKeys.other_builder(source) }
        found["def #{BuilderKeys::HANDED}"] = "#{path}:#{BuilderKeys.other_builder(text)}" if path && text
      end
      # A line of a class's body that hands a method on by its name made it
      # when the app booted, unless a text of the app has a `delegate` of
      # its own. A module's line may stand ahead of the library's method in
      # a class that nothing had made then, as the class of a view that
      # holds the app's helpers.
      booted = makers.any? && !ClosedWorld.own_delegate?(sources, definitions) ? facts.namespaces.select { _1.kind == "class" }.to_set(&:name) : Set.new #: Set[String]
      makers.each do |member|
        # The name of a closed member is answered_ahead's to read, which
        # knows what each call that spells it does.
        own = member.closed || COMMON_WORDS.include?(member.method_name) ? {} : { member.method_name => member.name } #: Hash[String, String]
        { **own, **member.makes.to_h { ["#{Contracts.factory(_1)}#new", _1] } }.each do |key, name|
          place = ClosedWorld.spelled(sources, name, held: booted)
          found[key] ||= place if place
        end
      end
      if typed.any? { _1.method_name == "ActiveSupport::TimeZone#local" }
        shadow = sources.sort.find { |_, text| ClosedWorld.shadows_namespace?(text, "ActiveSupport") }
        found["ActiveSupport::TimeZone#local"] ||= shadow.first if shadow
      end
      typed.each do |member|
        words = SPELLED[member.method_name] || next
        place = sources.sort.find { |_, text| text.match?(words) }&.first
        found[member.method_name] ||= place if place
      end
      if facts.check_tests
        typed.each do |member|
          next unless %w[Capybara::DSL#page RSpec::Matchers#expect].include?(member.method_name)

          place = Workspace.group_override(whole, definitions, member.name)
          found[member.method_name] ||= place if place
        end
      end
      # The writer checks ordinary Ruby ancestors on each receiver. A
      # nested example or shared context can install its own strategy
      # without a class definition or a method in the booted app.
      typed.select { _1.owner == "FactoryBot::Syntax::Methods" && _1.name.end_with?("_list") }.uniq(&:name).each do |member|
        found.merge!(Workspace.kept_factory_lists(whole, member.name))
        place = Workspace.factory_group_override(whole, definitions, member.name)
        found[member.method_name] ||= place if place
      end
      typed.select { CONFIGURATION_READERS.include?(_1.method_name) }.each do |member|
        place = sources.find { |_, text| Workspace.configures?(text) }&.first
        found[member.method_name] ||= place if place
      end
      typed.select { JAR_READERS.include?(_1.method_name) }.each do |member|
        place = JarWrites.place(sources)
        found[member.method_name] ||= place if place
      end
      written_keys(typed, whole.merge(uncompiled.reject { |path, _| path.end_with?(".erb") }), facts).each { |name, place| found[name] ||= place }
      handed_concerns(typed, facts).each { |name, place| found[name] ||= place }
      unrouted_params(typed, texts, facts, declared).each { |name, place| found[name] ||= place }
      viewed = typed.select { _1.type.include?("-> #{Templates::VIEWS}::") }
      # The place is one for all of these members: an app with many views has
      # a member for each, and the texts were read again for every one.
      unless viewed.empty?
        # A text that runs a load hook may hand its blocks another class.
        hooks = facts.load_hooks.group_by(&:name).transform_values { |hooked| hooked.map(&:base) }
        hooks.clear if boot.own.include?("on_load") || sources.each_value.any? { _1.include?("run_load_hooks") }
        place = ViewWrites.place(sources, ran: ran(facts), hosted: hosted_at_boot(whole, facts, definitions, mixed), hooks:)
        viewed.each { found[_1.method_name] ||= place } if place
      end
      # The module that the application's url_helpers gives has no name, so
      # no contract's own keys find a text that changes it.
      typed.select { _1.type.include?("::#{Signatures::APPLICATION_ROUTES}") }.each do |member|
        place = UrlHelperUses.place(sources)
        found[member.method_name] ||= place if place
      end
      assigned_by_name(typed, sources).each { |name, place| found[name] ||= place }
      hierarchy = shown unless readers.empty?
      parents = hierarchy ? library_parents(facts).merge(hierarchy.parents) : {} #: Hash[String, String?]
      # Two classes whose superclasses are all known share no object when
      # neither inherits from the other, a library's class like the app's.
      related = hierarchy&.with(parents:)
      apart = ->(reader, writer) { parents.key?(reader) && parents.key?(writer) && !related.nil? && !Receivers.related?(related, reader, writer) }
      # Whether a write on an object of owner can be read by a reader of name.
      lands = ->(name, owner) { owner.nil? || hierarchy.nil? || readers.fetch(name).any? { !apart.(_1, owner) && Receivers.shared?(hierarchy, _1, owner) } } #: ^(String, String?) -> bool
      # A writer that only objects answer is not the method a call on a
      # class runs: `Current.request = request` writes no controller.
      on_objects = typed.reject { _1.owner.include?(Signatures::SINGLETON) }.flat_map(&:writers) -
        typed.select { _1.owner.include?(Signatures::SINGLETON) }.flat_map(&:writers) - expanded.flat_map(&:answered).flat_map(&:overridden_by)
      classes = on_objects.empty? ? {} : own_writers(on_objects.uniq, every.values, facts) #: Hash[String, Set[String]]
      needing = needing_writers(on_objects.uniq, typed, [*every.values, *uncompiled.values], facts)
      mailboxes = Set.new #: Set[String]
      if facts.check_tests && texts.any? { |path, text| path.start_with?("spec/") && text.include?("process") } &&
          facts.test_libraries&.any? { |lib| lib.outside.any? { |item| item.namespace.name == "RSpec::Rails::MailboxExampleGroup" && item.namespace.defined_methods.any? { !_1.singleton && _1.name == "process" } } }
        declared_groups = outlines(facts, texts.keys)
        mailboxes = Workspace.mailboxes(declared_groups, whole, definitions)
      end
      found.merge!(written_by_templates(compiled, readers.keys, expanded, facts)) { |_, place, _| place } unless readers.empty?
      every.each do |path, text|
        written = compiled.key?(path) ? [] : Outline.writes_on(text, readers.keys, possible: true) #: Array[[String, String?]]
        written.each do |name, owner|
          next if found.key?(name)

          found[name] = path if lands.(name, owner)
        end
        # An object that allocate makes holds none of its variables, so a
        # reader gives nil there. A constant is each class of its name, or
        # any class where a text gives the name a value itself.
        Outline.allocated(text).each do |last|
          own = last && hierarchy && sources.none? { |_, one| one.match?(/\b#{last}\s*(?:\|\|)?=(?![=~>])|[:"']#{last}\b/) }
          owners = own && hierarchy ? hierarchy.parents.keys.select { _1 == last || _1.end_with?("::#{last}") } : [] #: Array[String?]
          owners = [nil] if owners.empty?
          readers.each_key do |name|
            found[name] ||= "#{path}, which makes an object with allocate, where no variable is set" if owners.any? { lands.(name, _1) }
          end
        end
        # In a test file, a call with no receiver outside every class body
        # runs on the test, so it does not reach a library writer of a
        # record. This stands for a file that the check leaves out.
        bare = !(others.key?(path) && %w[spec test].include?(path.split("/").first))
        Outline.calls(text, writers - on_objects, bare_outside: bare).each { found[_1] ||= path }
        mailbox = Workspace.mailbox_calls(path, text, mailboxes)
        Outline.calls(text, on_objects.uniq, bare_outside: bare, classes:, needing:, mailbox:).each { found[_1] ||= path }
      end
      uncompiled.each { |path, text| Outline.template_calls(text, writers + readers.keys).each { found[_1] ||= path } }
      found
    end

    # The method that builds a record from data (contract record_states).
    RECORD_BUILDER = "init_with" #: String

    # The first place of the texts that may fill an object's variables with no
    # text to name them (Loaders.unnamed).
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def filled_unnamed(texts)
      spelled = texts.select { |_, text| text.match?(Loaders::MENTION) }
      return if spelled.empty?

      owned = texts.each_value.map { Loaders.owned(Trees.of(_1).value) }.reduce(Set.new, :|) #: Set[String?]
      spelled.sort.each do |path, text|
        line = Loaders.unnamed(Trees.of(text).value, owned)
        return "#{path}:#{line}" if line
      end
      nil
    end

    # The variables of a view that code may write through the values a view
    # is given, each with the place. Action View writes one for each of its
    # assigns, by the name without the @: `view.assign("tag_builder" => x)`,
    # `render(inline: "", assigns: { tag_builder: x })`, and a view_assigns
    # of a controller, which also gives each variable of the controller. So
    # the name counts wherever a text spells it, and a write of the variable
    # counts on an object of any class. A helper that a statement hands to
    # the controller, such as `flash`, reads a variable of that controller,
    # and of the view only the one that holds it.
    # @rbs typed: Array[Contracts::Member]
    # @rbs sources: Hash[String, String]
    #: (Array[Contracts::Member], Hash[String, String]) -> Hash[String, String]
    def assigned_by_name(typed, sources)
      found = {} #: Hash[String, String]
      typed.select { _1.owner.start_with?("ActionView::") }.each do |member|
        read = [member.reads || member.reaches, *member.variables].compact.to_h { [_1, _1] }
        read = { member.method_name => "@_controller" } if member.statement
        read.each do |key, variable|
          place = ClosedWorld.spelled(sources, variable.delete_prefix("@")) || sources.find { |_, text| text.match?(/#{Regexp.escape(variable)}\b/) }&.first
          found[key] ||= place if place
        end
      end
      found
    end

    # The names that a record of the app answers with a method Rails made for
    # it, as `tap` in a model with `has_one :tap`, each with what made it: no
    # text has a def of such a name.
    # @rbs facts: Facts
    # @rbs names: Array[String]
    #: (Facts, Array[String]) -> Hash[String, String]
    def made_by_models(facts, names)
      return {} if names.empty?

      facts.models.each_with_object({}) do |model, found| #$ Hash[String, String]
        columns = (model.attributes + model.virtual_attributes).map(&:name) + model.aliases.keys
        { "column" => columns, "association" => model.associations.map(&:name), "store" => model.accessors, "macro" => model.generated_methods.reject(&:singleton).map(&:name) }.each do |kind, made|
          (names & made).each { found[_1] ||= "a #{kind} of #{model.name}" }
        end
      end
    end

    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Array[Redefined::Definition]) -> bool
    def fresh_modules?(texts, definitions)
      # A fresh module cannot supply an overriding method. Keep the barrier if
      # the app can name a different Module or replace the constructor.
      texts.values.any? { _1.include?("Module.new") } &&
        texts.values.none? { _1.match?(/\bModule\b(?!\.new\b)|\bclass\s+(?:::)?Class\b|\bconst_set\b/) } &&
        definitions.none? do |change|
          change.names ? %w[new extend extend_object extended].any? { ClosedWorld.gives?(change, _1) } : change.label != Redefined::EXTENDED
        end
    end

    # An extension with a fresh empty module cannot hide a method of
    # the library. A chained call shares its receiver's starting offset.
    # Only discard an extension when the whole chain at that offset is
    # accounted for by fresh empty modules.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Array[Redefined::Definition]) -> Array[Redefined::Definition]
    def overriding(texts, definitions)
      return definitions unless fresh_modules?(texts, definitions)

      definitions.reject do |change|
        next false unless change.label == Redefined::EXTENDED

        Trees.of(texts.fetch(change.path)).value.statements.body.any? do |node|
          next false unless node.location.start_offset == change.offset && EndpointParams.empty_extension?(node)

          Trees.nodes(node).none? do |part|
            next false unless part.is_a?(Prism::CallNode) && part.location.start_offset == change.offset

            Redefined.sent(part).first == :extend && !EndpointParams.empty_extension?(part)
          end
        end
      end
    end

    # The params of Grape routes that the app's texts may write outside the
    # code an endpoint runs, each under Signatures::ENDPOINT_PARAMS, with
    # the first place. Any file of the app counts, wherever it lies: a
    # service in a folder of its own or a Rake file is handed an endpoint as
    # one in app/ is. In a controller, a template, and a test, a params with
    # no receiver is another object's.
    # @rbs texts: Hash[String, String]
    # @rbs compiled: Hash[String, String]
    # @rbs uncompiled: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Hash[String, String], Hash[String, String], Facts) -> Hash[String, String]
    def changed_params(texts, compiled, uncompiled, facts)
      endpoints = facts.endpoints
      return {} if endpoints.nil? || endpoints.inputs.empty?

      fresh = fresh_modules?(texts, Redefined.definitions(texts))
      readings = texts.sort.to_h.transform_values { EndpointParams.new(_1) }
      defining = readings.each_value.flat_map(&:readers).to_set
      known = readings.each_value.flat_map(&:modules).to_set
      readers = ->(name) { defining.include?(name) || !known.include?(name) }
      found = {} #: Hash[String, String]
      readings.each do |path, reading|
        test = path.match?(%r{(?:\A|/)(?:test|spec)/})
        bare = !test && !compiled.key?(path) && !path.match?(%r{(?:\A|/)app/controllers/}) && !endpoints.files.include?(path)
        reading.writes_on_others(bare:, test:, fresh:, readers:).each { |key, line| found["#{Signatures::ENDPOINT_PARAMS} #{key}"] ||= "#{path}:#{line}" }
      end
      if endpoints.inputs.any?(&:declared)
        changed = Redefined.definitions(texts).find { ClosedWorld.gives?(_1, "declared") }
        found["Grape::Endpoint#declared"] = "#{changed.path}:#{changed.line}" if changed
      end
      hidden = uncompiled.find { |_, text| text.match?(/[\w)\]]&?\.params\b/) }&.first
      found["#{Signatures::ENDPOINT_PARAMS} #{EndpointParams::ANY}"] ||= hidden if hidden
      found
    end

    # The attributes of form classes that code run after the boot may
    # declare again, or whose set of values it may write (FormWrites), as
    # Signatures.late_key names a reader that has another body.
    # @rbs texts: Hash[String, String]
    # @rbs uncompiled: Hash[String, String]
    # @rbs facts: Facts
    # @rbs boot: ClosedWorld::Boot
    # @rbs mixed: Set[String]?
    #: (Hash[String, String], Hash[String, String], Facts, ClosedWorld::Boot, Set[String]?) -> Hash[String, String]
    def changed_forms(texts, uncompiled, facts, boot, mixed)
      forms = facts.forms or return {}
      booted = ran(facts)
      held = booted_names(facts)
      last = ->(name) { name.split("::").last.to_s }
      family = forms.flat_map { [_1.name, *_1.ancestors, *_1.below] }.to_set(&last)
      known = FormWrites::Known.new(ran: booted, boot:, mixed:, family:, held:, declaring: Set.new)
      found = Conversions.strange(texts).transform_keys { |name| "#{Signatures::FORM_READER} #{name}" }
      changed = FormWrites.of(texts, known)
      hidden = uncompiled.find { |_, text| FormWrites.names?(text) }&.first
      changed[nil] ||= hidden if hidden
      forms.each do |form|
        changed.each { |name, place| found[Signatures.late_key(form.name, name || //)] ||= place }
      end
      found
    end

    # What the app's code may hand to a GraphQL resolver or an input object
    # beside what graphql-ruby does (GraphqlUses), keyed by the kind.
    # @rbs texts: Hash[String, String]
    # @rbs uncompiled: Hash[String, String]
    # @rbs facts: Facts
    # @rbs boot: ClosedWorld::Boot
    # @rbs mixed: Set[String]?
    #: (Hash[String, String], Hash[String, String], Facts, ClosedWorld::Boot, Set[String]?) -> Hash[String, String]
    def graphql_uses(texts, uncompiled, facts, boot, mixed)
      graphql = facts.graphql or return {}
      last = ->(names) { names.to_set { |name| name.split("::").last.to_s } }
      writes = FormWrites::Known.new(ran: ran(facts), boot:, mixed:, family: last.(graphql.family), held: booted_names(facts), declaring: last.(graphql.declaring))
      found = GraphqlUses.of(texts, GraphqlUses::Known.new(writes:, schemas: last.(graphql.schemas), inputs: last.(graphql.readers.map(&:owner))))
      hidden = uncompiled.find { |_, text| GraphqlUses.names?(text) }&.first
      found[GraphqlUses::ANY] ||= hidden if hidden
      found.transform_keys { |key| "#{Signatures::GRAPHQL} #{key}" }
    end

    # The app's files that the check leaves out (other_texts): the Ruby
    # ones, the templates whose handler gave the facts their Ruby, as that
    # Ruby, and the other templates as they are.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> [Hash[String, String], Hash[String, String], Hash[String, String]]
    def other_code(checked, facts)
      code = facts.templates.to_h { [_1.path, _1.code] }
      others = {} #: Hash[String, String]
      compiled = {} #: Hash[String, String]
      uncompiled = {} #: Hash[String, String]
      other_texts(checked).each do |path, text|
        if (ruby = code[path]) then compiled[path] = ruby
        elsif %w[.erb .haml .slim].include?(File.extname(path)) then uncompiled[path] = text
        else others[path] = text
        end
      end
      [others, compiled, uncompiled]
    end

    # The controllers whose params may hold another value than the String of
    # the path, with the place that may write it (RequestWrites).
    # @rbs typed: Array[Contracts::Member]
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Array[Contracts::Member], Hash[String, String], Facts) -> Hash[String, String]
    def written_keys(typed, texts, facts)
      rows = facts.expansions&.fetch("route_parameters", nil) || []
      keys = rows.to_h { ["#{_1["controller"]}#params", _1["names"].to_s.scan(/"([^"]+)"/).flatten] }
      keys = keys.slice(*typed.map(&:method_name))
      return {} if keys.empty?

      columns = facts.models.flat_map { _1.attributes }.group_by(&:name)
      strings = columns.select { |_, same| same.all? { _1.reads == "::String" } }.keys.to_h do |column|
        [column, facts.models.select { |model| model.attributes.any? { _1.name == column } }.to_set { _1.name.delete_prefix("::") }]
      end #: Hash[String, Set[String]]
      made = [%w[accessor fixture_sets], %w[strategy factory_saved], %w[strategy factory_called_back]].flat_map do |call, filled|
        (facts.expansions&.fetch(filled, nil) || []).flat_map { |row| row["names"].to_s.scan(/"([^"]+)"/).flatten.map { [[row[call].to_s, _1], row["model"].to_s.delete_prefix("::")] } }
      end #: Array[[[String, String], String]]
      places = RequestWrites.places(texts, keys.values.flatten.to_set, strings, makers: made.to_h, listed: facts.models.any? { _1.primary_key.is_a?(Array) })
      library = RequestWrites.beside(facts.library_writes || { RequestWrites::ANY => "a library that the booted app does not show" }, texts)
      keys.filter_map { |name, own| (library[RequestWrites::ANY] || own.filter_map { places[_1] || library[_1] }.first)&.then { [name, _1] } }.to_h
    end

    # The controllers whose params hold a key of the route by the actions that
    # a callback runs for, where the app's code may run the callback's method
    # for another action too: it names the action itself, or it calls a method
    # of a controller by a name that no text spells, on the controller or on
    # any object that may be one. The facts read the calls on self alone.
    # @rbs typed: Array[Contracts::Member]
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs declared: Declarations?
    #: (Array[Contracts::Member], Hash[String, String], Facts, Declarations?) -> Hash[String, String]
    def unrouted_params(typed, texts, facts, declared)
      rows = facts.expansions&.fetch("route_parameters", nil) || []
      names = rows.map { "#{_1["controller"]}#params" } & typed.map(&:method_name)
      return {} if names.empty? || declared.nil?

      place = renames_action(texts.keys)
      return names.to_h { [_1, place] } if place

      writer = Signatures::Writer.new(facts, declared, outlines(facts, texts.keys), @contracts)
      reader = void_reader(texts, writer, facts, {})
      related = meeting(writer)
      reading = texts.each_value.flat_map { VoidResults.defs_with(_1, "params") }.to_set
      names.filter_map do |name|
        at = reader.computed_call("::#{name.delete_prefix("::").delete_suffix("#params")}", reading, related) { |path, text, node| GivenNames.names_in(path, text)[node.location.start_offset] }
        [name, at] if at
      end.to_h
    end

    # The concerns whose params hold a key of the route on every controller,
    # and that a text of the app may give an object which no route reached:
    # a page that extends its view, a controller that only a test makes, or a
    # test that includes the concern itself. Tests and pages are no input of
    # the facts, so every text is asked on each run.
    # @rbs typed: Array[Contracts::Member]
    # @rbs facts: Facts
    #: (Array[Contracts::Member], Facts) -> Hash[String, String]
    def handed_concerns(typed, facts)
      named, settled = known_classes(facts)
      names = (facts.expansions&.fetch("route_parameters", nil) || []).map { _1["controller"].to_s.delete_prefix("::") }
      names = names.select { |name| named[name]&.kind != "class" && typed.any? { _1.method_name.delete_prefix("::") == "#{name}#params" } }
      return {} if names.empty?

      texts = other_texts([])
      names.filter_map do |name|
        word = /\b#{Regexp.escape(name.split("::").last.to_s)}\b/
        holds = ->(path) { (above = ancestors_of(path.delete_prefix("::"), named, settled, Set.new)) ? above.include?(name) : false } #: ^(String) -> bool
        # A page runs on a view, which can extend itself with the module, and
        # so may the methods of a helper.
        place = texts.find do |path, text|
          next text.match?(word) if path.start_with?("app/views/", "app/helpers/") || !%w[.rb .rake].include?(File.extname(path))

          RouteReach.handed_module?(text, name, &holds)
        end
        ["#{name}#params", place.first] if place
      end.to_h
    end

    # The Ruby in the tags of each ERB template that the facts hold no code
    # of, as where the app loads no Action View. It stands in a method of a
    # class with no name, so it defines nothing on a class of the app.
    # @rbs templates: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def uncompiled_code(templates)
      templates.select { |path, _| path.end_with?(".erb") }.transform_values { |text| "Class.new do\n#{RouteReach.erb_code(text)}\nend" }
    end

    # Every template as Ruby, by path. One that no handler gave the facts
    # code of, and that is no ERB, is a string that holds its text.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> Hash[String, String]
    def page_code(checked, facts)
      _, compiled, uncompiled = other_code(checked, facts)
      facts.templates.filter_map { |one| [one.path, one.code] if one.code }.to_h.merge(compiled, uncompiled.transform_values(&:inspect), uncompiled_code(uncompiled))
    end

    # The variables a template writes, each with the template's path. A write
    # on self is on the view, so it counts only where a view may hold the
    # variable: where it answers the reader of it. A method that reads the
    # variable through that reader, as a view's flash reads its
    # controller's, reads the other object. The facts hold what
    # ActionView::Base and each helper module mix in; where they do not, a
    # view may answer any.
    # @rbs templates: Hash[String, String]
    # @rbs variables: Array[String]
    # @rbs contracts: Array[Contracts::Contract]
    # @rbs facts: Facts
    #: (Hash[String, String], Array[String], Array[Contracts::Contract], Facts) -> Hash[String, String]
    def written_by_templates(templates, variables, contracts, facts)
      named, settled = known_classes(facts)
      modules = [Receivers::VIEW, *facts.views.flat_map(&:helpers)].uniq
      chains = modules.map { ancestors_of(_1.delete_prefix("::"), named, settled, Set.new) }
      above = chains.compact.flat_map(&:to_a).to_set if chains.all?
      kept = contracts.flat_map(&:typed).map { [_1.reads, _1.owner] } + contracts.flat_map(&:guards).map { [_1.kept, _1.owner] }
      on_view = kept.filter_map { |variable, owner| variable if above.nil? || above.include?(owner) }.to_set
      found = {} #: Hash[String, String]
      templates.each do |path, code|
        Outline.writes_on(code, variables, possible: true, view: Receivers::VIEW).each do |name, owner|
          found[name] ||= path if owner.nil? || on_view.include?(name)
        end
      end
      found
    end

    # The Ruby files whose top level the boot ran, so what the facts say of a
    # class holds what they mix in: the ones it loaded, as the facts' inputs
    # name them, and of the ones that the autoloaders ignore those that the
    # app required itself, as an initializer does. A template runs when it is rendered, a file of
    # config/environments in its own environment alone, and what defines
    # test data when a test asks.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def ran(facts)
      facts.inputs.files.keys.select { |path| path.end_with?(".rb") && !path.start_with?(Inputs::LIBRARY, "config/environments/", "test/", "spec/") }.to_set - (facts.unloaded - facts.required)
    end

    # The statements of the `included` blocks that ran on the classes of the
    # booted app and run on none later: those of each concern that a class or
    # module there holds and that no code mixes in after the boot (mixed, nil
    # where that may be any module), by the path and the offset.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs mixed: Set[String]?
    #: (Hash[String, String], Facts, Array[Redefined::Definition], Set[String]?) -> Set[[String, Integer]]
    def hosted_at_boot(texts, facts, definitions, mixed)
      return Set.new unless mixed

      held = facts.namespaces.flat_map(&:includes).to_set { _1.split("::").last.to_s } - mixed
      ClosedWorld.hosted(texts, definitions).select { |_, host| host && held.include?(host.first.split("::").last.to_s) }.keys.to_set
    end

    # The place of a call of `helper` or its kind that the boot did not run,
    # on a mailer as on a controller; nil where every one ran then.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> String?
    def helped_later(texts, facts)
      definitions = Redefined.definitions(texts)
      mixed = ClosedWorld.mixed_later(texts, ran: ran(facts), held: booted_names(facts), boot: ClosedWorld.boot(texts, hooks(facts), definitions))
      # ViewWrites passes over what runs on a mailer alone, which has no part
      # in a controller's view. Here each class that a hook runs on counts.
      hooked = facts.load_hooks.group_by(&:name).transform_values { |all| all.map { _1.base && "a class" } } #: Hash[String, Array[String?]]
      hooked.clear if texts.each_value.any? { _1.include?("run_load_hooks") }
      booted = ran(facts)
      # A library in the app's own folders, which config/application.rb
      # requires, is no file that the facts name.
      required = booted.flat_map { |path| texts.fetch(path, "").scan(REQUIRED_AT_TOP).flatten.map { "/#{_1}.rb" } }.to_set #: Set[String]
      booted |= texts.keys.select { required.include?("/#{File.basename(_1)}") }
      ViewWrites.place(texts, ran: booted, hosted: hosted_at_boot(texts, facts, definitions, mixed), hooks: hooked)
    end

    # A file that a text requires as it is read, by the last part of its path.
    REQUIRED_AT_TOP = %r{^require(?:_relative)?\s+["'](?:[^"'\n]*/)?([^"'/\n]+?)(?:\.rb)?["']} #: Regexp

    # The last names of the classes and modules the booted app holds.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def booted_names(facts) = known_classes(facts).flat_map(&:keys).to_set { _1.split("::").last.to_s }

    # What each class and module of the booted app mixes in, by its name:
    # under true what it does into its own object.
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, Hash[bool, Array[String]]]
    def booted_mixins(facts)
      [*known_classes(facts).first.values, *facts.patches].each_with_object({}) do |each, found| #$ Hash[String, Hash[bool, Array[String]]]
        kept = found[each.name.delete_prefix("::")] ||= { false => [], true => [] }
        kept.fetch(false).concat(each.includes + each.prepends)
        kept.fetch(true).concat(each.extends)
      end
    end

    # What the booted app says to the rules on code that runs elsewhere
    # (ReplacedCalls).
    # @rbs facts: Facts
    #: (Facts) -> { ran: Set[String], held: Set[String], named: Set[String], hooks: Hash[String, String?], holds: Hash[String, Hash[bool, Array[String]]] }
    def booted_app(facts)
      { ran: ran(facts), held: booted_names(facts), named: known_classes(facts).flat_map(&:keys).to_set, hooks: hooks(facts), holds: booted_mixins(facts) }
    end

    # What the boot ran each hook on: a load hook of Rails by its name, and
    # the block that Zeitwerk runs with a class it loads by the class's path.
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, String?]
    def hooks(facts)
      loaded = @loaded_blocks ? known_classes(facts).flat_map(&:keys).to_h { |name| [path = name.delete_prefix("::"), path] } : {} #: Hash[String, String?]
      loaded.merge(facts.load_hooks.to_h { [_1.name, _1.base] })
    end

    # The typed methods of a library, as "Owner#name", that a text gives
    # another body where the booted app cannot say so, each with the place:
    # on one object (`def response.headers`, `define_singleton_method`,
    # `class << zone`), or on a class by code that runs after the boot. A
    # definition that a class body runs is the boot's to answer where the
    # boot ran the file and cannot have skipped the statement
    # (ClosedWorld.skipped), unless it stands in the method's owner itself.
    # A definition counts where its text gives the name, or where
    # it is a define_singleton_method of a computed one that the text spells
    # (ClosedWorld.gives_in_sight?), and where nothing
    # shows that its owner is no class whose objects have the method. One in
    # a module that code run after the boot mixes in (mixed) counts on any
    # object, and so does one in a module which that module holds; a prepend
    # there puts a body ahead of that module's own, whose text is read. mixed
    # is nil where that code may mix in any module: there a definition
    # counts unless the facts call its owner a class. The new that makes a
    # member's value (makes) is such a method too, which Ruby's Class
    # answers. A method that a typed one calls by name
    # (Contracts::Member#calls) is asked for the same way, for the typed one
    # and keyed by both (Signatures.call_key), and so is one of Ruby's own
    # that it calls (#core). resting names the methods whose
    # type takes it for granted that no code hides what it replaces: a
    # definition of a computed name that its text does not spell counts for
    # every other. alone names the classes of the texts with nothing between
    # them and Object (plain_classes), so a definition in one is its own.
    # questions holds the names with a type that a library's method_missing
    # answers, each of which a definition of the name takes over.
    # @rbs typed: Array[Contracts::Member]
    # @rbs resting: Set[String]
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs boot: ClosedWorld::Boot
    # @rbs mixed: Set[String]?
    # @rbs alone: Array[String]
    # @rbs questions: Array[Contracts::Answered]
    #: (Array[Contracts::Member], Set[String], Hash[String, String], Facts, Array[Redefined::Definition], ClosedWorld::Boot, Set[String]?, Array[String], Array[Contracts::Answered]) -> Hash[String, String]
    def replaced_readers(typed, resting, texts, facts, definitions, boot, mixed, alone, questions)
      # What such a prepend puts ahead is the def of a module that the boot
      # or later code (mixed) mixes in, and both are read here.
      definitions = definitions.reject { _1.label.end_with?(Redefined::TO_ANY) }
      booted = ran(facts)
      at_boot = at_boot(texts, boot, booted)
      named, settled = known_classes(facts)
      chains = { "Object" => Set["Object"], "Kernel" => Set["Kernel"], "BasicObject" => Set["BasicObject"] } #: Hash[String, Set[String]?]
      [*named.keys, *settled.keys].each { |name| chains[name] ||= ancestors_of(name, named, settled, Set.new) }
      kinds = facts.patches.to_h { [_1.name.delete_prefix("::"), _1.kind] }.merge(named.transform_values(&:kind)) #: Hash[String, String]
      libraries = chains.keys.to_set - own_classes(facts)
      alone -= chains.keys
      alone.each { |name| chains[name] = Set[name, "Object"] }
      last = ->(name) { name.split("::").last.to_s }
      mixed |= chains.flat_map { |name, chain| mixed.include?(last.(name)) ? chain.to_a.map(&last) : [] } if mixed
      anywhere = definitions.select do |definition|
        owners = definition.owners or next
        next if owners == [Redefined::MADE]
        next owners.any? { mixed.include?(last.(_1)) } if mixed

        # A def in a block may be one of a module that the block makes.
        !definition.settled || owners.any? do |owner|
          name = owner.delete_prefix("::")
          named[name]&.kind != "class" && !chains[name]&.intersect?(RUBY_ROOTS)
        end
      end.to_set.compare_by_identity
      any = definitions.select { _1.names.nil? && (_1.label.start_with?("define_singleton_method") || (anywhere.include?(_1) && !_1.label.start_with?("prepend"))) }
      # Asked of every definition below, and an Array compares each by value.
      of_any_name = any.to_set.compare_by_identity
      found = {} #: Hash[String, String]
      asked = typed.map { [_1.name, _1.owner, _1.method_name, resting.include?(_1.method_name)] } #: Array[[String, String, String, bool]]
      typed.flat_map(&:makes).uniq.each do |made|
        key = "#{Contracts.factory(made)}#new"
        asked << ["new", Contracts.factory(made), key, resting.include?(key)]
      end
      # What a typed method calls on self is the body its type was read from,
      # so a definition of that name takes the type away as one of its own does.
      typed.each do |member|
        in_sight = resting.include?(member.method_name)
        # The model calls all.find_by_token_for. Its generated relation
        # and the association relations inherit that method from Relation.
        if member.by.include?("ActiveRecord::TokenFor::RelationMethods##{member.name}")
          asked << [member.name, "ActiveRecord::Relation", member.method_name, in_sight]
        end
        member.calls.each do |call|
          owner, _, name = call.partition("#")
          asked << [name, owner, Signatures.call_key(member, name), in_sight] << [name, owner, member.method_name, in_sight]
        end
        member.core.each do |call|
          owner, _, name = call.partition("#")
          asked << [name, owner, Signatures.call_key(member, name), in_sight]
        end
      end
      # Another method_missing of the class answers in place of the library's.
      questions.each { |row| [row.name, row.answered_by.rpartition("#").last].each { asked << [_1, row.owner, "#{row.owner}##{row.name}", true] } }
      # A form's reader stands on the bodies of Active Model between it and
      # the class (Signatures::FORM_READER).
      standing = @contracts.select { !facts.forms.nil? && _1.forwards.include?(Signatures::FORM_READER) }
      standing.flat_map(&:premises).map { _1.key.sub(/@\d+\z/, "") }.uniq.each do |body|
        owner, _, name = body.rpartition("#")
        asked << [name, owner, Signatures::FORM_READER, false]
      end
      # A resolver's `resolve` stands on the bodies of graphql-ruby the same
      # way (Signatures::GRAPHQL).
      resolving = @contracts.select { !facts.graphql.nil? && _1.forwards.include?(Signatures::GRAPHQL) }
      resolving.flat_map(&:premises).map { _1.key.sub(/@\d+\z/, "") }.uniq.each do |body|
        owner, name = body.split(/[#.]/, 2)
        asked << [name.to_s, "#{owner}#{Signatures::SINGLETON unless body.include?("#")}", Signatures::GRAPHQL, false]
      end
      # What a request holds stands on the bodies of Rails the same way.
      requests = @contracts.select { _1.forwards.include?(RequestValues::METHOD) }
      requests.flat_map(&:premises).map { _1.key.sub(/@\d+\z/, "") }.uniq.each do |body|
        owner, _, name = body.rpartition(body.include?("#") ? "#" : ".")
        asked << [name, body.include?("#") ? owner : "#{owner}#{Signatures::SINGLETON}", RequestValues::METHOD, false]
      end
      # The content of a rich text comes from what its coder runs.
      Signatures::CONTENT_LOADS.each { |name, owner| asked << [name, owner, Signatures::CONTENT_LOADER, false] } if Signatures.rich_texts?(facts)
      made = facts.models.flat_map { |model| Signatures.made_classes(model.name) } + (facts.forms || []).map(&:name) +
        (facts.graphql&.family || []).flat_map { [_1, "#{_1}#{Signatures::SINGLETON}"] }
      above = alone.to_h { [_1, Set.new] } #: Hash[String, Set[String]]
      parents = ->(name) { above[name] ||= superclasses_of(name, named, settled, libraries) } #: ^(String) -> Set[String]
      wanted = asked.map(&:first).uniq
      spelled = Hash.new { |found, path| found[path] = Outline.spelled_names(Trees.of(texts.fetch(path)).value, wanted).to_set } #: Hash[String, Set[String]]
      installed = Hash.new { |memo, path| memo[path] = ClosedWorld.installed_readers(Trees.of(texts.fetch(path)).value, wanted, texts) } #: Hash[String, Hash[Integer, Array[String]]]
      dynamic = definitions.select { _1.names.nil? && _1.label == "define_method" && _1.owners }
      asked.uniq.group_by(&:first).each do |name, rows|
        giving = any | definitions.select { ClosedWorld.gives?(_1, name) }
        readers = dynamic.select do |definition|
          rows.any? { |row| definition.owners&.include?(row[1]) } && installed[definition.path][definition.offset]&.include?(name)
        end
        giving |= readers unless readers.empty?
        next if giving.empty?

        shown = giving.select { |definition| ClosedWorld.gives_in_sight?(definition, name) { spelled[definition.path] } }
        shown |= readers unless readers.empty?

        # Many members call one method of one class.
        replacing = {} #: Hash[[String, bool], [Redefined::Definition?]]
        rows.each do |_, owner, key, in_sight|
          place = (replacing[[owner, in_sight]] ||= [(in_sight ? shown : giving).find { anywhere.include?(_1) || replaces?(_1, owner, chains, kinds, parents, boot: at_boot.(_1), ran: booted.include?(_1.path)) || (name == "new" && makes?(_1, owner, chains)) }]).first
          found[key] ||= "#{place.path}:#{place.line}" if place
        end
      end
      # A method_missing stands behind every method of the object, those of
      # Ruby's roots too, which stand behind a method of the library's own.
      questions.each do |question|
        place = definitions.find { ClosedWorld.gives?(_1, question.name) && _1.owners&.any? { |owner| ROOTS.include?(owner.delete_prefix("::")) } } or next
        found["#{question.owner}##{question.name}"] ||= "#{place.path}:#{place.line}"
      end
      # A public call of a method that code makes private, or takes away, goes
      # to method_missing, whose body may be the app's: in the class of the
      # library that has the method, or on one object. A method_missing alone
      # answers no name that the class has, as one of `delegate_missing_to`
      # does not, so the name must stand in a text for a call to take.
      missing = definitions.select { _1.names&.include?("method_missing") }
      answered = {} #: Hash[Contracts::Member, String]
      typed.each do |member|
        base = member.owner.delete_suffix(Signatures::SINGLETON)
        place = missing.find { |each| each.owners.nil? || each.owners&.any? { |owner| owner == Redefined::ANY || owner.delete_prefix("::") == base } }
        answered[member] = "#{place.path}:#{place.line}" if place
      end
      spelled = ClosedWorld.names_spelled(answered.empty? ? {} : texts)
      answered.each { |member, place| found[member.method_name] ||= place if spelled.include?(member.name) }
      # What Rails gives a model and its relations is replaced the same way.
      # What the boot ran is in the facts, and so is what it ran where it
      # mixed a concern in. No model is the application.
      hosted = ClosedWorld.hosted(texts, definitions)
      held = lambda do |definition, files = booted|
        place = [definition.path, definition.offset] #: [String, Integer]
        next at_boot.(definition, files) unless hosted.key?(place)

        concern, offset = hosted[place]
        concern.nil? || offset.nil? || (mixed && !mixed.include?(concern) && at_boot.(definition.with(settled: true, offset:), files))
      end
      # The boot ran the def of a module that code after it mixes in, and
      # the facts hold no more than that: the mixing comes later.
      late = definitions.reject { _1.names.nil? ? !of_any_name.include?(_1) : held.(_1) && !anywhere.include?(_1) }
      made.each do |owner|
        late.each do |definition|
          next unless anywhere.include?(definition) || replaces?(definition, owner, chains, kinds, parents, boot: false, ran: booted.include?(definition.path))

          # Every reader that Rails makes calls _read_attribute.
          names = ClosedWorld.gives?(definition, "_read_attribute") ? [//] : definition.names || [//]
          names.each { |name| record_late(found, Signatures.late_key(owner, name), "#{definition.path}:#{definition.line}") }
        end
      end
      # The boot ran the file that a model's class comes from, whoever
      # loaded it.
      files = booted | facts.models.map(&:path)
      # The boot ran each normalizes, and code may change what it calls later.
      replaced = Normalizers.replaced(texts, definitions)
      late = late_changes(texts, facts, chains).reject { held.(_1, files) && !replaced.include?([_1.path, _1.offset]) }
      changed_models(late, facts).each { |key, place| record_late(found, key, place) }
      found
    end

    # Two definitions can give exactly the same pattern. Keep the first
    # location for the explanation, but remember that removing it cannot help.
    #: (Hash[String, String], String, String) -> void
    def record_late(found, key, place)
      @shared_late << key if (found[key] ||= place) != place
    end

    # Keep overlapping patterns, other lines and all unrelated refusals.
    #: (Hash[String, String], String) -> Hash[String, String]
    def without_late_line(writes, line)
      writes.reject do |key, place|
        place == line && key.start_with?(Signatures::LATE, Signatures::CHANGED) && !@shared_late.include?(key)
      end
    end

    # Whether the boot ran a definition of the texts for sure, asked of the
    # files that it ran unless the call names others.
    # @rbs texts: Hash[String, String]
    # @rbs boot: ClosedWorld::Boot
    # @rbs ran: Set[String]
    #: (Hash[String, String], ClosedWorld::Boot, Set[String]) -> ^(Redefined::Definition, ?Set[String]) -> bool
    def at_boot(texts, boot, ran)
      skipped = {} #: Hash[String, Array[Range[Integer]]]
      lambda do |definition, files = ran|
        path = definition.path
        definition.settled && files.include?(path) && (skipped[path] ||= ClosedWorld.skipped(texts.fetch(path), boot)).none? { _1.cover?(definition.offset) }
      end
    end


    # The definitions that may take the place of a def of the checked files:
    # each one there, and each one of the other files that the boot did not
    # run. What the boot ran is in the facts, which the family of a method
    # compares its body with. A load of a computed path there may run any
    # file of the app, and each of those is among the texts. An extend of an
    # object there, as `config.extend(Macros)` of a spec's helper, gives any
    # name here, while ReplacedCalls reads the names that the module has.
    # Both hold of the tests and the scripts too where a switch has them
    # checked, since a check changes nothing of what they do.
    # @rbs checked: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Hash[String, String], Facts) -> Array[Redefined::Definition]
    def later_definitions(checked, others, facts)
      every = others.merge(checked)
      definitions = Redefined.definitions(every)
      ran = at_boot(every, ClosedWorld.boot(every, hooks(facts), definitions), ran(facts))
      definitions.reject do |definition|
        beside = !checked.key?(definition.path)
        (beside || Redefined::BESIDE.match?(definition.path)) && Redefined::READ_APART.include?(definition.label) || beside && ran.(definition)
      end
    end

    # The methods that an alias of the checked files makes, each with the def
    # it copies (Outline.aliases), where the text has one statement that gives
    # the name and nothing may replace it: the method then returns what that
    # def returns. One below a statement that may call the name first is left
    # out, since until Ruby reads the alias the method above it answers.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs reasons: Hash[[String, Integer], String]
    #: (Hash[String, String], Array[Redefined::Definition], Hash[[String, Integer], String]) -> Hash[[String, String, bool], String]
    def lasting_aliases(texts, definitions, reasons)
      made = texts.flat_map { |path, text| Outline.aliases(text, hooks: HOOKS).map { |owner, name, singleton, copied| [path, owner, name, singleton, copied] } } #: Array[[String, String, String, bool, String]]
      return {} if made.empty?

      copies = definitions.select { Redefined.copy?(_1) }.group_by { [_1.path, _1.names&.first] }
      early = Hash.new { |all, path| all[path] = Outline.called_early(texts.fetch(path)) | Outline.after_return(texts.fetch(path)) } #: Hash[String, Array[Integer]]
      made.filter_map do |path, owner, name, singleton, copied|
        found = (copies[[path, name]] || []).select { |each| (each.owners || []).include?(owner.delete_prefix("::")) && each.singleton == singleton }
        place = found.first
        next if place.nil? || Redefined.other(place, definitions) || reasons.key?([path, place.line]) || early[path].include?(place.line)

        [[owner, name, singleton], copied] #: [[String, String, bool], String]
      end.to_h
    end

    # Each instance method that takes the name of a writer in the booted
    # app, with whether Ruby made it. A plain project boots nothing.
    # @rbs facts: Facts
    #: (Facts) -> Hash[[String, String], bool]
    def ruby_writers(facts)
      return {} if plain?

      facts.namespaces.flat_map do |space|
        space.defined_methods.select { !_1.singleton && _1.name.end_with?("=") }.map { [["::#{space.name.delete_prefix("::")}", _1.name], _1.attribute_writer] } #: Array[[[String, String], bool]]
      end.to_h
    end

    # The code of each template that may define a method or mix in a module,
    # as `<% Item.define_method(:tell) { 1 } %>` does when it is rendered.
    # The others hold nothing that a reader of definitions asks for.
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, String]
    def defining_templates(facts) = page_codes(facts).reject { |path, code| Redefined.definitions({ path => code }).empty? }

    # The Ruby of each template, by its path.
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, String]
    def page_codes(facts)
      facts.templates.filter_map do |template|
        path = File.join(@root, template.path)
        code = template.code
        code ||= RouteReach.erb_code(Inputs.text(path)) if path.end_with?(".erb") && File.file?(path)
        [template.path, code] if code
      end.to_h
    end

    # The classes and modules of the facts that a library defines. A module
    # that an initializer writes stands outside the app's namespaces, and the
    # booted app shows that nothing but the app's files gave it a method or a
    # module.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def library_names(facts)
      facts.namespaces.select { |namespace| namespace.defined_methods.any? { namespace.gem_method?(_1) } }.to_set(&:name) | (facts.outside || []).reject { own_outside?(_1) }.map { _1.namespace.name }
    end

    # @rbs row: Facts::Outside
    #: (Facts::Outside) -> bool
    def own_outside?(row)
      space = row.namespace
      methods = space.defined_methods.map { [_1.name, _1.singleton] } #: Array[[String, bool]]
      row.library.nil? && !methods.empty? && (methods - row.app_methods.map { [_1.name, _1.singleton] }).empty? && [space.includes, space.extends, space.prepends].all?(&:empty?)
    end

    # The modules that only files of the app define, though no autoloader
    # loads them, as one that an initializer writes and prepends to a class
    # of a gem: no gem holds the module, a file of the app defines each of
    # its methods, and it mixes in nothing that could bring others.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def app_modules(facts)
      found = (facts.outside || []).select do |each|
        held = each.namespace
        each.library.nil? && held.kind == "module" && held.includes.empty? && held.prepends.empty? &&
          held.defined_methods.reject(&:singleton).all? { |method| each.app_methods.any? { _1.name == method.name && !_1.singleton } }
      end
      found.to_set { _1.namespace.name }
    end

    # Runs the block with the names that the sends of the app's code call by
    # (GivenNames#sent), which take every caller in the app to see, and with
    # the modules of its libraries, as the facts name them and the signatures
    # where the caller has them. A plain project's callers are outside it.
    # @rbs [T] (Array[String], Facts, ?Declarations?) { () -> T } -> T
    def knowing(checked, facts, declared = nil, &)
      return yield if plain?

      kept = @known_names
      unless kept && kept[0].equal?(facts) && kept[1] == checked.sort && (kept[2] || declared.nil?)
        kept = @known_names = [facts, checked.sort, !declared.nil?, Redefined.from_bodies(on: false) { known_names(checked, facts, declared) }]
      end
      GivenNames.knowing(kept[3], &)
    end

    # The place of each send, and of each string of code, that counts for the
    # names of the app's own callers alone (GivenNames::PREMISE).
    # @rbs project: Project
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs declared: Declarations
    #: (Project, Array[String], Facts, Declarations) -> Array[[String, Integer]]
    def named_sends(project, checked, facts, declared)
      sent = knowing(checked, facts, declared) { GivenNames.known.sent }
      seen = sends_of(project, checked, facts, declared)
      # A name that the text gives in part stands on no caller.
      found = seen.names.reject { |_, names| names.empty? }.keys + seen.code.keys
      (found + sent.flat_map { |path, (text, names)| names.keys.map { |offset| [path, text.byteslice(0, offset).to_s.count("\n") + 1] } }).uniq.sort #: Array[[String, Integer]]
    end

    # The lines that run a file by a path that no text settles (ComputedFiles),
    # in the checked files and the app's other Ruby.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> Array[[String, Integer]]
    def computed_files(project, facts)
      checked = project.checked_files.select { Project.ruby?(_1) }
      others, = other_code(checked, facts)
      ComputedFiles.of(others.merge(checked.to_h { [_1, code_text(_1)] }))
    end

    # The first place that may write the locals of a frame by their names
    # (FrameWrites), for a caller that holds no rounds.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> FrameWrites::Place?
    def frame_writer(texts, facts)
      knowing(texts.keys, facts) do
        own = by_own_names(texts)
        every, unread = framed(own, Assigned.run(left_out(own.keys + facts.templates.map(&:path))), facts)
        binding_writer(every, unread, facts)
      end
    end

    # What SettledSends finds in the app, for a caller that holds no rounds.
    # @rbs project: Project
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs declared: Declarations
    #: (Project, Array[String], Facts, Declarations) -> SettledSends::Found
    def sends_of(project, checked, facts, declared)
      knowing(checked, facts, declared) { seen_sends(project, checked, facts) }
    end

    # What SettledSends finds in the app, by itself: the rounds hold the
    # texts already (settle).
    # @rbs project: Project
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    #: (Project, Array[String], Facts) -> SettledSends::Found
    def seen_sends(project, checked, facts)
      texts = by_own_names(checked.to_h { |path| [path, Inputs.text(File.join(@root, path))] })
      apart = Assigned.run(left_out(texts.keys + facts.templates.map(&:path)))
      every, unread = framed(texts, apart, facts)
      sends_seen(every.merge(unread_code(project, checked, facts)), binding_writer(every, unread, facts), library(facts, texts.keys))
    end

    # The texts that may write a frame's locals by name (FrameWrites), and
    # the ones among the app's other files that no one reads.
    # @rbs texts: Hash[String, String]
    # @rbs apart: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Hash[String, String], Facts) -> [Hash[String, String], Array[String]]
    def framed(texts, apart, facts)
      outside = library(facts, texts.keys)
      rendered = facts.templates.filter_map { |template| (source = template.code) && [template.path, source] }.to_h
      unread = outside.unread + (outside.others.keys - apart.keys).reject { _1.start_with?("test/", "spec/") }.map { outside.others.fetch(_1) }
      [rendered.merge(apart, texts), unread]
    end

    # The sends and the strings of code whose names every caller writes
    # (SettledSends). A Binding that code apart takes could give a
    # parameter another value, so only the names of a `let` stand beside one.
    # @rbs texts: Hash[String, String]
    # @rbs by_name: FrameWrites::Place?
    # @rbs outside: Assigned::Library
    #: (Hash[String, String], FrameWrites::Place?, Assigned::Library) -> SettledSends::Found
    def sends_seen(texts, by_name, outside)
      SettledSends.of(by_own_names(texts), outside.callers, by_name: !by_name.nil?)
    end

    # A text that does not parse, or a template of which no one reads the
    # Ruby, counts as one that may name any class it spells.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs declared: Declarations?
    #: (Array[String], Facts, Declarations?) -> GivenNames::Known
    def known_names(checked, facts, declared)
      there = checked.select { |path| File.file?(File.join(@root, path)) }
      texts = by_own_names(there.to_h { |path| [path, code_text(path)] })
      outside = library(facts, checked)
      # Action View runs a template as a method, so a yield may stand in it.
      # Of an ERB template with no Ruby in the facts, the tags give it.
      templates = facts.templates.filter_map do |template|
        path = File.join(@root, template.path)
        if (code = template.code) then "def template\n#{code}\nend"
        elsif File.file?(path)
          text = Inputs.text(path)
          path.end_with?(".erb") ? RouteReach.erb_code(text) : text
        end
      end
      loaded = texts.select { |path, _| GivenNames.own?(path) }
      own = texts.except(*loaded.keys)
      ours, broken = (loaded.values + templates).partition { Prism.parse_success?(_1) }
      others = by_own_names(outside.others.merge(own).select { |path, text| !path.end_with?(".erb", ".haml", ".slim", ".yml", ".yaml") && Prism.parse_success?(text) })
      trees = [ours, others.values].map { |list| list.map { Trees.of(_1).value } }
      unread = broken + outside.others.merge(own).except(*others.keys).values
      names = GivenNames.new(trees[0], unread, trees[1], outside.callers)
      # Ruby's own modules are named by the signatures, and by the facts
      # where the boot added to one.
      libraries = library_names(facts) | facts.patches.map(&:name)
      opened = trees.flatten.flat_map { Redefined.modules_in(_1).first.to_a }
      libraries |= opened.select { declared.library?("::#{_1}") } if declared
      every = others.merge(texts)
      known = GivenNames::Known.new(sent: names.sent(every), libraries: libraries.to_set { _1.delete_prefix("::") }, plain: plain_names(facts), mailed: {}, beside: nil, loads: listed_loads(every), procs: false)
      lets = @library_names ? let_names(every, unread, known) : {} #: Hash[String, [String, Hash[Integer, Array[String]]]]
      known = known.with(sent: joined(known.sent, lets))
      # Which definitions there are hangs on the sends, and these on the loads.
      unless known.loads.empty? || loads_of_ruby?(every, known)
        known = known.with(sent: names.sent(every), loads: {})
        lets = let_names(every, unread, known) if @library_names
        known = known.with(sent: joined(known.sent, lets))
      end
      known = known.with(mailed: record_mails(every, unread, facts, known))
      known = known.with(beside: modules_of_mailer(every, unread, facts, known)) unless known.mailed.empty?
      known = known.with(procs: procs_of_ruby?(every, unread, facts, known))
      certain = joined(names.sent(every, blocks: false), lets)
      return known if known.sent == certain

      # A block's Binding can write the parameter before the send reads it.
      # The first such write goes through a call these names do not cover.
      codes = facts.templates.filter_map { |template| (code = template.code) && [template.path, code] }.to_h
      GivenNames.knowing(known) { binding_writer(codes.merge(every), unread, facts) } ? known.with(sent: certain) : known
    end

    # Whether no text may give a class or a module a `proc` or a `lambda` of
    # its own. A definition for the objects of a class that is no module, as
    # the booted app shows it, does not. Nor does a prepend of a module by its
    # name, since what a text defines in that module counts by itself. A macro
    # makes a method by the name it is given, as `scope :proc, -> { ... }` does,
    # so a text that spells one of the names anywhere says no.
    # Neither does the definition say what gets a method in a block or in a
    # string of code, as in `extend(Module.new { def proc(&) = super })`.
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    # @rbs facts: Facts
    # @rbs known: GivenNames::Known
    #: (Hash[String, String], Array[String], Facts, GivenNames::Known) -> bool
    def procs_of_ruby?(texts, unread, facts, known)
      names = Elsewhere::PROCS.map(&:to_s)
      return false if unread.any? { _1.scrub.match?(/\b(?:def|define_method|alias\w*)\b[^\n]*\b(?:proc|lambda)\b/) }

      return false if texts.each_value.any? do |text|
        text.match?(/\b(?:proc|lambda)\b/) && Trees.nodes(Trees.of(text).value).any? do |node|
          (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) || node.is_a?(Prism::XStringNode)) &&
            (names.include?(node.unescaped.delete_prefix(":")) || node.unescaped.b.match?(/\b(?:def|alias)\b[^\n;]*\b(?:proc|lambda)\b/n))
        end
      end

      objects = known.plain - Redefined::Hierarchy::OBJECTS
      GivenNames.knowing(known) do
        Redefined.definitions(texts).none? do |each|
          each.label != Redefined::COMPUTED_LOAD && !each.label.match?(/\Aprepend of (?:::)?[A-Z][\w:]*\z/) && may_give?(each, names) &&
            (in_block?(texts, each) || !((each.singleton == false && each.owners&.all? { objects.include?(_1.delete_prefix("::")) }) || apart_of_procs?(texts, facts, each.owners)))
        end
      end
    end

    # Whether a method that these classes have themselves is on none of the
    # classes whose bodies call `proc`: the booted app shows every class of
    # such a name, and what stands above it. So what a record of Devise may
    # define on the mailer's class says nothing of a model.
    #: (Hash[String, String], Facts, Array[String]?) -> bool
    def apart_of_procs?(texts, facts, owners)
      owners = owners&.map { _1.delete_prefix("::") } or return false
      named, settled = known_classes(facts)
      # The mailer of Devise is a class that the facts may name there alone.
      mailers = (facts.expansions&.fetch(RecordMails::EXPANSION, nil) || []).map { _1.fetch("listed") }
      return false if owners.empty? || owners.any? { |name| %w[Object Kernel BasicObject Module Class].include?(name) || !(named[name]&.kind == "class" || mailers.include?(name)) }

      bodies = texts.each_value.flat_map { |text| text.match?(/\b(?:proc|lambda)\b/) ? Elsewhere.classes_with_procs(Trees.of(text).value) : [] }.uniq
      bodies.all? do |last|
        held = (named.keys | settled.keys).select { _1.split("::").last == last }
        held.any? && held.all? { |name| (above = ancestors_of(name, named, settled, Set.new)) && !above.intersect?(owners) }
      end
    end

    # Whether a definition stands in a block whose self the caller of the block
    # may decide. An iterator leaves it, where no text writes one of its name.
    #: (Hash[String, String], Redefined::Definition) -> bool
    def in_block?(texts, each)
      text = texts[each.path] or return true
      around = Trees.nodes(Trees.of(text).value).select { _1.location.start_offset < each.offset && each.offset < _1.location.end_offset }
      kept = around.filter_map { |node| node.block if node.is_a?(Prism::CallNode) && ITERATES.include?(node.name) && texts.each_value.none? { |other| other.match?(/\b(?:def|alias\w*|define_method)\b[^\n]*\b#{node.name}\b/) } }
      around.any? { |node| (node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode)) && kept.none? { _1.equal?(node) } }
    end

    ITERATES = %i[each each_with_index each_pair each_key each_value].to_set.freeze #: Set[Symbol]

    # The sends of the specs by a name that `let` writes (LetNames). A
    # definition that may put another method of one of the names on an example
    # leaves them all: one on a class whose objects are no examples, as the
    # booted app shows it, does not. What the sends define themselves is read
    # by the names they are given here.
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    # @rbs known: GivenNames::Known
    #: (Hash[String, String], Array[String], GivenNames::Known) -> Hash[String, [String, Hash[Integer, Array[String]]]]
    def let_names(texts, unread, known)
      none = {} #: Hash[String, [String, Hash[Integer, Array[String]]]]
      found = LetNames.of(texts, unread)
      return none if found.sent.empty?

      sent = found.sent.to_h { |path, names| [path, [texts.fetch(path), names]] } #: Hash[String, [String, Hash[Integer, Array[String]]]]
      apart = known.plain - Redefined::Hierarchy::OBJECTS
      GivenNames.knowing(known.with(sent: joined(known.sent, sent))) do
        given = Redefined.definitions(texts).any? do |each|
          each.label != Redefined::COMPUTED_LOAD && may_give?(each, found.asked) && !each.owners&.all? { apart.include?(_1.delete_prefix("::")) }
        end
        given ? none : sent
      end
    end

    # The names of two readings, by path.
    #: (Hash[String, [String, Hash[Integer, Array[String]]]], Hash[String, [String, Hash[Integer, Array[String]]]]) -> Hash[String, [String, Hash[Integer, Array[String]]]]
    def joined(one, other) = one.merge(other) { |_, (text, names), (_, more)| [text, names.merge(more)] }

    # The loads of a list (ListedLoads) that find files now and each of them
    # among the texts, with those files. A folder that tools write may hold
    # another one tomorrow, and one that a link leads to has a second name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, [String, Hash[Integer, Array[String]]]]
    def listed_loads(texts)
      root = File.realpath(@root)
      ListedLoads.of(texts).filter_map do |path, patterns|
        files = patterns.transform_values { |pattern| Dir.glob(pattern, base: root).reject { File.directory?(File.join(root, _1)) } }
        shown = files.select do |_, given|
          !given.empty? && given.all? { |file| texts.key?(file) && !(NOT_CODE + WRITTEN).any? { file.start_with?("#{_1}/") } && File.realpath(file, root) == File.join(root, file) }
        end
        [path, [texts.fetch(path), shown]] unless shown.empty?
      end.to_h
    end

    # Whether no text may give the object that runs such a load a `load` of its
    # own. That is the class around the load, or for the block of rake_tasks an
    # engine of it, so a method of another class's objects says nothing, nor does
    # one that a class or a module holds itself. A class of the app above or
    # below that one could, so there may be none.
    # @rbs texts: Hash[String, String]
    # @rbs known: GivenNames::Known
    #: (Hash[String, String], GivenNames::Known) -> bool
    def loads_of_ruby?(texts, known)
      around = known.loads.flat_map { |_, (text, found)| found.keys.filter_map { Redefined.nesting_at(Trees.of(text).value, _1)&.split("::")&.last } }.to_set
      return false if texts.each_value.any? { |text| around.any? { text.match?(/\b#{_1}\b/) } && ListedLoads.related?(Trees.of(text).value, around) }

      GivenNames.knowing(known) do
        Redefined.definitions(texts).none? do |each|
          next false if each.label == Redefined::COMPUTED_LOAD || each.label.match?(/\Aprepend of (?:::)?[A-Z][\w:]*\z/) || !may_give?(each, ["load"])

          on = each.owners&.map { _1.delete_prefix("::") }
          next true if on.nil? || on.empty? || on.any? { _1 == Redefined::ANY || _1.start_with?("Rails") || around.include?(_1.split("::").last) || EVERY_CLASS.include?(_1) || Redefined::Hierarchy::OBJECTS.include?(_1) }

          each.singleton != true && !on.all? { known.plain.include?(_1) }
        end
      end
    end

    # What gives its methods to a class itself, or to everything.
    EVERY_CLASS = %w[Kernel Module Class].freeze #: Array[String]

    # The calls by which a record of Devise sends its own mail (RecordMails),
    # each with the classes that one may define a method on. The booted app
    # shows which classes have Devise's `devise_mailer`, that it gives this
    # mailer, and that no such record stands for a text. A text that may
    # change one of these after the boot leaves every such call as it is, one
    # that may run any method of any class. What these calls define
    # themselves is on the mailer, so the first change would come from a
    # definition that is not theirs.
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    # @rbs facts: Facts
    # @rbs known: GivenNames::Known
    #: (Hash[String, String], Array[String], Facts, GivenNames::Known) -> Hash[String, [String, Hash[Integer, Array[String]]]]
    def record_mails(texts, unread, facts, known)
      none = {} #: Hash[String, [String, Hash[Integer, Array[String]]]]
      records = facts.expansions&.fetch(RecordMails::EXPANSION, nil) || []
      mailer = records.first&.fetch("listed") or return none
      sent = texts.to_h { |path, text| [path, RecordMails.sends(text)] }.reject { _2.empty? }
      return none if sent.empty? || Contracts.unforwarded(@contracts, facts.bodies, RecordMails::RECEIVER)
      return none if RecordMails.place(texts, mailer) || unread.any? { _1.match?(RecordMails::HINT) }

      models = records.map { _1.fetch("model") }
      named, settled = known_classes(facts)
      above = named.keys.to_h { |name| [name, ancestors_of(name, named, settled, Set.new)] } #: Hash[String, Set[String]?]
      return none unless models.all? { above[_1] }

      # A class that takes the module of such a method has a row too: another
      # object has no `devise_mailer` to call.
      held = sent.values.flatten.map(&:owner).uniq.select do |owner|
        named.key?(owner) && above.all? { |name, over| named.fetch(name).kind == "module" || !(over || named.fetch(name).includes).include?(owner) || models.include?(name) }
      end
      mailed = lambda do |plain|
        owners = RecordMails.owners(mailer, plain:)
        sent.filter_map do |path, calls|
          kept = calls.select { held.include?(_1.owner) }
          [path, [texts.fetch(path), kept.to_h { [_1.offset, owners] }]] unless kept.empty?
        end.to_h
      end #: ^(bool) -> Hash[String, [String, Hash[Integer, Array[String]]]]
      return none if mailed.(false).empty?

      around = models.flat_map { above.fetch(_1).to_a }.to_set | %w[Object Kernel BasicObject]
      GivenNames.knowing(known.with(mailed: mailed.(false))) do
        definitions = Redefined.definitions(texts)
        # A computed path loads a file of the app at most, and each is a text here.
        booted = ClosedWorld.boot(texts, hooks(facts), definitions)
        boot = at_boot(texts, booted, ran(facts))
        later = definitions.reject { boot.(_1) || _1.label == Redefined::COMPUTED_LOAD }
        # Whether one may give one of the names on one of the classes.
        changes = lambda do |names, singleton, classes|
          later.any? do |each|
            on = each.owners&.map { _1.delete_prefix("::") }
            each.singleton != !singleton && may_give?(each, names) && (on.nil? || on.include?(Redefined::ANY) || on.any? { classes.include?(_1) })
          end
        end #: ^(Array[String], bool, Set[String]) -> bool
        next none if changes.(RecordMails::OF_THE_RECORD, false, around) || changes.(RecordMails::OF_DEVISE, true, Set["Devise"])

        # A module that code mixes into a record later brings its methods with no
        # definition in a text where a library wrote it.
        mixed = ClosedWorld.mixins_later(texts.transform_values { RecordMails.unconfigured(_1) }, ran: ran(facts), held: booted_names(facts), boot: booted, unnamed: true) or next none
        joining = RecordMails.joining(mixed, around.to_set { _1.split("::").last.to_s })
        # The boot shows what a module holds then, so one that a later text gives
        # one of the names is no longer the module the app was asked about.
        since = lambda do |names|
          later.any? { |each| each.singleton != true && may_give?(each, names) && each.owners&.any? { joining.include?(_1.split("::").last.to_s) } }
        end #: ^(Array[String]) -> bool
        next none if since.(RecordMails::OF_THE_RECORD)

        told = !since.(RecordMails::OF_ITS_TEXT)
        joining -= records.fetch(0).fetch("apart").split
        joining.delete("Concern") if texts.each_value.all? { RecordMails.plain_concern?(_1) }
        # Whether no text gives one of these modules one of the names.
        nowhere = lambda do |names|
          definitions.none? do |each|
            on = each.owners&.map { _1.split("::").last.to_s }
            each.singleton != true && each.label != Redefined::COMPUTED_LOAD && may_give?(each, names) && (on.nil? || on.include?(Redefined::ANY) || on.any? { joining.include?(_1) })
          end
        end #: ^(Array[String]) -> bool
        unless joining.empty?
          # One of the app's own, whose hook and body are among the texts.
          loaded = booted_names(facts)
          own = texts.each_value.flat_map { |text| Outline.of(text) }.to_set { _1.name.split("::").last.to_s }
          hooked = records.fetch(0).fetch("hooked").split
          next none unless joining.all? { own.include?(_1) && (hooked.include?(_1) || !loaded.include?(_1)) } && nowhere.(RecordMails::OF_THE_RECORD)
        end

        read = Contracts.unforwarded(@contracts, facts.bodies, RecordMails::HELPER).nil?
        mailed.(read && told && records.all? { _1.fetch("told") == "plain" } && !changes.(RecordMails::OF_ITS_TEXT, false, around) && (joining.empty? || nowhere.(RecordMails::OF_ITS_TEXT)))
      end
    end

    # The modules whose methods the mailer's class, or an object of it, may
    # answer with, by their last names: the ones that the booted app shows, and
    # each that a text may mix into one of these, whether it ran while the app
    # booted or not, since a condition may leave it out here alone. Nil where a
    # text mixes in a module that it does not name.
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    # @rbs facts: Facts
    # @rbs known: GivenNames::Known
    #: (Hash[String, String], Array[String], Facts, GivenNames::Known) -> Array[String]?
    def modules_of_mailer(texts, unread, facts, known)
      row = facts.expansions&.fetch(RecordMails::EXPANSION, nil)&.first or return
      # A concern gives the module that its `ClassMethods` holds then.
      return if texts.each_value.any? { _1.match?(/import_methods|const_set|\bClassMethods\s*(?:\|\|)?=(?!=)/) }
      # What a page mixes in is in no text that these readers follow.
      return if facts.templates.any? { |template| template.code&.then { RecordMails.mixes?(_1) } } || unread.any? { _1.b.match?(/\b(?:extend|include|prepend|const_set)\b/n) }

      held = row.fetch_values("above", "beside").flat_map(&:split).to_set { _1.split("::").last.to_s }
      GivenNames.knowing(known) do
        booted = ClosedWorld.boot(texts, hooks(facts), Redefined.definitions(texts))
        mixed = ClosedWorld.mixins_later(texts.transform_values { RecordMails.unconfigured(_1) }, ran: Set.new, held: booted_names(facts), boot: booted, unnamed: true) or next
        joining = RecordMails.joining(mixed, held)
        (held | joining).to_a.sort unless joining.include?(ClosedWorld::UNNAMED)
      end
    end

    # Whether the definition may give a method of one of the names.
    # @rbs definition: Redefined::Definition
    # @rbs names: Array[String]
    #: (Redefined::Definition, Array[String]) -> bool
    def may_give?(definition, names) = definition.names.nil? || names.any? { ClosedWorld.gives?(definition, _1) }

    # The classes whose objects are no modules, as the booted app shows each
    # class above them.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def plain_names(facts)
      named, settled = known_classes(facts)
      (named.keys | settled.keys).select { plain_name?(_1, named, settled) }.to_set
    end

    # @rbs name: String
    # @rbs named: Hash[String, Facts::Namespace]
    # @rbs settled: Hash[String, Array[String]]
    # @rbs seen: Set[String]
    #: (String, Hash[String, Facts::Namespace], Hash[String, Array[String]], ?Set[String]) -> bool
    def plain_name?(name, named, settled, seen = Set.new)
      ancestors = settled[name]
      return ancestors.include?("Object") && !ancestors.include?("Module") if ancestors
      return true if Redefined::Hierarchy::OBJECTS.include?(name)

      held = named[name]
      return false unless held && held.kind == "class" && seen.add?(name)

      plain_name?((held.superclass || "Object").delete_prefix("::"), named, settled, seen)
    end

    # A handler installed in another model cannot come from a literal
    # callback or a direct assignment of a label to a generated writer.
    # Leave named, missing and ambiguous callback bodies unresolved.
    #: (Facts::Callback, Hash[String, String], Facts::Model) -> String?
    def plain_enum_initializer(callback, texts, model)
      path = callback.path
      return unless path && (text = texts[path])

      nodes = Trees.nodes(Trees.of(text).value).to_a
      blocks = nodes.filter_map do |node|
        node if node.is_a?(Prism::BlockNode) && node.location.start_line == callback.line
      end
      return unless blocks.one?

      block = blocks.fetch(0)
      return if block.parameters
      # Conditions can install a handler before the block runs.
      return unless nodes.any? do |node|
        node.is_a?(Prism::CallNode) && node.name == :after_initialize && !node.arguments && node.block.equal?(block)
      end

      body = block.body
      return "" if body.nil?
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?

      call = body.body.first
      return "" if call.is_a?(Prism::NilNode)
      return unless call.is_a?(Prism::CallNode) && call.receiver.is_a?(Prism::SelfNode) && !call.block

      args = call.arguments&.arguments
      return unless args && args.one?

      label = args.first
      return unless label.is_a?(Prism::SymbolNode)

      writer = call.name.to_s
      writer if model.enums.any? { writer == "#{_1.attribute}=" && _1.values.include?(label.unescaped) }
    end

    # The first place where some text of the app, or a library, may write
    # the locals of any frame by their names, nil where there is none.
    # @rbs texts: Hash[String, String]
    # @rbs unread: Array[String]
    # @rbs facts: Facts
    #: (Hash[String, String], Array[String], Facts) -> FrameWrites::Place?
    def binding_writer(texts, unread, facts)
      # Only an assertion that puts an id into its code asks this, and most
      # apps write none.
      numbers = texts.any? { |_, text| FrameWrites.puts_id?(text) } && FrameWrites.numbers?(texts, facts.models, Redefined.definitions(texts), unread)
      found = FrameWrites.anywhere(texts, unread, numbers:)
      # A place that reaches every frame says more than one that needs a block.
      return found if found && !found.blocks
      return FrameWrites::Place.new(label: facts.binding_writer, blocks: false) if facts.binding_writer
      return found unless (library = facts.block_binding_writer)

      # A library that never names a TracePoint may still be handed one.
      FrameWrites::Place.new(label: library, blocks: texts.each_value.none? { BindingUses.traces?(_1) } && unread.none? { BindingUses.traces?(_1) })
    end

    # What the changes take away of each model: the methods that Rails makes
    # for each column, association, and scope, and the types that a query
    # takes and gives for it.
    # @rbs changes: Array[Redefined::Definition]
    # @rbs facts: Facts
    #: (Array[Redefined::Definition], Facts) -> Hash[String, String]
    def changed_models(changes, facts)
      found = {} #: Hash[String, String]
      methods = Signatures.generated_names(facts.models)
      changes.each do |change|
        place = "#{change.path}:#{change.line}"
        if change.names == [LateChanges::DEFAULT_SCOPE]
          (change.owners || facts.models.map(&:name)).each { |model| found[Signatures.changed_key(model, LateChanges::DEFAULT_SCOPE)] ||= place }
          next
        end
        names = change.names&.grep(String)
        pattern = names ? /\A(?:#{Regexp.union(names.flat_map { methods.fetch(_1) }).source})\z/ : //
        (change.owners || facts.models.map(&:name)).each do |model|
          Signatures.made_classes(model).each { |owner| record_late(found, Signatures.late_key(owner, pattern), place) }
          (names || methods.keys).each { |name| record_late(found, Signatures.changed_key(model, name), place) }
        end
      end
      found
    end

    # The calls that may change what a column or an association of a model
    # gives (LateChanges), with the ones that the boot ran among them.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs chains: Hash[String, Set[String]?]
    #: (Hash[String, String], Facts, Hash[String, Set[String]?]) -> Array[Redefined::Definition]
    def late_changes(texts, facts, chains)
      return [] if facts.models.empty?

      parents = facts.models.to_h { [_1.name, _1.superclass.delete_prefix("::")] } #: Hash[String, String]
      above = facts.models.to_h do |model|
        line = [model.name] #: Array[String]
        while (name = parents[line.last.to_s]) && !line.include?(name)
          line << name
        end
        [model.name, ((chains[model.name] || Set.new) | line) - ROOTS]
      end
      reached = {} #: Hash[String, Set[String]]
      # A variable of a class holds the objects of its subclasses too.
      above.each do |model, line|
        line.each { |name| (reached[name] ||= Set.new) << model }
        (reached[model] ||= Set.new).merge(line.select { above.key?(_1) })
      end
      holding = facts.models.flat_map(&:associations).group_by(&:name).transform_values do |same|
        above.filter_map { |model, line| model if same.all? { |each| !each.collection && !each.polymorphic && line.include?(each.model.to_s) } }
      end
      LateChanges.new(texts, names: Signatures.generated_names(facts.models).keys.to_set, columns: Signatures.column_names(facts.models), models: reached.transform_values(&:to_a), holding:).definitions
    end

    # Whether a definition of `new` may answer in place of Ruby's own on a
    # class: one on a class it inherits from, or one of what Class holds.
    # @rbs definition: Redefined::Definition
    # @rbs owner: String
    # @rbs chains: Hash[String, Set[String]?]
    #: (Redefined::Definition, String, Hash[String, Set[String]?]) -> bool
    def makes?(definition, owner, chains)
      owners = (definition.owners || []).map { _1.delete_prefix("::") }
      # The response contract checks that the two constants name one class.
      # Only its canonical name has an ancestry in the booted app.
      base = owner.delete_suffix(Signatures::SINGLETON)
      base = "Rack::Headers" if base == "ActionDispatch::Response::Headers"
      chain = chains[base]
      owners.intersect?(FACTORIES) || (definition.singleton != false && (chain.nil? || chain.intersect?(owners)))
    end

    # Where a class finds its methods: the ancestors of Class.
    FACTORIES = %w[Class Module Object Kernel BasicObject].freeze #: Array[String]

    # The classes that a class inherits from and a module does not.
    RUBY_ROOTS = Set["Object", "BasicObject"].freeze #: Set[String]

    # Whether a definition of a method's name may answer in place of the
    # one its owner has (replaced_readers). A method of a class's own object
    # is replaced on that object or a subclass's, and one of instances on an
    # instance or in a class. Where the names a constant may resolve to
    # include classes the facts know, it is one of those. boot says that the
    # boot ran the definition, so the facts hold it. One that the boot did
    # not run and that a module of the booted app gets counts for every
    # class: the facts do not say which objects hold a module on their own
    # side. A class or module that the facts do not know counts so too
    # where the boot ran its file, and is one that a body makes for itself
    # where it did not, unless a call reached it by name.
    # @rbs definition: Redefined::Definition
    # @rbs owner: String
    # @rbs chains: Hash[String, Set[String]?]
    # @rbs kinds: Hash[String, String]
    # @rbs parents: ^(String) -> Set[String] -- the classes that may stand above a class
    # @rbs boot: bool
    # @rbs ran: bool
    #: (Redefined::Definition, String, Hash[String, Set[String]?], Hash[String, String], ^(String) -> Set[String], boot: bool, ran: bool) -> bool
    def replaces?(definition, owner, chains, kinds, parents, boot:, ran:)
      owners = definition.owners
      return true if owners.nil? || owners.include?(Redefined::ANY)
      return false if owners == [Redefined::MADE]

      extended = owner.end_with?("::ClassMethods")
      on_class = extended || owner.end_with?(Signatures::SINGLETON)
      base = owner.delete_suffix(Signatures::SINGLETON)
      names = owners.map { _1.delete_prefix("::") }
      other_side = definition.singleton == !on_class
      return true if names.include?(base) && !other_side
      return false if boot

      known = names.select { chains.key?(_1) }
      return ran || !definition.settled if known.empty?
      return true if definition.singleton != true && known.any? { kinds[_1] == "module" }

      return false if other_side

      # A contract's owner may be a class of the app, which has the method
      # from its superclass: a method that a class between them gets later
      # answers in place of the library's. Whether a class stands above
      # another is for the superclasses alone to say, and a mixin that the
      # facts do not hold leaves those known.
      extended || known.any? { (kinds[base] == "class" ? parents.(_1).include?(base) : chains.fetch(_1)&.include?(base) != false) || parents.(base).include?(_1) }
    end

    # The classes that may stand above a class, but Ruby's own roots: every
    # class inherits from them, and the library's method stands ahead of
    # theirs. Unlike ancestors_of, a mixin that the facts do not hold leaves
    # the superclasses known. Where the facts lack a class on the way, it is
    # a library's, and each class of a library may stand above it, while a
    # class of the app does not: a library writes what its class inherits.
    # @rbs name: String
    # @rbs named: Hash[String, Facts::Namespace]
    # @rbs settled: Hash[String, Array[String]]
    # @rbs libraries: Set[String]
    #: (String, Hash[String, Facts::Namespace], Hash[String, Array[String]], Set[String]) -> Set[String]
    def superclasses_of(name, named, settled, libraries)
      found = Set.new #: Set[String]
      until ROOTS.include?(name)
        more = settled[name]&.to_set || (libraries unless named.key?(name))
        return (found | more) - ROOTS if more

        namespace = named.fetch(name)
        break if namespace.kind == "module"

        name = namespace.superclass&.delete_prefix("::") || "Object"
        break unless found.add?(name)
      end
      found - ROOTS
    end

    # The classes and modules that the app's own files make, by name: the
    # autoloaded ones, and each other one that no gem is known to define and
    # whose every method a file of the app writes. A signature that a person
    # writes for a class of lib/ moves it among the patches of the facts,
    # and it is the app's there too: no gem sets its constant or gives it a
    # public method.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def own_classes(facts)
      loaded = (facts.outside || []).select { |one| one.library.nil? && one.app_methods.any? && one.app_methods.size == one.namespace.defined_methods.size }
      declared = facts.patches.select { |one| one.kind == "class" && one.library.nil? && !one.ruby && one.defined_methods.any? && one.library_methods.empty? }
      [*facts.namespaces, *loaded.map(&:namespace), *declared].to_set { _1.name.delete_prefix("::") }
    end

    # What every object inherits from.
    ROOTS = Set["Object", "Kernel", "BasicObject"].freeze #: Set[String]

    # The superclasses of the errors Ruby itself defines that a library's
    # errors inherit from. A superclass never changes.
    RUBY_ERRORS = { "StandardError" => "Exception", "Exception" => nil }.freeze #: Hash[String, String?]

    # The superclass of each library class the facts describe, nil where it
    # is Object. Kept out of `receivers`, whose classes also carry their
    # mixins and say whether they are closed, which the app cannot say of a
    # library's class.
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, String?]
    def library_parents(facts)
      classes = facts.outside.to_a.map(&:namespace).reject { _1.kind == "module" }
      RUBY_ERRORS.merge(classes.to_h { [_1.name, %w[Object BasicObject].include?(_1.superclass) ? nil : _1.superclass] })
    end

    # For each writer that only objects of a library answer, the last names
    # of the constants whose class in the booted app answers the name with
    # a method of its own, as `Current.request = request` calls one that
    # CurrentAttributes made. A class that does not may pass the call on to
    # an object, as one with a method_missing does, so a call on it counts.
    # A name that some text also gives a value is left out. A constant
    # named at run time is not seen, as no name built at run time is where
    # a writer is called.
    # @rbs writers: Array[String]
    # @rbs texts: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Array[String], Facts) -> Hash[String, Set[String]]
    def own_writers(writers, texts, facts)
      written = texts.flat_map { Outline.constant_writes(_1) }.compact
      last = ->(name) { name.split("::").last.to_s }
      spaces = facts.namespaces.to_h { [_1.name, _1] }
      groups = facts.namespaces.group_by { last.(_1.name) }.except(*written, *facts.constants.map { last.(_1.to_s) })
      writers.to_h { |writer| [writer, groups.select { |_, group| group.all? { answers_itself?(_1, writer, spaces) } }.keys.to_set] }
    end

    # A checked Rails mailbox group answers process itself. A different
    # body of it or describe can instead run the block on a mailer.
    #: (Array[Outline::Namespace], Hash[String, String], Array[Redefined::Definition]) -> Set[String]
    def self.mailboxes(outlines, texts, definitions)
      groups = outlines.select do |space|
        space.superclass&.path == "::#{Specs::EXAMPLE_GROUP}" &&
          space.includes.any? { _1.path.delete_prefix("::") == "RSpec::Rails::MailboxExampleGroup" }
      end.to_set(&:name)
      return groups if groups.empty?

      classes = outlines.select { _1.kind == "class" }.to_set { _1.name.delete_prefix("::") }
      return Set.new if Specs.written_again?(definitions, texts, classes) || Specs.opened_apart?(definitions)
      return Set.new if ClosedWorld.constants_given(texts.values, ["RSpec"]).any?
      # Hooks can extract an example's block and run it again with
      # another self, even when describe and it have their usual bodies.
      return Set.new if texts.each_value.any? { _1.include?("example_block") }
      return Set.new if ClosedWorld.defined_names(definitions, texts, %w[describe it]).any?
      return Set.new if %w[it describe].any? { group_override(texts, definitions, _1) }

      groups
    end

    # Count every other process call, even in the same file. Only an
    # immediate statement in the example runs with the group's self.
    #: (String, String, Set[String]) -> Set[Integer]
    def self.mailbox_calls(path, text, groups)
      places = Set.new #: Set[Integer]
      return places if groups.empty? || !path.start_with?("spec/") || !text.include?("process")

      Trees.of(text).value.statements.body.each do |group|
        next unless group.is_a?(Prism::CallNode) && group.name == :describe && ["RSpec", "::RSpec"].include?(group.receiver&.slice)
        line = Specs.opening(group)
        next unless line && groups.include?(Specs.name(path, line))
        block = group.block
        next unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)

        block.body.body.each do |example|
          next unless example.is_a?(Prism::CallNode) && example.name == :it && !example.receiver
          body = example.block
          next unless body.is_a?(Prism::BlockNode) && body.body.is_a?(Prism::StatementsNode)

          body.body.body.each do |statement|
            call = statement.is_a?(Prism::LocalVariableWriteNode) ? statement.value : statement
            next unless call.is_a?(Prism::CallNode) && call.name == :process && !call.receiver && !call.block

            places << call.location.start_offset
          end
        end
      end
      places
    end

    # A helper inherited from the outer group still runs on an instance
    # of the innermost group. Its methods and memoized helpers, and those
    # of modules mixed into it, can answer before the library does.
    #: (Hash[String, String], Array[Redefined::Definition], String) -> String?
    def self.group_override(texts, definitions, name)
      places = definitions.select { ClosedWorld.gives?(_1, name) }
      modules = places.flat_map { _1.owners || [] }.map { _1.split("::").last }.to_set
      texts.each do |path, text|
        shared = text.match?(/\b(?:shared_context|shared_examples(?:_for)?|\w*ExampleGroup)\b/)
        next unless shared || text.include?("configure") || Specs::GROUPS.any? { text.include?(_1) }

        nodes = Trees.nodes(Trees.of(text).value)
        if shared || nodes.any? { Specs.group?(_1) }
          return path if places.any? { _1.path == path } || (shared && Outline.spelled_in(text, [name]).any?)
          return path if nodes.any? do |node|
            next false unless node.is_a?(Prism::CallNode) && Specs::LETS.include?(node.name.to_s)

            argument = node.arguments&.arguments&.first or next false
            literal = CollectionFlow.literal_name(argument)
            literal.nil? || literal.to_s == name
          end
        end
        next if modules.empty?

        nodes.each do |node|
          next unless node.is_a?(Prism::CallNode) && %i[include prepend extend].include?(node.name)

          return path if node.arguments&.arguments&.any? { modules.include?(Specs.constant(_1)&.split("::")&.last) }
        end
      end
      nil
    end

    # A list can lose elements between its creation and a later read.
    # Only unpacking it immediately, with the result of the assignment
    # discarded, makes every position safe. A dynamic count can select
    # any overload, so it rules out every fixed length.
    #: (Hash[String, String], String) -> Hash[String, String]
    def self.kept_factory_lists(texts, name)
      found = {} #: Hash[String, String]
      texts.each do |path, text|
        next unless text.include?(name) || Outline.hides_name?(text)

        nodes = Trees.nodes(Trees.of(text).value)
        direct = Set.new #: Set[Prism::Node]
        nodes.each do |node|
          next unless node.is_a?(Prism::StatementsNode)

          node.body.each_cons(2) do |statement, _|
            next unless statement

            direct << statement
            next unless statement.is_a?(Prism::MultiWriteNode) && !statement.rest && statement.rights.empty?
            next unless statement.lefts.all? { _1.is_a?(Prism::LocalVariableTargetNode) }

            direct << statement.value
          end
        end
        nodes.each do |node|
          if node.is_a?(Prism::CallNode)
            next unless node.name.to_s == name && !direct.include?(node)
            next if node.block.is_a?(Prism::BlockNode)

            first = node.arguments&.arguments&.first
            label = case first
                    when Prism::SymbolNode then first.unescaped
                    when Prism::StringNode then first.unescaped
                    end
            label = "*" unless label && label.match?(/\A[a-zA-Z_]\w*\z/)
            count = node.arguments&.arguments&.at(1) unless first.is_a?(Prism::SplatNode)
            sizes = count.is_a?(Prism::IntegerNode) ? [count.value.to_i] : [1, 2, 3, 4]
          elsif (node.is_a?(Prism::DefNode) && node.name.to_s == name) || Outline.spelled(node) == name
            # An override can return a shorter list or keep the result
            # of super, including when Ruby forwards the arguments.
            label = "*"
            sizes = [1, 2, 3, 4]
          else
            next
          end
          sizes.each { |size| found["FactoryBot #{name} keeps #{label} #{size}"] ||= path }
        end
      end
      found
    end

    # A list sends its singular strategy to the receiver. RSpec can
    # replace either method or send itself in a nested example group.
    #: (Hash[String, String], Array[Redefined::Definition], String) -> String?
    def self.factory_group_override(texts, definitions, list)
      [list.delete_suffix("_list"), list, "send"].each do |name|
        path = group_override(texts, definitions, name)
        return path if path
      end
      nil
    end

    # The words that take a type away wherever a text of the app spells
    # them. `CachingKeyGenerator.new(own).generate_key(salt)` gives what
    # `own` gives, so that type holds only for the generators that the
    # library makes, and a text that names the class may make one. Both
    # its keys and the application's generators lie in a table that a
    # variable holds, so a text that names the variable may fill it.
    # Rails.env is made with a class that a text which names it may replace,
    # or give another `new`.
    SPELLED = {
      "ActiveSupport::CachingKeyGenerator#generate_key" => /\bCachingKeyGenerator\b|@(?:cache_keys|key_generator)\b/,
      "Rails::Application#key_generator" => /@key_generators\b/,
      # Tests can install nearer constants or put a method ahead of the
      # matcher host after boot. A shared context can supply it to every
      # group, and ExampleGroup can define it directly.
      "RSpec::Matchers#expect" => /\b(?:(?:Value|Block)?ExpectationTarget|UndefinedValue|ExampleGroup|include_context|shared_context|shared_examples(?:_for)?)\b/,
      # A test can install a nearer constant after the application boots.
      "Capybara::DSL#page" => /
        \b(?:const_set|autoload)\b
        # RSpec takes a full name and Rails takes a module and a symbol.
        # Only a literal naming a different constant is harmless here.
        | \bstub_const\b (?! \s* \(? \s* (?:
            ["'] (?:(?!Capybara\b)[A-Z]\w*::)* (?!Capybara\b)[A-Z]\w* ["']
          | (?:[A-Z]\w*::)* [A-Z]\w* \s*,\s* :(?!Capybara\b)[A-Z]\w*
        ) \s*, )
        | \b(?:class|module)\s+(?:::)?(?:\w+\s*::\s*)*Capybara\b
        | \bCapybara\b(?:\s|\\\n|\#[^\n]*\n)*(?:[,)]|in\b|\|\|=|&&=|=(?!=))
        | (?<!:)[:'"]Capybara\b
        | \bCapybara\s*::\s*DSL\s*(?:\.|::|&\.)
        | \b(?:capybara_specified_session|current_session|session_pool|specified_session)\b
      /x,
      "Rails::<<self#env" => /\bEnvironmentInquirer\b/
    }.freeze #: Hash[String, Regexp]

    # A configuration that code makes by itself holds the root it was given,
    # or none. A text says the class with its namespace, or by its last name
    # inside of Rails or of a class below Rails' own. The comments of a new
    # application's config/application.rb hold that word, so the tree says
    # whether it is a constant.
    CONFIGURATION_READERS = ["Rails::Engine::Configuration#root", "Rails::<<self#root"].freeze #: Array[String]
    CONFIGURATIONS = /\b(?:Engine|Application)::Configuration\b/ #: Regexp
    IN_RAILS = /\b(?:module|class)\s+(?:::)?Rails\b|\bRails::(?:Application|Engine)\b/ #: Regexp

    # @rbs text: String
    #: (String) -> bool
    def self.configures?(text)
      return true if text.match?(CONFIGURATIONS)
      return false unless text.include?("Configuration") && text.match?(IN_RAILS)

      text.match?(/\bclass\s+Configuration\b/) || !Prism.parse_success?(text) || Outline.references(text).any? { _1.path == "Configuration" }
    end

    # The methods whose name is a word of many an option, as `env: "test"`,
    # so spelling it says nothing. replaced_readers asks who takes the name.
    COMMON_WORDS = ["Rails::<<self#env", "Capybara::DSL#page", "ActionDispatch::Response#headers", "ActionController::Metal#headers"].freeze #: Array[String]

    # The readers of a request's cookie jar, which lies in the request and
    # not in a variable that their own defs read (JarWrites).
    JAR_READERS = ["ActionController::Cookies#cookies", "ActionView::Helpers::ControllerHelper#cookies", "ActionController::Base::HelperMethods#cookies"].freeze #: Array[String]

    # The writers that Ruby cannot run without an argument, as a mailer's
    # `process(method_name, *args)`: the def of each type's owner, as the
    # booted app reports it, asks for one. So `parser.process` writes no
    # mailer, whatever parser holds. A text that defines the name again and
    # calls super may give the argument itself, and takes the name out.
    # @rbs writers: Array[String]
    # @rbs typed: Array[Contracts::Member]
    # @rbs texts: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Array[Contracts::Member], Array[String], Facts) -> Set[String]
    def needing_writers(writers, typed, texts, facts)
      outside = facts.outside.to_a.to_h { [_1.namespace.name, _1.namespace] }
      writers.select do |writer|
        owners = typed.select { _1.writers.include?(writer) }.map(&:owner).uniq
        asked = owners.all? do |owner|
          method = outside[owner]&.defined_methods&.find { !_1.singleton && _1.name == writer }
          method&.parameters&.any? { _1.kind == "req" }
        end
        asked && texts.none? { Outline.super_from?(_1, writer) }
      end.to_set
    end

    # Whether the class, or a superclass of it the facts hold, has a method
    # of the name on itself.
    # @rbs space: Facts::Namespace
    # @rbs name: String
    # @rbs spaces: Hash[String, Facts::Namespace]
    #: (Facts::Namespace, String, Hash[String, Facts::Namespace]) -> bool
    def answers_itself?(space, name, spaces)
      seen = Set.new #: Set[Facts::Namespace]
      each = space #: Facts::Namespace?
      while each && seen.add?(each)
        return true if [*each.defined_methods, *each.generated_methods].any? { _1.singleton && _1.name == name }

        each = spaces[each.superclass]
      end
      false
    end

    # Whether the texts show all that a module gives a class that takes it,
    # by its name as a text writes it at a place: the name is written outside
    # every class and module, or from the root, since a body may hold another
    # module of it; every text that opens the module makes it one; it mixes in
    # and extends nothing, as a hook of what it extends may mix in more; the
    # booted app holds it with no other method; and no text gives the name to
    # another one, or a name that it does not spell. A module that goes into it
    # later is asked for by itself.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> ^(String, String, Integer) -> bool
    def modules_shown(texts, facts)
      last = ->(name) { name.split("::").last.to_s } #: ^(String) -> String
      ours = nil #: Hash[String, Array[Outline::Namespace]]?
      named = known_classes(facts).first.group_by { |name, _| last.(name) }
      given = {} #: Hash[String, bool]
      lambda do |written, path, offset|
        next false unless written.start_with?("::") || ClosedWorld.outside_bodies?(texts.fetch(path), offset)

        full = written.delete_prefix("::")
        named_here = ours ||= texts.values.flat_map { Outline.of(_1, hooks: HOOKS) }.group_by { _1.name.delete_prefix("::") }
        shown = named_here[full] || [] #: Array[Outline::Namespace]
        next false unless shown.any? && shown.all? { _1.kind == "module" && _1.includes.empty? && _1.extends.empty? }
        next false if given.fetch(full) { given[full] = ClosedWorld.constants_given(texts.values, full.split("::")).any? }

        methods = shown.flat_map(&:defined_methods).map { [_1.name, _1.singleton] } #: Array[[String, bool]]
        booted = (named[last.(full)] || []).filter_map { |name, one| one if name == full } #: Array[Facts::Namespace]
        booted.any? && booted.all? do |one|
          one.includes.empty? && one.prepends.empty? && one.extends.empty? && one.defined_methods.all? { methods.include?([_1.name, _1.singleton]) }
        end
      end
    end

    # Whether a definition in a file that the check leaves out, such as a test
    # or a Rake task, is on classes that have nothing to do with the owners of
    # a member's methods: the booted app gives every ancestor of each class of
    # that last name, none of them an owner, no owner stands on such a class,
    # and no text gives its name to another one, or puts it below another parent
    # than the booted app does. A module that a text opens may go into any
    # class later, so only what is on its own object is elsewhere.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> ^(Redefined::Definition, Array[String]) -> bool
    def defined_elsewhere(texts, facts)
      last = ->(name) { name.split("::").last.to_s } #: ^(String) -> String
      named, settled = known_classes(facts)
      held = [*named.keys, *settled.keys].uniq.group_by(&last)
      opened = texts.values.flat_map { Outline.of(_1, hooks: HOOKS) }.group_by { last.(_1.name) }
      lines = {} #: Hash[String, Set[String]?]
      above = ->(name) { lines.fetch(name) { lines[name] = ancestors_of(name, named, settled, Set.new) } } #: ^(String) -> Set[String]?
      given = {} #: Hash[String, bool]
      lambda do |definition, owners|
        on = definition.owners || [] #: Array[String]
        next false if on.empty? || on.include?(Redefined::ANY)

        reached = owners.map { _1.delete_prefix("::").split("::<<").first.to_s }
        next false if reached.any? { MAKERS.include?(_1) || _1 == "Kernel" }

        beneath = reached.flat_map { [_1, *above.(_1)] }.to_set
        on.all? do |owner|
          name = last.(owner)
          same = held[name] or next false
          spaces = opened[name] || [] #: Array[Outline::Namespace]
          next false if given.fetch(name) { given[name] = ClosedWorld.constants_given(texts.values, [name]).any? }
          next false unless definition.singleton == true || spaces.none? { _1.kind == "module" }
          next false unless spaces.all? { |one| one.superclass.nil? || same.all? { |full| last.(named[full]&.superclass.to_s) == last.(one.superclass&.path.to_s) } }

          same.none? { |full| beneath.include?(full) || (line = above.(full)).nil? || line.intersect?(reached) }
        end
      end
    end

    # The methods whose type rests on the premise of a library's values, and
    # the makers of what such types alone make. A method that a type off the
    # premise needs too is not among them.
    # @rbs contracts: Array[Contracts::Contract]
    #: (Array[Contracts::Contract]) -> Set[String]
    def resting_members(contracts)
      on, off = contracts.partition { _1.assumed.include?(Contracts::LIBRARY_VALUES) }.map { |each| each.flat_map(&:typed) }
      keys = lambda do |members|
        members.flat_map { [_1.method_name, *_1.makes.map { |made| "#{Contracts.factory(made)}#new" }] }.to_set
      end
      keys.(on) - keys.(off)
    end

    # The classes whose instances may be a class.
    MAKERS = %w[Class Module Object BasicObject].freeze #: Array[String]

    # For each name a closed member stands on (Contracts::Member#closed)
    # that the checked code may answer ahead of the library after the boot
    # (ClosedWorld.may_answer_ahead?), the place that may: the first mixin
    # that may run late, or the first definition that may give the name a
    # body. The closed members are a controller's, so a definition whose
    # every owner is a class aside from them (Workspace#aside) answers no
    # call of theirs, on either side: the class-body macros of
    # a model, which Redefined reads as definitions of any name, and a
    # prepend on a library class such as a model's errors do not count.
    # A definition on the object of named classes or modules, as a def of
    # self or a prepend to a singleton class, answers calls on those objects
    # alone, so it does not count for a member that answers instances.
    # On the other side a def on the instances of plain classes, as the `new`
    # action of a controller, answers no call on a class: only an instance of
    # Class or of what is above it is one. A module's def stays, since code
    # may extend a class with it.
    # in_sight says that the member rests on the premise of a library's
    # values: a computed name counts then only where its text spells it.
    # @rbs texts: Hash[String, String]
    # @rbs names: Array[String]
    # @rbs aside: Set[String]
    # @rbs instance: bool
    # @rbs plain: Set[String]
    # @rbs inventory: Array[Redefined::Definition]
    # @rbs late: String?
    # @rbs in_sight: bool
    #: (Hash[String, String], Array[String], Set[String], Array[Redefined::Definition], String?, in_sight: bool, instance: bool, plain: Set[String]) -> Hash[String, String]
    def answered_ahead(texts, names, aside, inventory, late, in_sight:, instance:, plain:)
      return {} if names.empty?

      definitions = inventory.reject do |definition|
        owners = definition.owners #: Array[String]?
        next false unless owners && !owners.empty?
        next true if instance && definition.singleton == true && !owners.include?(Redefined::ANY)
        next true if !instance && definition.singleton == false && owners.all? { plain.include?(_1.delete_prefix("::")) }

        owners.all? { aside.include?(_1.delete_prefix("::")) }
      end
      spelled = Hash.new { |held, path| held[path] = Outline.spelled_names(Trees.of(texts.fetch(path)).value, names).to_set } #: Hash[String, Set[String]]
      found = {} #: Hash[String, String]
      names.each do |name|
        given = definitions.find { |definition| in_sight ? ClosedWorld.gives_in_sight?(definition, name) { spelled[definition.path] } : ClosedWorld.may_define?(texts, name, definitions: [definition]) }
        place = late || ("#{given.path}:#{given.line}" if given)
        found[name] = place if place
      end
      found
    end

    # Whether every object of a class that holds the owner answers the
    # name with the def at the place, a path and a byte offset: no other
    # definition of the texts gives the name, on any class or object; none
    # gives a name the text does not spell to one of those classes; and
    # Rails makes no method of the name on one of them, from a column, an
    # enum, or another macro, that Ruby would look at first. A string or a
    # computed name on an owner that its text does not say is asked for the
    # checked files by the caller (ClosedWorld.replaceable_defs), and for
    # the others the booted app shows what the classes hold.
    # @rbs name: String
    # @rbs place: [String, Integer]
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (String, [String, Integer], Hash[String, String], Facts) -> bool
    def sole_answer?(name, place, texts, facts)
      owner, method = name.delete_prefix("::").split("#", 2)
      return false unless owner && method

      known = @all_definitions
      known = @all_definitions = [texts, Redefined.definitions(texts)] unless known && known[0].equal?(texts)
      holders = facts.namespaces.select { |namespace| above(facts, namespace.name).include?(owner) }.to_set(&:name)
      return false if known[1].any? do |definition|
        next false if [definition.path, definition.offset] == place
        next ClosedWorld.gives?(definition, method) unless definition.names.nil?

        owners = definition.owners
        next false if owners.nil? || owners.empty?

        # The facts hold every attribute of a model, whatever its type is.
        next false if definition.label == "attribute"

        owners.any? { _1 == Redefined::ANY || holders.include?(_1.delete_prefix("::")) }
      end
      return false if facts.namespaces.any? do |namespace|
        namespace.name != owner && holders.include?(namespace.name) && namespace.defined_methods.any? { !_1.singleton && _1.name == method }
      end

      facts.models.none? do |model|
        next false unless holders.include?(model.name)

        # A def on the model itself is ahead of what Rails generates for it.
        given = model.enums.flat_map(&:values)
        given += [*model.attributes, *model.virtual_attributes].map(&:name) + model.aliases.keys + model.associations.map(&:name) unless model.name == owner
        given.any? { |word| method.match?(/(?:\A|_)#{Regexp.escape(word)}(?:\z|[_?!=])/) } ||
          (model.name != owner && model.generated_methods.any? { _1.name == method })
      end
    end

    # The classes and modules that Ruby asks for a method of a class, as the
    # facts name them.
    # @rbs facts: Facts
    # @rbs name: String
    # @rbs found: Set[String]
    #: (Facts, String, ?Set[String]) -> Set[String]
    def above(facts, name, found = Set.new)
      name = name.delete_prefix("::")
      return found unless found.add?(name) && (namespace = facts.namespace(name))

      [*namespace.prepends, *namespace.includes, namespace.superclass].compact.each { above(facts, _1, found) }
      found
    end

    # The names that no constant but a class or a module of the app has: a
    # text writes none of them, nor takes one from a name it does not spell.
    # One that may answer the calls of a collection itself is left out.
    # @rbs code: Assigned::Code
    # @rbs texts: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Assigned::Code, Hash[String, String], Receivers::Hierarchy) -> Set[Symbol]
    def class_constants(code, texts, hierarchy)
      own = code.modules.keys.group_by { _1.split("::").last.to_s }
      names = own.keys.select { |last| own.fetch(last).all? { |name| hierarchy.modules.include?(name) ? unlisted?(hierarchy, [name]) : lone?(hierarchy, name) } }
      (names - ClosedWorld.constants_given(texts.values, names, beside: true)).to_set(&:to_sym)
    end

    # The last names of the constants whose list or table has a type for its
    # elements. The type says that no code changes the value or hands it on
    # (ConstantElements), under the name on any owner.
    # @rbs facts: Facts
    #: (Facts) -> Set[Symbol]
    def kept_lists(facts)
      facts.held_constants.filter_map { |path, type| path.split("::").last&.to_sym if type.match?(LiteralConstants::HOLDING) }.to_set
    end

    # Whether an object of a class is no collection, and gives none to code
    # that takes it apart: each class and module above it is known up to
    # Object or a base class of Rails, and none of them is Enumerable.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs elsewhere: ReplacedCalls
    #: (Receivers::Hierarchy, ReplacedCalls) -> ^(String) -> bool
    def lone_objects(hierarchy, elsewhere)
      return ->(_) { false } if elsewhere.gives?(Widened::TAKING)

      known = {} #: Hash[String, bool]
      lambda do |type|
        name = type.delete_prefix("::")
        known.fetch(name) { known[name] = lone?(hierarchy, name) }
      end
    end

    # The classes of Rails whose objects hold their lists in methods alone.
    BASES = %w[ActiveRecord::Base ActionController::Base ActionMailer::Base ActiveJob::Base].freeze #: Array[String]

    # @rbs hierarchy: Receivers::Hierarchy
    #: (Receivers::Hierarchy, String) -> bool
    def lone?(hierarchy, name)
      above, whole = Receivers.ancestry(hierarchy.parents, name)
      return false unless whole || (above.size > 1 && BASES.include?(above.last))

      unlisted?(hierarchy, above)
    end

    # Whether each module that the classes and modules mix in, also through
    # another, is known, and none is Enumerable.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs names: Array[String]
    #: (Receivers::Hierarchy, Array[String]) -> bool
    def unlisted?(hierarchy, names)
      mixed = names.flat_map { hierarchy.mixins.fetch(_1, []) }.uniq
      mixed.each do |mod|
        return false if mod == "Enumerable" || !hierarchy.modules.include?(mod)

        mixed.concat(hierarchy.mixins.fetch(mod, []) - mixed)
      end
      true
    end

    # The calls that end a path or a request (Assigned::HALTS) which some
    # file of the app, checked or left out, may define again for a
    # controller, so a call of the name may return. A definition on a class
    # aside from every module of Action Controller answers no controller,
    # one on a singleton class answers no instance, unless it stands in a
    # block, which Rails may run on the controller itself, and one that names
    # no method of its own is read where the methods stand
    # (Redefined.told_apart?). raise and fail are Kernel's, which any class
    # may answer ahead, so no class is aside from them.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Set[Symbol]
    def replaced_halts(texts, facts)
      kept = @replaced_halts
      return kept[2] if kept && kept[0].equal?(facts) && kept[1] == texts

      knowing(texts.keys, facts) { halts_replaced(texts, facts) }
    end

    # Whether the rounds found no way into a controller's def of the name but
    # the ones that the booted app and the controller's own defs show, for a
    # type of the variable to stand on the callbacks.
    # @rbs owner: String
    # @rbs name: Symbol
    # @rbs variable: String
    #: (String, Symbol, String) -> bool
    def ways_known?(owner, name, variable) = @written_first&.known_ways?(owner, name, variable) || false

    # Whether something other than a def in a class or a module, such as a
    # define_method, may give a method of the name to a class or to one
    # below it. One on a class beside it does not.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> ^(String, Symbol) -> bool
    def made_elsewhere(texts, facts)
      replaced_halts(texts, facts)
      classes = facts.namespaces.select { _1.kind == "class" }.to_h { [_1.name.delete_prefix("::"), _1.superclass&.delete_prefix("::")] } #: Hash[String, String?]
      lines = Hash.new do |all, name|
        line = [name] #: Array[String]
        line.each { |each| (above = classes[each]) && !line.include?(above) && line << above }
        all[name] = line
      end #: Hash[String, Array[String]]
      lambda do |klass, name|
        klass = klass.delete_prefix("::")
        near = @made.select do |one|
          one.owners.nil? || one.owners.any? do |owner|
            owner = owner.delete_prefix("::")
            !classes.key?(owner) || lines[klass].include?(owner) || lines[owner].include?(klass)
          end
        end
        ClosedWorld.may_define?({}, name.to_s, definitions: near)
      end #: ^(String, Symbol) -> bool
    end

    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Set[Symbol]
    def halts_replaced(texts, facts)
      others, = other_code(texts.keys, facts)
      every = Assigned.run(others).reject { |path, _| path.end_with?(".yml", ".yaml") }.merge(texts)
      trees = every.transform_values { Trees.of(_1).value }
      found = [Set.new, Set.new] #: [Set[String], Set[String]]
      trees.each_value { Redefined.modules_in(_1, nil, found) }
      theirs = library_names(facts) - app_modules(facts)
      modules = found[0].reject { |name| theirs.include?(name) || found[1].include?(name.split("::").last.to_s) }.to_set
      ahead = facts.namespaces.to_h { |namespace| [namespace.name.delete_prefix("::"), namespace.prepends.map { _1.delete_prefix("::") }] }
      lines = ancestries(facts, every)
      held = lines.values.flat_map(&:to_a).uniq.select { _1.start_with?("ActionController::", "AbstractController::") }
      apart = aside(facts, lines, held)
      later = Hash.new { |kept, path| kept[path] = Redefined.run_later(trees.fetch(path)) } #: Hash[String, Array[Range[Integer]]]
      all = Redefined.definitions(every)
      definitions = all.reject do |definition|
        (definition.names && definition.singleton == true && !definition.owners&.include?(Redefined::ANY) && later[definition.path].none? { _1.cover?(definition.offset) }) ||
          Redefined.told_apart?(definition, modules, trees.fetch(definition.path), ahead:)
      end
      answering = definitions.reject { |definition| (owners = definition.owners) && !owners.empty? && owners.all? { apart.include?(_1.delete_prefix("::")) } }
      names = Assigned::HALTS.select { |name| ClosedWorld.may_define?(every, name.to_s, definitions: Assigned::ENDS.include?(name) ? definitions : answering) }.to_set
      # A def of a class body is read where a call reaches it. One in a method
      # or a block may stand on one object, or replace the one that was read.
      inner = Hash.new { |kept, path| kept[path] = Redefined.run_inside(trees.fetch(path)) } #: Hash[String, Array[Range[Integer]]]
      @made = all.reject do |definition|
        calm = inner[definition.path].none? { _1.cover?(definition.offset) }
        next calm if definition.label == "def"

        (calm && definition.names && definition.singleton == true && !definition.owners&.include?(Redefined::ANY)) ||
          Redefined.told_apart?(definition, modules, trees.fetch(definition.path), ahead:)
      end
      @replaced_halts = [facts, texts, names]
      names
    end

    # The classes on which no definition answers a closed member's call
    # ahead of the method it stands on: the models, and each class the facts
    # name whose ancestors, as the facts give them in full, hold none of the
    # modules the members' methods are written in (held). A receiver that
    # reaches such a method has it from a module some class D on its chain
    # mixes in; a class that does not hold that module is above D, and
    # Ruby looks at D's modules first, so a def there, or a module prepended
    # or mixed in there, answers behind it. A class whose ancestors the
    # facts do not settle, a module, and a class the facts do not name are
    # never aside, but the class that the records of Devise send mails with,
    # which may be Devise's own and which the app says all of (RecordMails).
    # The facts hold the mixins as the booted app made them, so
    # where a checked file mixes in a module of Action Controller or
    # Abstract Controller, which may hold one of them, only the models are.
    # @rbs facts: Facts
    # @rbs lines: Hash[String, Set[String]]
    # @rbs held: Array[String]
    #: (Facts, Hash[String, Set[String]], Array[String]) -> Set[String]
    def aside(facts, lines, held)
      held = held.map { _1.delete_prefix("::") }
      mailers = lines.empty? ? {} : (facts.expansions&.fetch(RecordMails::EXPANSION, nil) || []).to_h { [_1.fetch("listed"), _1.fetch("above").split.to_set] } #: Hash[String, Set[String]]
      Set[Redefined::MADE].merge(facts.models.map { _1.name.delete_prefix("::") }).merge(mailers.merge(lines).reject { |_, ancestors| ancestors.intersect?(held) }.keys)
    end

    # The ancestors of each class that may be aside from a closed member
    # (aside), read once for all of the members: they differ only in the
    # modules they hold. Empty where a checked file mixes one of those in.
    # plain holds more of them (plain_classes), and derived the ones that the
    # texts put below another, each with that one (derived_classes).
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    # @rbs plain: Array[String]
    # @rbs derived: Hash[String, String]
    #: (Facts, Hash[String, String], ?Array[String], ?Hash[String, String]) -> Hash[String, Set[String]]
    def ancestries(facts, texts, plain = [], derived = {})
      mixes = /\b(?:include|prepend|extend)\b[^\n]*\b(?:ActionController|AbstractController)::/
      return {} if texts.each_value.any? { mixes.match?(_1) }

      named, settled = known_classes(facts)
      settled_lines = named.select { |_, namespace| namespace.kind == "class" }
                           .filter_map { |name, _| (ancestors = ancestors_of(name, named, settled, Set.new)) && [name, ancestors] }.to_h
      found = plain.to_h { [_1, Set[_1, "Object"]] }.merge(settled_lines)
      derived.each_key do |name|
        below = [] #: Array[String]
        at = name
        while (parent = derived[at]) && !found.key?(at) && !below.include?(at)
          below << at
          at = parent
        end
        above = found[at] || ancestors_of(at, named, settled, Set.new) or next
        below.reverse_each { |each| above = found[each] = above | [each] }
      end
      found
    end

    # The classes that the texts show whole and the booted app does not
    # hold, each with its superclass where the booted app or another text
    # knows that one: a migration, whose `def change` no value but a
    # migration answers. As for a plain class, no text mixes a module into
    # one or may give its name to another class.
    # @rbs shown: Receivers::Hierarchy
    # @rbs facts: Facts
    # @rbs texts: Array[String]
    #: (Receivers::Hierarchy, Facts, Array[String]) -> Hash[String, String]
    def derived_classes(shown, facts, texts)
      named, = known_classes(facts)
      held = facts.namespaces.to_set(&:name)
      found = {} #: Hash[String, String]
      shown.parents.each do |name, parent|
        next if parent.nil? || held.include?(name) || named.key?(name) || !shown.mixins.fetch(name, []).empty?

        # A name with no `::` may stand for another in a namespace.
        above = parent.delete_prefix("::")
        above = facts.indexed.fetch(above, above)
        next unless shown.parents.key?(above) || (named.key?(above) && (above.include?("::") || !name.include?("::")))

        # Nor does the path of one where a body around may inherit its start.
        around = name.split("::")[...-1] || [] #: Array[String]
        spaces = around.each_index.map { |at| around.first(at + 1).join("::") }
        found[name] = above if spaces.all? { shown.mixins.fetch(_1, []).empty? && shown.parents[_1].nil? }
      end
      return found if found.empty?

      mixed = texts.flat_map { Outline.mixed(_1, bases: false, below: false) } #: Array[String]
      # A parent's name may be a second one of another class too, and a text
      # may put a class of the same name below another parent.
      given = ClosedWorld.constants_given(texts, found.to_a.flatten.map { _1.split("::").last.to_s }.uniq)
      # In A::Base an assignment to A can send the lookup to another
      # module. A mention of A alone, as in a route, does not assign it.
      prefixes = found.values.uniq.to_h { |path| [path, path.rpartition("::").first.split("::")] }
      names = prefixes.values.flatten.uniq
      assigned = names.empty? ? [] : ClosedWorld.constants_given(texts, names, beside: true) #: Array[String]
      lines = texts.flat_map { ClosedWorld.class_lines(_1) }.uniq.map(&:first).tally
      found.reject do |name, above|
        last = name.split("::").last.to_s
        mixed.include?(last) || [last, above.split("::").last].any? { given.include?(_1) } || lines.fetch(last, 0) > 1 || prefixes.fetch(above).intersect?(assigned)
      end
    end

    # The classes with nothing between them and Object that the texts show
    # whole and the booted app does not name with its line, as one that a
    # required file of the app makes: a text gives each no superclass, and
    # none mixes a module into it. A name that a text gives another way, by an
    # assignment or a const_set, may be a second name of a class that the app
    # holds, so none of those is one.
    # @rbs shown: Receivers::Hierarchy
    # @rbs texts: Array[String]
    #: (Receivers::Hierarchy, Array[String]) -> Array[String]
    def plain_classes(shown, texts)
      bare = shown.parents.select { |name, parent| parent.nil? && shown.mixins.fetch(name, []).empty? }.keys
      mixed = bare.empty? ? [] : texts.flat_map { Outline.mixed(_1, bases: false) } #: Array[String]
      given = ClosedWorld.constants_given(texts, bare.map { _1.split("::").last.to_s }.uniq) unless bare.empty?
      bare.reject { |name| [*mixed, *given].include?(name.split("::").last) }
    end

    # What the facts say of each class and module: itself, and its
    # ancestors where Ruby's own listed them.
    # @rbs facts: Facts
    #: (Facts) -> [Hash[String, Facts::Namespace], Hash[String, Array[String]]]
    def known_classes(facts)
      named = {} #: Hash[String, Facts::Namespace]
      [*facts.namespaces, *(facts.outside || []).map(&:namespace)].each { named[_1.name.delete_prefix("::")] = _1 }
      settled = {} #: Hash[String, Array[String]]
      facts.patches.each { settled[_1.name.delete_prefix("::")] = _1.ancestors.map { |name| name.delete_prefix("::") } }
      [named, settled]
    end

    # Every ancestor of a class or module, from the patches' ancestors where
    # Ruby's own listed them, else from the facts' superclass and mixins of
    # each one, or nil where one of them is neither.
    # @rbs name: String
    # @rbs named: Hash[String, Facts::Namespace]
    # @rbs settled: Hash[String, Array[String]]
    # @rbs seen: Set[String]
    #: (String, Hash[String, Facts::Namespace], Hash[String, Array[String]], Set[String]) -> Set[String]?
    def ancestors_of(name, named, settled, seen)
      return settled.fetch(name).to_set if settled.key?(name)
      return Set.new unless seen.add?(name)

      namespace = named[name] #: Facts::Namespace?
      return nil unless namespace

      above = [*namespace.includes, *namespace.prepends].map { _1.delete_prefix("::") }
      above << (namespace.superclass&.delete_prefix("::") || "Object") if namespace.kind == "class"
      found = Set[name]
      above.each do |upper|
        more = ancestors_of(upper, named, settled, seen)
        return nil unless more

        found.merge(more)
      end
      found
    end

    # The calls of raise and fail that are surely Ruby's own at run time, as
    # the path, the line, and the column of the name (Raises). An exit that
    # ends with one gives no value. The name comes first, over every file of
    # the app: a method of it on any object may answer a call that the
    # checker names Kernel's, so one definition anywhere holds them all. So
    # does a method of the name that a gem puts on a class it did not make,
    # or gives a module, which the booted app says. Then every object that
    # runs the def around the call has to take the method from Kernel
    # (Signatures::Writer#raising_owners). A definition whose name no text
    # gives is outside what a library's type stands on
    # (Contracts::LIBRARY_VALUES). A method of a library that ends in raise
    # (Raises::LIBRARY) is held to the same question of its name, and the
    # checker says which calls reach it.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    #: (Array[String], Facts, Signatures::Writer) -> Set[[String, Integer, Integer]]
    def raise_ends(checked, facts, writer)
      names, owners, texts, concerns = kernels_raises(checked, facts, writer)
      library = library_raises(checked, facts)
      refusals = library.empty? ? [] : texts.flat_map { |path, text| Raises.bare(text, library).map { |line, column| [path, line, column] } } #: Array[[String, Integer, Integer]]
      refusals.to_set | texts.flat_map do |path, text|
        Raises.calls(text, concerns: concerns).select { names.include?(_1.name) && owners.include?([_1.owner, _1.own ? :singleton : :instance]) }.map { [path, _1.line, _1.column] } #: Array[[String, Integer, Integer]]
      end.to_set
    end

    # Only the read immediately after the guard can forget the old write.
    # Keep the checker's own type. A class test says nothing of elements.
    #: (Hash[String, String], ClassChecks) -> Set[[String, Integer, Integer, Symbol]]
    def checked_returns(texts, checks)
      found = Set.new #: Set[[String, Integer, Integer, Symbol]]
      texts.each do |path, text|
        next unless text.include?("===")

        ClassChecks.below(Trees.of(text).value).each do |node|
          next unless node.is_a?(Prism::DefNode) && (body = node.body).is_a?(Prism::StatementsNode)

          guard, read = body.body.last(2)
          next unless guard.is_a?(Prism::UnlessNode) && ClassChecks.guard?(guard) && read.is_a?(Prism::LocalVariableReadNode)

          test = guard.predicate
          next unless test.is_a?(Prism::CallNode) && test.name == :===

          types = checks.told(path, node, test, true) { |part| part.is_a?(Prism::LocalVariableReadNode) && part.name == read.name }
          next unless types == [["::String"]] || types == [["::Integer"]] || types == [["::Symbol"]]

          found << [path, read.location.start_line, read.location.start_character_column, read.name]
        end
      end
      found
    end

    # The places ("path:line") of the defs whose every way through the body
    # ends in Kernel's raise, one that says a class below answers included.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    #: (Array[String], Facts, Signatures::Writer) -> Array[String]
    def raising_defs(checked, facts, writer)
      names, owners, texts, concerns = kernels_raises(checked, facts, writer)
      return [] unless (BotResults::RAISES - names).empty?

      texts.flat_map do |path, text|
        lines = BotResults.raising(text)
        calls = lines.empty? ? [] : Raises.calls(text, concerns: concerns) #: Array[Raises::Call]
        lines.select { |first, last| (inside = calls.select { _1.line.between?(first, last) }).any? && inside.all? { owners.include?([_1.owner, _1.own ? :singleton : :instance]) } }.map { |first, _| "#{path}:#{first}" }
      end
    end

    # The names of the methods of Raises::LIBRARY that nothing in the app, and
    # no gem on a class it did not make, gives to another method.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> Array[String]
    def library_raises(checked, facts)
      return [] if facts.read_from == "text"

      own = checked.to_h { |path| [path, code_text(path)] }
      names = Raises::LIBRARY.map { _1.split("#").last.to_s }.select { |name| own.each_value.any? { _1.include?(name) } }
      return [] if names.empty?

      Raises.free(other_texts(checked).merge(own), names) - facts.patches.flat_map { _1.defined_methods + _1.library_methods }.map(&:name) - facts.namespaces.flat_map(&:defined_methods).map(&:name)
    end

    # The names of raise and fail that nothing in the app gives to a method,
    # whose methods run only on objects that take them from Kernel, the
    # checked texts, and whether `class_methods` is Rails's in each.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    #: (Array[String], Facts, Signatures::Writer) -> [Array[String], Set[[String, Symbol]], Hash[String, String], bool]
    def kernels_raises(checked, facts, writer)
      # Several rules of one run ask it of the same files.
      key = [checked, facts.object_id, writer.object_id] #: [Array[String], Integer, Integer]
      kept = @kernels_raises
      kept = @kernels_raises = [key, read_kernels_raises(checked, facts, writer)] unless kept && kept.first == key
      kept.last
    end

    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    #: (Array[String], Facts, Signatures::Writer) -> [Array[String], Set[[String, Symbol]], Hash[String, String], bool]
    def read_kernels_raises(checked, facts, writer)
      texts = checked.to_h { |path| [path, code_text(path)] }
      given = facts.patches.flat_map { _1.defined_methods + _1.library_methods }
      given += (facts.outside || []).map(&:namespace).select { _1.kind == "module" }.flat_map(&:defined_methods)
      whole = other_texts(checked).merge(texts)
      names = Raises.free(whole) - given.map(&:name)
      return [names, Set.new, texts, false] if names.empty?

      booted = (facts.namespaces + (facts.outside || []).map(&:namespace)).to_set(&:name)
      lent = facts.read_from == "text" ? nil : Raises.lent(by_own_names(whole), facts.namespaces.to_set(&:name))
      concerns = facts.read_from != "text" && Redefined.definitions(whole).none? { ClosedWorld.gives?(_1, "class_methods") }
      asked = facts.read_from == "text" ? Set.new : facts.namespaces.to_set(&:name)
      [names, writer.raising_owners(booted, Raises.lines(whole), lent, asked: asked), texts, concerns]
    end

    # What each module of the checked files can call on its self
    # (Outline.module_calls), over every file that opens it: nil for a
    # module one of them sends a name it does not spell.
    # @rbs checked: Array[String]
    #: (Array[String]) -> Hash[String, Array[String]?]
    def module_calls(checked)
      found = {} #: Hash[String, Array[String]?]
      checked.select { Project.ruby?(_1) }.sort.each do |path|
        Outline.module_calls(code_text(path)).each do |name, names|
          before = found.fetch(name, [])
          found[name] = before && names && (before + names).uniq
        end
      end
      found
    end

    # The classes and modules of the app as the booted app and the checked
    # files say. The booted app's word stands for what it loaded; a class
    # only a checked file defines takes the superclass every file that
    # writes one agrees on. A class is closed where no checked file gives
    # it a superclass but Object or mixes a module into it from anywhere
    # (Outline.mixed), since then the app's code holds all of its
    # subclasses and mixins.
    # @rbs texts: Array[String]
    # @rbs facts: Facts
    #: (Array[String], Facts) -> Receivers::Hierarchy
    def receivers(texts, facts)
      root = ->(name) { %w[Object BasicObject].include?(name) ? nil : name }
      parents = {} #: Hash[String, String?]
      modules = Set.new #: Set[String]
      mixins = {} #: Hash[String, Array[String]]
      facts.namespaces.each do |space|
        if space.kind == "module"
          modules << space.name
        else
          parents[space.name] = root.(space.superclass)
        end
        mixins[space.name] = space.includes | space.prepends | space.extends
      end
      booted = parents.keys.to_set | modules
      outlines = texts.flat_map { Outline.of(_1, hooks: HOOKS, concerns: plain?) }
      outlines = with_concerns(outlines) if plain?
      names = booted | outlines.map(&:name)
      known = ->(name) { names.include?(name) }
      outlines = InheritedNames.written(outlines, known, Signatures.above_each(facts))
      stated = {} #: Hash[String, Array[String?]]
      outlines.each do |outline|
        next if booted.include?(outline.name)

        if outline.kind == "module"
          modules << outline.name
        else
          (stated[outline.name] ||= []) << Signatures.parent_of(outline, known)&.then { root.(_1) }
        end
        mixins[outline.name] = (mixins.fetch(outline.name, []) | (outline.includes + outline.extends).map { Signatures.resolve(_1, known) })
      end
      stated.each do |name, written|
        named = written.compact.uniq
        parents[name] = named.first if named.size <= 1
      end
      mixed = texts.flat_map { Outline.mixed(_1) }.to_set
      closed = parents.keys.reject { mixed.include?(_1.split("::").last) }.to_set
      # Rails mixes the helpers into a view class of its own for each
      # controller and mailer, not into the controller, so a helper's write
      # lands on a view, and on a controller only where one mixes the
      # helper in itself.
      views = facts.views.to_set { "#{Templates::VIEWS}#{_1.owner}".delete_prefix("::") }
      facts.views.each do |view|
        name = "#{Templates::VIEWS}#{view.owner}".delete_prefix("::")
        mixins[name] = view.helpers.map { _1.delete_prefix("::") }
      end
      # So does a helper's write in a spec that calls it on `helper`.
      if (tested = facts.tested_view)
        views |= [Signatures::TESTED_VIEW]
        mixins[Signatures::TESTED_VIEW] = tested.helpers.map { _1.delete_prefix("::") }
      end
      Receivers.hierarchy(parents:, modules:, mixins:, closed:, views:, lineages: facts.lineages)
    end

    # The hierarchy for the writes of a library's variables, without the
    # classes whose line the texts do not show. `class ActionController::API`
    # with no superclass opens a library's class, whose superclass the facts
    # may give, and a class of Ruby's stands above classes that no text
    # names. A name that a text gives a class with `=` or const_set
    # (`Purchase = Order`) opens that class. The facts hold each library's
    # class that a checked file opens (Reflect); in a file that the check
    # leaves out, a class with no superclass may be anyone's.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs texts: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs facts: Facts
    # @rbs declared: Declarations?
    #: (Receivers::Hierarchy, Hash[String, String], Hash[String, String], Facts, Declarations?) -> Receivers::Hierarchy
    def shown_classes(hierarchy, texts, others, facts, declared)
      booted = facts.namespaces.to_set(&:name)
      libraries = library_parents(facts)
      given = Overrides.given_constants(texts.merge(others)).first
      asked = texts.values.flat_map { Outline.of(_1, hooks: HOOKS) }.to_set(&:name)
      shown = hierarchy.parents.select do |name, parent|
        next true if booted.include?(name)
        next false if name.split("::").any? { given.include?(_1) } || declared&.library?(name)

        libraries.key?(name) || !parent.nil? || asked.include?(name)
      end
      opened = libraries.slice(*shown.keys).reject { |name, _| booted.include?(name) }
      parents = shown.merge(opened)
      hierarchy.with(parents:, below: Receivers.below(parents), closed: hierarchy.closed.select { shown.key?(_1) && !opened.key?(_1) }.to_set)
    end

    # The tag builder as the checked code calls it: an element method for
    # each name, which the skeleton leaves out where a signature declares
    # it. Rails answers each with tag_string(name, content, **options).
    TAG_BUILDER = "ActionView::Helpers::TagHelper::TagBuilder" #: String
    TAG_PARAMETERS = [
      Facts::Parameter.new(kind: "opt", name: "content"), Facts::Parameter.new(kind: "key", name: "escape"),
      Facts::Parameter.new(kind: "keyrest", name: "options"), Facts::Parameter.new(kind: "block", name: "block")
    ].freeze #: Array[Facts::Parameter]

    # The delegations a concern's included block makes on each class the
    # booted app shows including it (Outline.included_delegations), where
    # that class's own methods hold the name, so Ruby defined it on the
    # class, no checked text defines the name on the class itself, no
    # module is prepended to it, no other delegate line makes the name
    # there, and no checked text may define the name inside a block, as a
    # def in another concern's included block does on its includer
    # (Outline.block_names): then the delegate's def is the one Ruby
    # answers with.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs known: Array[Results::Delegation]
    #: (Array[String], Facts, Array[Results::Delegation]) -> Array[Results::Delegation]
    def included_delegations(checked, facts, known)
      texts = checked.to_h { |path| [path, code_text(path)] }
      made = texts.values.flat_map { Outline.included_delegations(_1) }
      return [] if made.empty?

      # The names a block may define on any class, and those an included
      # block defines on the classes that mix its module in. A module the
      # facts do not name may be any class's.
      named = facts.namespaces.to_set { _1.name.delete_prefix("::") }
      anywhere = Set.new #: Set[String]
      mixed = Hash.new { |hash, key| hash[key] = Set.new } #: Hash[String, Set[String]]
      texts.each_value do |text|
        names, by_module, unspelled = Outline.block_names(text)
        return [] if unspelled

        anywhere.merge(names)
        by_module.each { |mixer, defined| named.include?(mixer) ? mixed[mixer].merge(defined) : anywhere.merge(defined) }
      end
      defined = Set.new #: Set[[String, String]]
      texts.each_value do |text|
        Outline.of(text, hooks: HOOKS).each do |namespace|
          namespace.defined_methods.each { |method| defined << [namespace.name.delete_prefix("::"), method.name] unless method.singleton }
        end
      end
      taken = known.to_set { [_1.owner.delete_prefix("::"), _1.name] }
      rows = facts.namespaces.flat_map do |namespace|
        next [] unless namespace.kind == "class" && namespace.prepends.empty?

        own = namespace.defined_methods.reject(&:singleton).to_set(&:name)
        made.filter_map do |concern, name, method, to, allow_nil|
          next unless namespace.includes.include?(concern) && own.include?(name)
          next if defined.include?([namespace.name, name]) || taken.include?([namespace.name, name]) || anywhere.include?(name) || namespace.includes.any? { mixed.fetch(_1.delete_prefix("::"), nil)&.include?(name) }

          Results::Delegation.new(owner: "::#{namespace.name}", name:, method:, to:, allow_nil:)
        end
      end
      # Two concerns that both make a name on one class leave which one
      # Ruby answers with to the order of their includes.
      rows.group_by { [_1.owner, _1.name] }.filter_map { |_, same| same.first if same.size == 1 }
    end

    # The library method that writes the defs of helper_forwards.
    HELPER_METHOD = "AbstractController::Helpers::ClassMethods#helper_method" #: String

    # Each method that Rails' helper_method writes into a controller's or
    # a mailer's HelperMethods module, with the method it calls: the
    # module's def is `controller.send(:name, ...)`, so it returns what the
    # controller's method of the name returns, its own or the one of a
    # concern that it includes. That holds where a shipped
    # contract that forwards helper_method stands; elsewhere each such
    # method is in the second hash, with why it is not followed.
    # @rbs facts: Facts
    #: (Facts) -> [Hash[[String, String], [String, String]], Hash[[String, String], String]]
    def helper_forwards(facts)
      found = {} #: Hash[[String, String], [String, String]]
      facts.views.each do |view|
        owner = view.owner.delete_prefix("::")
        helpers = facts.namespace("#{owner}::HelperMethods") or next
        names = helpers.defined_methods.reject { _1.singleton || helpers.gem_method?(_1) }.map(&:name).to_set
        view.helper_methods.each do |method|
          found[["::#{owner}::HelperMethods", method.name]] = ["::#{definer(facts, owner, method.name) || owner}", method.name] if names.include?(method.name)
        end
      end
      why = Contracts.unforwarded(@contracts, facts.bodies, HELPER_METHOD) or return [found, {}]
      [{}, found.transform_values { why }]
    end

    # The app's class or module whose def an object of the class runs for the
    # name: the class itself, then what it includes, the last included first,
    # then the class above it. nil where a module or a class outside the app
    # stands ahead, since the facts do not hold all of its methods, and where a
    # prepended one does.
    # @rbs facts: Facts
    # @rbs owner: String
    # @rbs name: String
    #: (Facts, String, String) -> String?
    def definer(facts, owner, name)
      space = facts.namespace(owner) or return
      return unless space.prepends.empty?
      return owner if space.defined_methods.any? { !_1.singleton && _1.name == name }

      space.includes.each do |mixin|
        mixed = facts.namespace(mixin) or return
        return unless mixed.prepends.empty?
        return mixin if mixed.defined_methods.any? { !_1.singleton && _1.name == name }
      end
      above = space.superclass or return
      definer(facts, above.delete_prefix("::"), name)
    end

    # Each class method that Active Support writes on a subclass of
    # CurrentAttributes for an instance method the subclass's own files
    # define, with that instance method: the class method calls it once on
    # the class's instance and returns what it returns. That holds where a
    # shipped contract that forwards method_added stands; elsewhere each
    # such method is in the second hash, with why it is not followed. An
    # attribute's reader and writer are left out: attribute writes them,
    # and no contract reads its body.
    # @rbs facts: Facts
    # @rbs checked: Array[String]
    #: (Facts, Array[String]) -> [Hash[[String, String], [String, String]], Hash[[String, String], String]]
    def current_forwards(facts, checked)
      found = {} #: Hash[[String, String], [String, String]]
      facts.namespaces.each do |namespace|
        next unless namespace.kind == "class" && current_attributes?(facts, namespace)

        defined = namespace.defined_methods.reject { _1.singleton || _1.visibility != "public" || namespace.gem_method?(_1) }.map(&:name).to_set
        made = namespace.generated_methods.select(&:singleton).map(&:name)
        made.each { found[["::#{namespace.name}", _1]] = ["::#{namespace.name}", _1] if defined.include?(_1) }
      end
      return [found, {}] if found.empty?

      why = Contracts.unforwarded(@contracts, facts.bodies, Signatures::CURRENT_METHOD_ADDED)
      why ||= "a CurrentAttributes class overrides its instance key and may share its instance with another class" if shared_current(facts, checked.to_h { [_1, code_text(_1)] })
      return [found, {}] unless why

      [{}, found.transform_values { why }]
    end

    # Where two subclasses of CurrentAttributes may share one instance, so
    # that a class method of the one may run the method of the other. Rails
    # caches the instance under name.to_sym, and an override can make either
    # class return the other's value, in either call order. The key or the
    # backing table can also change after the boot.
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    #: (Facts, Hash[String, String]) -> String?
    def shared_current(facts, texts)
      return "the booted app" if (facts.expansions&.fetch("current_instance_keys", nil) || []).empty?

      keyed = facts.namespaces.find do |namespace|
        namespace.kind == "class" && current_attributes?(facts, namespace) &&
          namespace.defined_methods.any? { _1.singleton && %w[name current_instances_key].include?(_1.name) }
      end
      return keyed.name if keyed

      texts.find { |_, text| text.match?(/@current_instances_key\b|\bcurrent_attributes_instances\b|\bcurrent_instances\b/) }&.first
    end

    # Whether the class descends from CurrentAttributes, through the
    # superclasses the facts name.
    # @rbs facts: Facts
    # @rbs namespace: Facts::Namespace
    #: (Facts, Facts::Namespace) -> bool
    def current_attributes?(facts, namespace)
      seen = [] #: Array[String]
      below = namespace.name
      while (above = facts.namespace(below)&.superclass) && !seen.include?(above)
        return true if above == Signatures::CURRENT_ATTRIBUTES

        seen << above
        below = above
      end
      false
    end

    # The file of the rounds alone that declares what raises on nil.
    NIL_SIGNATURE = "_nil.rbs" #: String
    PICK_SIGNATURE = "_picks.rbs" #: String
    RUBY_SIGNATURE = "_ruby.rbs" #: String
    CONVERSION_SIGNATURE = "_conversions.rbs" #: String

    # The file of the rounds alone that declares the mark of the value that
    # each CurrentAttributes reader gives (current_hidden).
    CURRENT_SIGNATURE = "_current.rbs" #: String

    # The whole name of a mark begins with this. A type that still names one
    # after the rounds is written untyped (clear_current).
    CURRENT_PREFIX = "::Sigfactory::_CurrentHeld_" #: String

    # The arms of a reader's type that are nil, not a value class.
    CURRENT_NIL = %w[nil NilClass ::NilClass].freeze #: Array[String]

    # An arm that a mark can go with: one plain class.
    # A class, or a model's record as it is before a save, such as
    # `::Session & ::Session::_Unsaved`, which `create!` gives.
    CURRENT_CLASS = /\A(::[A-Z]\w*(?:::[A-Z]\w*)*)(?: & \1::_Unsaved)?\z/ #: Regexp

    # The hidden signature for the CurrentAttributes readers, and the
    # reader rows marked with it, from the reader decisions
    # (CurrentAttributes.decide). The mark is an interface that asks for
    # nothing, beside the class of the value, so the rounds resolve a call on
    # the value (User#books) to a type that holds no mark, while a direct
    # read of the reader, whose type still names it, is written untyped
    # (clear_current). It is no class below the value's: the checker takes an
    # object of one for no Admin, where `Current.user.is_a?(Admin)` asks.
    # @rbs readers: Array[Results::Decision]
    #: (Array[Results::Decision]) -> [Array[Results::Decision], String]
    def self.current_hidden(readers)
      marks = [] #: Array[String]
      rows = readers.filter_map do |reader|
        type = reader.type or next

        nils, values = Results.arms(type).partition { CURRENT_NIL.include?(_1) } #: [Array[String], Array[String]]
        next unless values.any? && values.all? { _1.match?(CURRENT_CLASS) }

        mark = "#{CURRENT_PREFIX}#{reader.owner.delete_prefix("::").gsub(/[^A-Za-z0-9]/, "_")}_#{reader.name.gsub(/[^A-Za-z0-9]/, "_")}"
        marks << "  interface #{mark.delete_prefix("::Sigfactory::")}\n  end"
        reader.with(type: "(#{[*values.map { "(#{_1} & #{mark})" }, *nils.first(1)].join(" | ")})", reason: nil)
      end
      [rows, marks.empty? ? "" : "module Sigfactory\n#{marks.uniq.join("\n")}\nend\n"]
    end

    # A type with no mark of the rounds in it: a value read from one
    # attribute and written to another is of its class.
    # @rbs type: String
    #: (String) -> String
    def self.current_plain(type)
      return type unless type.include?(CURRENT_PREFIX)

      type.gsub(/\((::[\w:]+(?: & ::[\w:]+::_Unsaved)?) & #{CURRENT_PREFIX}\w+\)/, '\1').gsub(/\(#{CURRENT_PREFIX}\w+ & (::[\w:]+(?: & ::[\w:]+::_Unsaved)?)\)/, '\1').gsub(/ & #{CURRENT_PREFIX}\w+|#{CURRENT_PREFIX}\w+ & /, "")
    end

    # The decisions with a row for each method that a helper module asks its
    # view for and that the app's own helpers answer, under the name of the
    # module's interface: the call gives what one of them gives. The rows of
    # an earlier round are taken out first.
    # @rbs decisions: Results::Decisions
    # @rbs asked: Array[[String, String, Array[String]]] -- each module, the name, and the modules that answer
    #: (Results::Decisions, Array[[String, String, Array[String]]]) -> Results::Decisions
    def self.answering_views(decisions, asked)
      own = decisions.methods.reject { _1.owner.end_with?(Signatures::VIEW_ANSWERS) }
      by_name = own.to_h { [[_1.owner, _1.name, _1.singleton], _1] } #: Hash[[String, String, bool], Results::Decision]
      rows = asked.filter_map do |helper, name, owners|
        type = Results.answered_by(owners, name, by_name) or next
        Results::Decision.new(owner: "::#{helper}#{Signatures::VIEW_ANSWERS}", name:, singleton: false, type:, reason: nil, pure: false, steady: false, takes: nil)
      end
      decisions.with(methods: own + rows)
    end

    # The decisions with every method, variable, and parameter whose type
    # still names a mark of the rounds written untyped: a reader of such
    # an attribute, and a value read straight from one (`@u = Current.user`).
    # A type that reached the value class through a call (`Current.user.books`)
    # holds no mark and stays, which is the whole point of the rule.
    # @rbs decisions: Results::Decisions
    #: (Results::Decisions) -> Results::Decisions
    def self.clear_current(decisions)
      held = ->(type) { !type.nil? && type.include?(CURRENT_PREFIX) } #: ^(String?) -> bool
      why = "a value read straight from a CurrentAttributes attribute, typed only in the rounds" #: String
      decisions.with(
        methods: decisions.methods.map { held.call(_1.type) ? _1.with(type: nil, reason: why, pure: false) : _1 },
        variables: decisions.variables.map { held.call(_1.type) ? _1.with(type: nil, reason: why) : _1 },
        parameters: decisions.parameters.map { held.call(_1.type) ? _1.with(type: nil, reason: why) : _1 },
        blocks: decisions.blocks.reject { |block| block.types.any? { held.call(_1) } },
        interfaces: decisions.interfaces.map { |row| row.with(passes: row.passes.map { current_plain(_1) }) }
      )
    end

    # The variables of the writes whose name the class of the object settles
    # (ClassNamed), by the offset and the lines of the text. A type stands on
    # the ones the last rounds found; a check, which may run no round, takes
    # the booted app's word for each.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs typing: bool
    #: (Hash[String, String], Facts, typing: bool) -> Hash[[Integer, Array[String]], Array[String]]
    def named_sets(texts, facts, typing:)
      found = {} #: Hash[[Integer, Array[String]], Array[String]]
      return found if facts.class_named.empty?

      texts.each do |path, text|
        ClassNamed.writes(text).each do |write|
          names = typing ? @class_named[[path, write.offset]] : facts.class_named.find { _1.owner == write.owner && _1.wording == write.wording }&.names
          (found[[write.offset, text.lines]] ||= []).concat(names.values) if names
        end
      end
      found
    end

    # Whether a call of a name on nil raises whatever runs, as the checked
    # texts and the others leave it (NilCalls): never where no boot says what
    # nil has. It asks no list of the modules that code mixes in later, so a
    # name that any module defines counts as one that nil may answer.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs texts: Hash[String, String]
    # @rbs others: Hash[String, String]
    # @rbs project: Project | ScarpProject
    #: (Facts, Declarations, Hash[String, String], Hash[String, String], Project | ScarpProject) -> ^(String) -> bool
    def raising(facts, declared, texts, others, project)
      calls = nil #: NilCalls?
      asked = false
      lambda do |name|
        unless asked
          held = @raising_calls
          held = @raising_calls = [texts, others, nil_calls(facts, declared, texts, others, nil, project)] unless held && held[0] == texts && held[1] == others
          calls = held.last
          asked = true
        end
        calls ? calls.raises?(name) : false
      end
    end

    # The place of a definition that may put another body in the place of one
    # that a render runs on its way to a partial (PartialLocals). A class that
    # the booted app holds and that has nothing of Rails above it renders in its own way. A name
    # that no definition spells is asked of the words of the texts there.
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs facts: Facts
    #: (Array[Redefined::Definition], Facts) -> String?
    def replaced_renders(definitions, facts)
      above = Signatures.above_each(facts).transform_keys { _1.delete_prefix("::") }
      classes = facts.namespaces.select { _1.kind == "class" }.to_set { _1.name.delete_prefix("::") }
      found = definitions.find do |each|
        next false unless PartialLocals::ON_THE_WAY.any? { |name| ClosedWorld.gives?(each, name) }

        owners = each.owners
        owners.nil? || !owners.all? { |owner| classes.include?(owner.delete_prefix("::")) && own_way?(owner.delete_prefix("::"), above) }
      end
      "#{found.path}:#{found.line}" if found
    end

    # Whether nothing above the class is known to render, or is unknown.
    # @rbs owner: String
    # @rbs above: Hash[String, Array[String]]
    #: (String, Hash[String, Array[String]]) -> bool
    def own_way?(owner, above)
      seen = Set.new #: Set[String]
      waiting = [owner]
      while (one = waiting.pop)
        next unless seen.add?(one)
        return false if one.match?(/\A(?:Action(?!Cable|Dispatch)|Abstract|Jbuilder|Turbo|ViewComponent)/)

        waiting.concat(above.fetch(one, []).map { _1.delete_prefix("::") })
      end
      true
    end

    # What says which calls raise on nil for a rename tool, where the modules
    # that code mixes in later are counted as the signatures count them.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs texts: Hash[String, String]
    # @rbs project: Project | ScarpProject
    #: (Facts, Declarations, Hash[String, String], Project | ScarpProject) -> NilCalls?
    def nil_calls_for_renames(facts, declared, texts, project)
      others, compiled, uncompiled = other_code(texts.keys, facts)
      apart = others.merge(compiled, uncompiled_code(uncompiled))
      whole = apart.merge(texts)
      boot = ClosedWorld.boot(whole, hooks(facts), Redefined.definitions(whole))
      nil_calls(facts, declared, texts, apart, ClosedWorld.mixed_later(whole, ran: ran(facts), held: booted_names(facts), boot:), project)
    end

    # What says which calls raise on nil, nil where nothing does: only the
    # booted app says every method that nil has.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs texts: Hash[String, String]
    # @rbs apart: Hash[String, String]
    # @rbs mixed: Set[String]?
    # @rbs project: Project | ScarpProject
    #: (Facts, Declarations, Hash[String, String], Hash[String, String], Set[String]?, Project | ScarpProject) -> NilCalls?
    def nil_calls(facts, declared, texts, apart, mixed, project)
      answers = facts.nil_answers or return
      every = apart.merge(texts)
      spaces = facts.namespaces + (facts.outside || []).map(&:namespace) + every.each_value.flat_map { Outline.of(_1, hooks: HOOKS) }
      kinds = (spaces + facts.patches).to_h { [_1.name.delete_prefix("::"), _1.kind] }
      above = facts.patches.find { _1.name.delete_prefix("::") == "NilClass" }&.ancestors || []
      # The booted app says what every def that the boot ran gave nil, one of
      # the checked files too.
      none = {} #: Hash[String, String]
      later = later_definitions(none, every, facts)
      # But the app gives no list of a module's defs, which nil answers once
      # code that runs later mixes the module in, as `NilClass.include(Gone)`
      # in a method does.
      later |= Redefined.definitions(every).select { |each| (each.owners || []).any? { |owner| kinds[owner.delete_prefix("::")] == "module" } }
      operators = NilCalls.unasked(own_signatures + library_signatures(project).filter_map { |path, text| text unless path.to_s.start_with?(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT.to_s) })
      NilCalls.new(answers, above, later, every, mixed, kinds:,
                   declared: ->(name) { NIL_ANCESTORS.any? { declared.answers?(_1, :instance, name) } || !(declared.interfaces_with(name) - operators).empty? }) do |name|
        (declared.module?(name) ? "module" : "class") if declared.declared?(name) && !declared.alias?(name)
      end
    end

    # The type that the rounds give a call on a value with no type, by the
    # name (EveryValue), nothing where no boot says what the names give.
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    # @rbs apart: Hash[String, String]
    # @rbs declared: Declarations
    #: (Facts, Hash[String, String], Hash[String, String], Declarations) -> Hash[String, String]
    def every_value(facts, texts, apart, declared)
      answers = facts.every_answers or return {}
      every = apart.merge(texts)
      none = {} #: Hash[String, String]
      definitions = knowing(texts.keys, facts, declared) { later_definitions(none, every, facts) }
      EveryValue.new(answers, definitions, every, ran(facts), facts.templates, facts.name_definers).names
    end

    # The library method that writes the defs of a delegate line.
    DELEGATE = "Module#delegate" #: String
    # The classes and modules where Ruby looks for a method of nil.
    NIL_ANCESTORS = %w[NilClass Object Kernel BasicObject].freeze #: Array[String]

    # Each method of the names that nil answers, by the signatures the app
    # reads or by what a library defines on nil's classes: a delegate with
    # a nil target calls such a method on nil.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs names: Array[String]
    #: (Facts, Declarations, Array[String]) -> Set[String]
    def nil_answers(facts, declared, names)
      patched = facts.patches.select { NIL_ANCESTORS.include?(_1.name.delete_prefix("::")) }
      mixed = patched.flat_map { _1.includes + _1.prepends }.map { _1.delete_prefix("::") }
      names.select do |name|
        (NIL_ANCESTORS + mixed).any? { declared.answers?(_1, :instance, name) } ||
          patched.any? { |patch| (patch.defined_methods + patch.library_methods).any? { !_1.singleton && _1.name == name } }
      end.to_set
    end

    # The result type sigfactory writes for each reader of a model's
    # columns and singular associations, by owner and name, as Signatures
    # writes it: a belongs_to or has_one reads nil unless the database
    # holds the row to its target. A reader that a signature of the app's
    # declares, that may have another body (Writer#late), or that stays
    # untyped, is left out.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs writer: Signatures::Writer
    #: (Facts, Declarations, Signatures::Writer) -> Hash[[String, String], String]
    def written_readers(facts, declared, writer)
      found = {} #: Hash[[String, String], String]
      facts.models.each do |model|
        owner = "::#{model.name}"
        model.attributes.each do |attribute|
          reads = attribute.reads or next
          next if reads == "untyped"

          found[[owner, attribute.name]] = Signatures.reads_nil?(attribute) ? Signatures.optional(reads) : Signatures.group(reads)
        end
        model.associations.each do |association|
          target = association.model
          next if association.collection || target.nil?

          reads = association.held ? "::#{target}" : "::#{target}?"
          reads = "(::#{target} & #{Signatures.unsaved_interface(target)})?" if writer.pending_association?(model.name, association.name)
          found[[owner, association.name]] = reads
        end
        found.reject! { |(name, method), _| name == owner && (model.replaced.key?(method) || declared.answers?(model.name, :instance, method) || writer.late(model.name, false, method)) }
      end
      found
    end

    # Whether the method is an element method the outlines add to the tag
    # builder (tag_builder), not one a file of the app defines: Rails
    # answers it, so it is no method of the app's to decide a result for.
    # @rbs facts: Facts
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs method: Results::Method
    #: (Facts, Array[Outline::Namespace], Results::Method) -> bool
    def tag_element?(facts, outlines, method)
      return false unless method.owner == "::#{TAG_BUILDER}" && !method.singleton
      return false if facts.namespace(TAG_BUILDER)&.defined_methods&.any? { !_1.singleton && _1.name == method.name }

      outlines.any? { _1.name == TAG_BUILDER && _1.defined_methods.any? { |made| made.name == method.name && made.parameters.equal?(TAG_PARAMETERS) } }
    end

    # @rbs names: Array[String]
    #: (Array[String]) -> Outline::Namespace
    def tag_builder(names)
      Outline::Namespace.new(
        name: TAG_BUILDER, kind: "class", superclass: nil, includes: [], extends: [], constants: [], private_constants: [], record: nil, ran: [], tests: nil,
        defined_methods: names.map { Facts::Method.new(name: _1, singleton: false, visibility: "public", attribute_writer: false, parameters: TAG_PARAMETERS) }
      )
    end

    # Writes the signatures of the facts and the outlines, leaving out what
    # the declarations hold. sigfactory owns sig/sigfactory/, so a file there
    # that they no longer give is removed. Returns the paths it wrote or
    # removed; a file whose text is already right is left untouched.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs decisions: Results::Decisions
    # @rbs written: Hash[String, String]
    # @rbs calls: Hash[String, Array[String]?]?
    # @rbs project: Project? -- the one the rounds read, whose files that no check reads bring no signature
    #: (Facts, Declarations, ?Array[Outline::Namespace], ?Results::Decisions, ?written: Hash[String, String], ?calls: Hash[String, Array[String]?]?, ?project: Project?) -> Array[String]
    def write_signatures(facts, declared, outlines = [], decisions = Results::NONE, written: {}, calls: nil, project: nil)
      files = Signatures.answering_files(Signatures.of(facts, declared, outlines, @contracts, decisions, written:, calls:, hypotheses: @hypotheses), decisions.untyped_answers)
      write_wanted(needed(files, facts, declared, outlines, decisions, written, project))
    end

    # The classes and modules of the app that no text hands to a library
    # (UnsharedObjects), by name and whether the methods are the class's own.
    # @rbs writer: Signatures::Writer
    # @rbs names: Array[Parameters::Name] -- what the checked files and the pages spell
    # @rbs unseen: Hash[String, String]
    # @rbs settled: Hash[[String, Integer], Array[String]] -- what the computed sends of a line can call (SettledSends)
    #: (Signatures::Writer, Facts, Array[Parameters::Name], Hash[String, String], Hash[[String, Integer], Array[String]]) -> Hash[[String, bool], UnsharedObjects::Kept]
    def unshared_objects(writer, facts, names, unseen, settled)
      ruby, templates, rest = code_files
      other = unseen.flat_map { |path, text| Parameters.names_in(path, text) }
      spelled = (names + other).filter_map { _1.name if %w[symbol string run made].include?(_1.how) }.to_set
      # A page of another language than plain ERB is read as what its handler makes
      # of it.
      compiled = (facts.templates || []).filter_map { |page| [page.path, page.code] if page.code && page.handler != "erb" }.to_h #: Hash[String, String]
      # The strings that a class ran as code are in no file (StringBodies).
      every = unseen.merge(ruby, templates, rest, compiled)
      kept, = UnsharedObjects.new(every, spelled, writer.hidden_methods, writer.stood_on, answered: facts.class_answers&.to_set, mixed: writer.own_lineages, settled:).of(writer.kept_families)
      kept.flat_map do |family, found|
        family.names.flat_map { |name| (found.objects ? [true, false] : [true]).map { |own| [["::#{name}", own], found] } }
      end.to_h
    end

    # The class that `self` is where a method of the app passes it on
    # (SelfArguments).
    # @rbs texts: Hash[String, String]
    # @rbs defs: Hash[String, Array[Needs::Method]]
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs iterators: Array[String] -- the ones no text of the app defines
    # @rbs macros: Hash[String, bool] -- the callback macros no text of the app defines
    # @rbs carried: Set[String]? -- the defs that may run on an object without their module, nil for any
    #: (Hash[String, String], Hash[String, Array[Needs::Method]], Facts, Declarations, Array[Outline::Namespace], Array[String], Hash[String, bool], Set[String]?) -> Hash[[String, Integer, String], SelfArguments::Passed?]
    def passed_selves(texts, defs, facts, declared, outlines, iterators, macros, carried)
      kinds = (facts.namespaces + outlines).group_by { _1.name.delete_prefix("::") }.transform_values { |rows| rows.map(&:kind).uniq }
      owners = {} #: Hash[[String, Integer], String]
      defs.each do |key, found|
        owner = key[/\A::([\w:]+)[#.]/, 1]
        # Every object of the app is an Object, which says nothing.
        next if owner.nil? || owner == "Object"

        type = if key.delete_prefix("::#{owner}").start_with?(".") then "singleton(::#{owner})"
               # No text says what an object of a generic class holds.
               elsif declared.type_params(owner).empty? && (kinds[owner] == ["class"] || (kinds[owner] == ["module"] && carried&.include?(key[/[^#]+\z/].to_s) == false)) then "::#{owner}"
               end
        found.each { owners[[_1.path, _1.node.location.start_offset]] = type } if type
      end
      classes = kinds.filter_map { |name, found| name if found == ["class"] && declared.type_params(name).empty? }.to_set
      SelfArguments.of(texts, owners, iterators, classes: classes, macros: macros)
    end

    # The signature files that stay when the rounds are over. A class of a
    # file that no check reads, or one of a library that only such files
    # name, stays where a signature of the app's names it (NeededFiles). A
    # class that such a file opens beside the app's own, as a script opens
    # Object with each def at its top, is written as the app alone gives it.
    # @rbs files: Hash[String, String]
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs decisions: Results::Decisions
    # @rbs written: Hash[String, String]
    # @rbs project: Project?
    #: (Hash[String, String], Facts, Declarations, Array[Outline::Namespace], Results::Decisions, Hash[String, String], Project?) -> Hash[String, String]
    def needed(files, facts, declared, outlines, decisions, written, project)
      silent = project&.only_read
      return files if project.nil? || silent.nil? || silent.empty?

      checked = project.checked_files.reject { silent.include?(_1) }
      own = self.outlines(facts, checked)
      names = own.to_set(&:name)
      # Prose spells the names of classes too.
      read = other_texts(silent.to_a).reject { |path, _| path.end_with?(".md") }.values + facts.templates.filter_map { |template| template.code || Inputs.text(File.join(@root, template.path)) }
      spelled = read.flat_map { _1.scan(/[A-Z]\w*/) }.to_set
      named, outside = (facts.outside || []).map { _1.namespace.name }.partition { |name| spelled.include?(name.split("::").last.to_s) }
      # A class of an initializer that the checked code names is there too.
      apart = outlines.map(&:name).reject { names.include?(_1) || facts.namespace(_1) } - named
      beside = (apart | outside) - facts.patches.map(&:name)
      taken = (names.to_a + facts.namespaces.map(&:name) + facts.models.map(&:name) + facts.patches.map(&:name) + facts.untyped_constants).to_set { Signatures.path_of(_1) }
      places = beside.to_h { [_1, Signatures.path_of(_1)] }.reject { |_, path| taken.include?(path) } #: Hash[String, String]
      # A check reads a `.rb` file with tasks in it as a Rake file.
      places["Sigfactory::RakeMain"] = Signatures::RAKE_PATH unless tasks?(checked)
      files = files.reject { |path, _| path.start_with?("#{Signatures::TESTS_PATH}/") } unless facts.check_tests
      by_name = own.group_by(&:name)
      opened = outlines.group_by(&:name).reject { |name, rows| places.key?(name) || rows == by_name[name] }.keys.to_set { Signatures.path_of(_1) }
      unless opened.empty?
        alone = Signatures.of(facts, declared, own, @contracts, decisions, written:, calls: module_calls(checked))
        files = files.filter_map { |path, text| opened.include?(path) ? ([path, alone.fetch(path)] if alone.key?(path)) : [path, text] }.to_h
      end
      # A check says in a module which classes hold it, and an initializer
      # that no check reads may name one of a library.
      selves = [false, true].flat_map { |typed| Signatures.module_selves(facts, declared, own, @contracts, typed:).values }
      selves += Signatures.mixed_helpers(facts, declared, own, @contracts).first.flat_map(&:holders)
      _known, self_of, instance_of = Signatures.known(facts, declared, own, @contracts, written: -> { files[Signatures::ROUTE_PARAMETERS_PATH] })
      selves += facts.namespaces.select { _1.kind == "module" }.map(&:name).uniq.flat_map { [self_of.call(_1), instance_of.call(_1)] }.compact
      hooks = facts.load_hooks.map(&:name)
      ran = checked.select { _1.end_with?(".rb") }.flat_map { File.binread(File.join(@root, _1)).scan(/\bon_load\W+(\w+)/).flatten }.to_set
      selves += hooks.select { ran.include?(_1) }.filter_map { instance_of.call("#{Implements::ON_LOAD}#{_1}>") }
      NeededFiles.of(files, places, selves)
    end

    # Writes the generated signature files that changed, removes ones no
    # longer wanted, and returns every path touched. It looks at every file
    # first, so it changes nothing where one of them is a person's.
    # @rbs files: Hash[String, String]
    #: (Hash[String, String]) -> Array[String]
    def write_wanted(files)
      wanted = files.transform_keys { File.join(SIGNATURES, _1) }
      changed = wanted.reject { |path, text| (held = held_text(path)) && ours!(path, held, text) == text }
      gone = written_signatures - wanted.keys
      gone.each { |path| ours!(path, held_text(path).to_s) }
      changed.each do |path, text|
        full = File.join(@root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, text)
      end
      gone.each { |path| File.delete(File.join(@root, path)) }
      remove_empty_directories
      (changed.keys + gone).sort
    end

    # sigfactory's signature files that say what an association may hold in
    # memory, as a check reads them (KeptInMemory).
    # @rbs facts: Facts
    # @rbs written: Hash[String, String]
    #: (Facts, Hash[String, String]) -> Hash[String, String]
    def loaded_signatures(facts, written)
      held = Signatures.loaded_reads(facts, written)
      return {} if held.empty? && Signatures.memory_associations(written).empty?

      written_signatures.filter_map { |path| (text = KeptInMemory.loaded(held_text(path).to_s, held)) && [path, text] }.to_h
    end

    # The first signature file that differs from what the facts and the
    # outlines give, that is missing, or that they no longer give.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs decisions: Results::Decisions
    # @rbs written: Hash[String, String]
    # @rbs calls: Hash[String, Array[String]?]?
    # @rbs project: Project? -- the one the rounds read, whose files that no check reads bring no signature
    #: (Facts, Declarations, ?Array[Outline::Namespace], ?Results::Decisions, ?written: Hash[String, String], ?calls: Hash[String, Array[String]?]?, ?project: Project?) -> String?
    def stale_signature(facts, declared, outlines = [], decisions = Results::NONE, written: {}, calls: nil, project: nil)
      files = Signatures.answering_files(Signatures.of(facts, declared, outlines, @contracts, decisions, written:, calls:, hypotheses: @hypotheses), decisions.untyped_answers)
      wanted = needed(files, facts, declared, outlines, decisions, written, project).transform_keys { File.join(SIGNATURES, _1) }
      (wanted.keys | written_signatures).sort.find do |path|
        full = File.join(@root, path)
        !File.file?(full) || File.read(full, encoding: "UTF-8") != wanted[path]
      end
    end

    # Runs the block, which may write the signatures, and gives the first
    # file it left otherwise than it was. Where there is one, or the block
    # raises, every file is put back.
    #: () { () -> void } -> String?
    def holding_signatures
      texts = -> { written_signatures.to_h { [_1, File.binread(File.join(@root, _1))] } } #: ^() -> Hash[String, String]
      before = texts.call
      held = false #: bool
      begin
        yield
        after = texts.call
        stale = (before.keys | after.keys).sort.find { before[_1] != after[_1] }
        held = stale.nil?
        stale
      ensure
        put_back(before) unless held
      end
    end

    # @rbs before: Hash[String, String]
    #: (Hash[String, String]) -> void
    def put_back(before)
      (written_signatures - before.keys).each { File.delete(File.join(@root, _1)) }
      before.each do |path, text|
        full = File.join(@root, path)
        next if File.file?(full) && File.binread(full) == text

        FileUtils.mkdir_p(File.dirname(full))
        File.binwrite(full, text)
      end
      remove_empty_directories
    end

    # The most rounds of writing and checking before sigfactory stops
    # looking for types that no longer change. A round that only gives types
    # where there were none counts for nothing here: the end of a long chain
    # of calls is one round away for each of its links (Results.grew?).
    ROUNDS = 12 #: Integer

    # How often the rounds ask which reads a guard keeps from a nil.
    GUARD_ASKS = 5 #: Integer

    # The most rounds that run while each only adds classes to the types
    # there are (Results.grown?).
    LONGEST = 60 #: Integer

    # The calls whose block Ruby runs once, in the module that the call
    # names: ActiveSupport::Concern#class_methods evaluates its block one
    # time in the concern's ClassMethods module, so a def written there has
    # one body, as a def in the module would.
    RUNS_ONCE = %w[ActiveSupport::Concern#class_methods].freeze #: Array[String]

    # The places ("path:line") of the defs in a block whose class is there
    # only once the block ran: a class that the block opens and that no
    # other text of the app opens, writes, or names in a const_set, and no
    # library holds. An object of the class then answers with that def
    # alone, however often the block runs, as it does a def outside a block.
    # A class that is there without its block is left out: until the block
    # runs, or where it never does, what stands above the class answers.
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    # @rbs declared: Declarations
    #: (Array[String], Facts, Declarations) -> Array[String]
    def made_in_blocks(checked, facts, declared)
      texts = checked.to_h { |path| [path, Inputs.text(File.join(@root, path))] }
      found = texts.flat_map { |path, text| Outline.opened_in_blocks(text).map { |line, names| [path, line, names] } } #: Array[[String, Integer, Array[String]]]
      return [] if found.empty?

      every = other_texts(checked).merge(texts)
      opened = every.each_value.flat_map { Outline.opened(_1) }.tally
      # A Struct or Data of the app's own may answer the call that makes a class.
      return [] if opened.key?(nil) || opened.key?("Struct") || opened.key?("Data")

      held = (facts.outside || []).map { _1.namespace.name }.to_set | facts.patches.map(&:name)
      found.filter_map do |path, line, names|
        last = names.last.to_s.split("::").last.to_s
        # A string that an eval runs opens a class as a statement does.
        statement = /\b(?:class|module)\s+(?:::)?(?:\w+::)*#{Regexp.escape(last)}\b/
        next unless opened[last] == 1 && every.each_value.sum { _1.scan(statement).size } <= 1

        "#{path}:#{line}" if names.none? { held.include?(_1) || declared.declared?(_1) }
      end
    end

    # What the rounds wrote, when the facts turn types from bodies on.
    Settled = Data.define(
      :decisions, #: Results::Decisions
      :rounds, #: Integer
      :touched, #: Array[String]
      :bounded #: bool
    )

    # Research, for the derivation of a gem: the instance variables that
    # code outside Ruby writes, from the JSON file SIGFACTORY_FOREIGN_IVARS
    # names ({"names" => {"@x" => place}, "all" => reason or null}). A C
    # extension writes them with rb_ivar_set, which the checker never
    # sees, so a type made of the Ruby writes alone would be too narrow.
    # The extension does not say on which class it writes, so a name
    # counts on every owner, and "all" (a write whose name the search
    # could not read) leaves every variable untyped.
    # @rbs variables: Array[Results::Variable]
    #: (Array[Results::Variable]) -> Array[Results::Variable]
    def foreign_writes(variables)
      path = ENV["SIGFACTORY_FOREIGN_IVARS"]
      return variables if path.nil? || path.empty?

      foreign = @foreign ||= begin
        data = JSON.parse(File.read(path, encoding: "UTF-8")) #: Hash[String, untyped]
        written = data["names"] || {} #: Hash[String, untyped]
        pair = [written.to_h { [_1.to_s, _2.to_s] }, data["all"]&.to_s] #: [Hash[String, String], String?]
        pair
      end
      names = foreign[0]
      all = foreign[1]
      variables.map do |variable|
        place = names[variable.name]
        reason = if all
                   "#{all}, so sigfactory leaves it untyped"
                 elsif place
                   "the gem's extension writes #{variable.name} at #{place}, which the checker does not read, so sigfactory leaves it untyped"
                 end
        reason && variable.type ? variable.with(type: nil, reason: reason) : variable
      end
    end

    # The checker reads no write of instance_variable_set, and the call may
    # be on any object, so a variable such a call names gets no type on any
    # class, and a call whose name the text does not give leaves every
    # variable untyped (Outline.variable_sets).
    # @rbs variables: Array[Results::Variable]
    # A call on self in a class's def (Outline.own_variable_sets) reaches
    # the class and the classes that share its objects (related) alone.
    # by names what makes the writes, for the reason.
    # @rbs sets: [Hash[String, String], String?, Hash[[String, String?], String]]
    # @rbs related: Hash[String, Array[String]]
    # With a hierarchy, one in a module's def reaches the classes that mix the
    # module in, and one whose name the text does not give (nil) reaches each
    # variable of those objects (Receivers.shared?).
    # A class that neither the booted app nor a checked text defines has no
    # place in the hierarchy; its writes reach the classes of its name.
    # @rbs by: String
    # @rbs hierarchy: Receivers::Hierarchy?
    # @rbs unread: Set[[String, String]]
    #: (Array[Results::Variable], [Hash[String, String], String?, Hash[[String, String?], String]], ?Hash[String, Array[String]], ?by: String, ?hierarchy: Receivers::Hierarchy?, ?unread: Set[[String, String]]) -> Array[Results::Variable]
    def self.set_writes(variables, sets, related = {}, by: "instance_variable_set", hierarchy: nil, unread: Set.new)
      names, all, own = sets
      lands = {} #: Hash[[String, String], bool]
      variables.map do |variable|
        family = [variable.owner, *related.fetch(variable.owner, [])]
        place = all || names[variable.name] || family.filter_map { own[[_1, variable.name]] || (own[[_1, nil]] unless hierarchy) }.first #: String?
        any = false
        if place.nil? && hierarchy && variable.type
          found = own.find do |(owner, name), _|
            next false unless name.nil? || (name == variable.name && !unread.include?([owner, name]))

            pair = [variable.owner, owner] #: [String, String]
            lands.fetch(pair) { lands[pair] = Receivers.lands?(hierarchy, variable.owner.delete_prefix("::"), owner.delete_prefix("::")) }
          end
          place = found&.last
          any = !found.nil? && found.first.last.nil?
        end
        next variable unless place && variable.type

        what = all || any ? "a call at #{place} #{WRITES_ANY}" : "#{by} at #{place} writes #{variable.name}"
        variable.with(type: nil, reason: "#{what} on an object the checker does not follow, so sigfactory leaves it untyped")
      end
    end

    # The label of a send of a name that the text does not give.
    SENDS_ANY = /\A\w+ of a computed name\z/ #: Regexp

    # Whether a text holds the name of a maker of writers, or a part of one, as
    # a value: `[[Order, :attr_writer, :note]].each { |on, make, name| ... }`.
    # @rbs text: String
    #: (String) -> bool
    def self.spells_maker?(text)
      return false unless text.scrub.include?("attr_")

      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.scrub.include?("attr_") && node.unescaped != "attr_reader"
      end
    end

    # The attribute writers that no outline shows, as variable_sets gives the
    # writes by a name: `attr_accessor(*FIELDS)` may make a writer of any
    # variable of its class, and `Order.attr_writer :note` stands outside the
    # class. A variable of nil stands for any. attributes are the writers that
    # the outlines show. Where the boot ran the call, the facts name the
    # writers it made.
    # @rbs texts: Hash[String, String]
    # @rbs attributes: Array[[String, String]]
    # @rbs facts: Facts
    # @rbs ran: ^(Redefined::Definition) -> bool
    #: (Hash[String, String], Array[[String, String]], Facts, ^(Redefined::Definition) -> bool) -> [Hash[String, String], String?, Hash[[String, String?], String]]
    def self.made_writers(texts, attributes, facts, ran)
      names = {} #: Hash[String, String]
      all = nil #: String?
      own = {} #: Hash[[String, String?], String]
      shown = attributes.to_set
      spelled = texts.each_value.any? { spells_maker?(_1) }
      Redefined.definitions(texts).each do |definition|
        # `Order.send(made, :note)` may be `Order.attr_writer(:note)`. With
        # neither a class nor a name in the text it is most often a call of a
        # record's own method, unless a text holds the maker's name as a value.
        sent = definition.label.match?(SENDS_ANY) && (definition.names || definition.owners || spelled)
        next if definition.singleton || !(sent || %w[attr_writer attr_accessor].include?(definition.label))

        place = "#{definition.path}:#{definition.line}"
        variables = definition.names&.filter_map { |name| name.is_a?(Regexp) ? nil : (name.end_with?("=") ? "@#{name.delete_suffix("=")}" : next) } || [nil] #: Array[String?]
        variables = [nil] if definition.names&.any?(Regexp)
        (definition.owners || [nil]).product(variables).each do |owner, variable|
          if owner.nil?
            variable ? names[variable] ||= place : all ||= place
            next
          end
          owner = "::#{owner.delete_prefix("::")}"
          made = variable.nil? && ran.(definition) ? facts.namespaces.select { "::#{_1.name}" == owner }.flat_map(&:defined_methods).filter_map { "@#{_1.name.delete_suffix("=")}" if !_1.singleton && _1.name.match?(/\w=\z/) } : [variable]
          made.each { |each| own[[owner, each]] ||= place unless shown.include?([owner, each.to_s]) }
        end
      end
      [names, all, own]
    end

    # What a call does that leaves every variable untyped, as a reason says
    # it after the place.
    WRITES_ANY = "may write any instance variable by a name the text does not give" #: String

    # The place that holds each variable back which would have a type
    # without it, by the variable's class and name: one line of code can
    # hold every variable of an app, and a report that names each variable
    # as a cause of its own hides that line.
    # @rbs variables: Array[Results::Variable]
    #: (Array[Results::Variable]) -> Hash[[String, String], String]
    def self.held_by(variables)
      held = {} #: Hash[[String, String], String]
      variables.each do |variable|
        place = variable.reason.to_s[/\Aa call at (\S+) #{WRITES_ANY}/o, 1]
        held[[variable.owner.delete_prefix("::"), variable.name]] = place if place
      end
      held
    end

    # What to change in each line that lets YAML build any class
    # (Loaders.safer), where the rounds count such a line.
    # @rbs checked: Array[String]
    #: (Array[String]) -> Hash[String, String]
    def safer_loads(checked)
      ruby = checked.select { Project.ruby?(_1) }
      Loaders.safer(Assigned.run(left_out(ruby)).merge(ruby.to_h { [_1, code_text(_1)] }))
    end

    # What to do at a place that holds variables back, nil where no change of
    # the line alone would free them. Every such line has to go, so the fix
    # names the others.
    # @rbs place: String
    # @rbs safer: Hash[String, String]
    #: (String, Hash[String, String]) -> String?
    def self.freed_by(place, safer)
      instead = safer[place] or return
      others = safer.keys - [place]
      "YAML may build an object of any class there: write #{instead}, " \
        "with permitted_classes for the library classes in the data, such as Date, and aliases: true where it has aliases" \
        "#{"; #{others.join(", ")} #{others.size == 1 ? "needs" : "need"} the same" unless others.empty?}"
    end

    # The models whose records Active Job gives back as a record of their
    # class: the Global ID locator asks the class for them, so a model with
    # one of those methods of the app's own, on itself, on a superclass of
    # the app's, or from a module that one of them extends, is left out.
    # Each comes with the last names of those classes and modules.
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, Set[String]]
    def self.found_records(facts)
      namespaces = facts.namespaces.to_h { [_1.name, _1] }
      found = {} #: Hash[String, Set[String]]
      facts.models.each do |model|
        lineage = [] #: Array[Facts::Namespace]
        name = model.name.delete_prefix("::")
        while (space = namespaces.fetch(name, nil)) && !lineage.include?(space)
          lineage << space
          name = space.superclass.to_s
        end
        extended = lineage.flat_map(&:extends).filter_map { namespaces.fetch(_1, nil) }
        own = lineage.any? { |space| space.defined_methods.any? { _1.singleton && LOCATES.include?(_1.name) } } ||
              extended.any? { |space| space.defined_methods.any? { !_1.singleton && LOCATES.include?(_1.name) } }
        found["::#{model.name.delete_prefix("::")}"] = [*lineage, *extended].to_set { _1.name.split("::").last.to_s } unless own
      end
      found
    end

    # What a Global ID locator calls on a model's class.
    LOCATES = Performed::FINDS #: Array[String]

    # The methods that code outside Ruby gives a class of Ruby's own, as
    # "Array#sum", and the name of a class that some module is prepended to,
    # whose methods come first whatever their names.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def self.core_held(facts)
      facts.patches.each_with_object(Set.new) do |patch, held|
        name = patch.name.delete_prefix("::")
        held << name unless patch.prepends.empty?
        (patch.library_methods + patch.defined_methods).each { held << "#{name}#{_1.singleton ? "." : "#"}#{_1.name}" }
      end
    end

    # The hierarchy with the library classes and modules that the booted app
    # shows mixing in a module (Facts#patches) as its hosts too, so a module
    # of the app that lands on a library class is seen to land where the
    # hierarchy cannot count its paths (Results.one_path?).
    #
    # A library class is counted as a class of the hierarchy, with the app's
    # modules its patch mixes in, where it is the only class or module among
    # its booted ancestors whose patch reaches a module of the app. Its
    # library signature mixes in no module of the app, so its patch's mixins
    # are every path RBS can take from it to one, and the paths are counted
    # as for a class of the app. Where another patched ancestor reaches one,
    # its library signature may add a path the hierarchy does not hold, and
    # the class stays unknown, as before.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs facts: Facts
    #: (Receivers::Hierarchy, Facts) -> Receivers::Hierarchy
    def self.patched(hierarchy, facts)
      hosts = hierarchy.hosts.transform_values(&:dup)
      patches = [*facts.patches, *facts.test_patches]
      mixed = patches.to_h { |patch| [patch.name.delete_prefix("::"), (patch.includes | patch.extends | patch.prepends).map { _1.delete_prefix("::") }] }
      mixed.each { |name, modules| modules.each { (hosts[_1] ||= []) << name } }
      # The patches whose mixins reach a module of the app, through another
      # patched library module too.
      reaching = Set.new #: Set[String]
      loop do
        found = mixed.keys.select { |name| !reaching.include?(name) && mixed.fetch(name).any? { hierarchy.modules.include?(_1) || reaching.include?(_1) } }
        break if found.empty?

        reaching.merge(found)
      end
      parents = hierarchy.parents.dup
      mixins = hierarchy.mixins.dup
      patches.each do |patch|
        name = patch.name.delete_prefix("::")
        next unless patch.kind == "class" && !patch.ruby && reaching.include?(name) && !parents.key?(name) && !hierarchy.modules.include?(name)

        others = patch.ancestors.map { _1.delete_prefix("::") }.select { _1 != name && reaching.include?(_1) }
        own = mixed.fetch(name)
        next unless others.empty? && own.none? { reaching.include?(_1) }

        parents[name] = nil
        mixins[name] = own.select { hierarchy.modules.include?(_1) }
      end
      hierarchy.with(hosts:, parents:, below: Receivers.below(parents), mixins:)
    end

    # The modules mixed in, each path that no module of the app ends with
    # cut to its last name where a module has that one: `Till::Keeps` may be
    # the Keeps that an ancestor of Till holds.
    # @rbs mixins: Array[[String?, String]]
    # @rbs modules: Set[String]
    #: (Array[[String?, String]], Set[String]) -> Array[[String?, String]]
    def self.held_mixins(mixins, modules)
      ends = ->(path) { modules.any? { "::#{_1}".end_with?("::#{path}") } } #: ^(String) -> bool
      mixins.map do |path, place|
        bare = path&.delete_prefix("::")
        last = bare&.split("::")&.last
        [bare && last && bare != last && !ends.call(bare) && ends.call(last) ? last : path, place]
      end
    end

    # A module's def that a text mixes in where no static mixin says so
    # (Outline.dynamic_mixins) writes its variables on an object of any
    # class, so a variable such a module writes gets no type on any class.
    # A mixin whose module the text does not give counts every module.
    # An attribute writer of the module (writers) writes there too.
    # @rbs variables: Array[Results::Variable]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs mixins: Array[[String?, String]]
    # @rbs modules: Array[String]
    # @rbs writers: Array[[String, String]]
    #: (Array[Results::Variable], Array[Results::Assignment], Array[[String?, String]], Array[String], ?writers: Array[[String, String]]) -> Array[Results::Variable]
    def self.mixed_writes(variables, assignments, mixins, modules, writers: [])
      return variables if mixins.empty?

      within = modules.to_set
      reached = {} #: Hash[String, String]
      written = assignments.map { [_1.owner.to_s, _1.name] } #: Array[[String, String]]
      (written | writers).each do |owner, name|
        next if owner.empty?

        place = mixins.find do |mixed, _|
          mixed ? "::#{owner.delete_prefix("::")}".end_with?("::#{mixed.delete_prefix("::")}") : within.include?(owner)
        end&.last
        reached[name] ||= "#{owner} at #{place}" if place
      end
      variables.map do |variable|
        found = reached[variable.name]
        next variable unless found && variable.type

        variable.with(type: nil, reason: "#{found.sub(" at ", ", mixed in at ")}, writes #{variable.name} on an object no static mixin names, so sigfactory leaves it untyped")
      end
    end

    # Whose methods every object has. A def at the top of a file is Object's.
    IN_EVERY_OBJECT = %w[Object BasicObject Kernel].freeze #: Array[String]

    # The modules that libraries of Ruby itself mix into Object. The facts of
    # a plain project name none of them, since no boot saw the mixin.
    RUBY_MIXES_IN = %w[PP::ObjectMixin JSON::GeneratorMethods JSON::Ext::Generator::GeneratorMethods::Object JSON::Generator::GeneratorMethods::Object].freeze #: Array[String]

    # The classes and modules whose methods run on an object of any class:
    # those three, and what the texts or the boot mix into one. library says
    # of a name whether the signatures of a library declare it: no text shows
    # where a library mixes in a module of its own, as Ruby's pp gives
    # PP::ObjectMixin to Object, so one that the texts open counts too.
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs facts: Facts
    # @rbs library: ^(String) -> bool
    #: (Receivers::Hierarchy, Facts, ^(String) -> bool) -> Set[String]
    def self.on_every_object(hierarchy, facts, library)
      booted = facts.patches.select { IN_EVERY_OBJECT.include?(_1.name.delete_prefix("::")) }.flat_map(&:ancestors)
      found = IN_EVERY_OBJECT + RUBY_MIXES_IN + booted.map { _1.delete_prefix("::") } + hierarchy.modules.select(&library)
      found.each { |name| found.concat(hierarchy.mixins.fetch(name, []).map { _1.delete_prefix("::") } - found) }
      found.to_set { "::#{_1}" }
    end

    # The writes by a name of set_writes, with those on self that a method of
    # every object makes counted on every class.
    # @rbs sets: [Hash[String, String], String?, Hash[[String, String?], String]]
    # @rbs every: Set[String]
    #: ([Hash[String, String], String?, Hash[[String, String?], String]], Set[String]) -> [Hash[String, String], String?, Hash[[String, String?], String]]
    def self.with_every(sets, every)
      names, all, own = sets
      names = names.dup
      own.each do |(owner, name), place|
        next unless every.include?(owner)

        name ? names[name] ||= place : all ||= place
      end
      [names, all, own]
    end

    # The variables that a method of every object writes, each with the place,
    # in the form of set_writes. The checker gives such a write to the owner
    # of the method, which no class names as its parent. A write outside every
    # def is on the class, or on the program's own object, alone.
    # @rbs assignments: Array[Results::Assignment]
    # @rbs attributes: Array[[String, String]]
    # @rbs every: Set[String]
    #: (Array[Results::Assignment], Array[[String, String]], Set[String]) -> [Hash[String, String], String?, Hash[[String, String?], String]]
    def self.written_by_every(assignments, attributes, every)
      names = {} #: Hash[String, String]
      assignments.each do |write|
        owner = write.owner.to_s
        names[write.name] ||= "#{write.path}:#{write.line}" if write.within && (owner.empty? || every.include?(owner))
      end
      attributes.each { |owner, name| names[name] ||= "an attribute writer of #{owner}" if every.include?(owner) }
      [names, nil, {}]
    end

    # Action Controller's respond_to (Contracts#keeps_self).
    RESPOND_TO = "ActionController::MimeResponds#respond_to"
    # The classes and modules that answer a call on the collector.
    COLLECTOR = /\A(?:Object|Kernel|BasicObject|(?:Action|Abstract)Controller\b.*)\z/ #: Regexp
    # The methods of the library it runs an arm through.
    COLLECTING = %w[respond_to negotiate_format response custom].freeze #: Array[String]

    # The controllers whose
    # `respond_to` blocks write on the controller, as Action Controller
    # runs them with `call`. Only where the shipped contract that says so
    # stands, and no text defines `respond_to` or the collector's `custom`
    # or `response` by any way, since such a definition could run the
    # blocks with another self.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Set[String]
    def responders(texts, facts)
      none = Set.new #: Set[String]
      return none if Contracts.unkept(@contracts, facts.bodies, RESPOND_TO)
      return none if %w[respond_to custom response].any? { Workspace.replaces?(texts, _1) }

      facts.controllers.to_set { _1.name.delete_prefix("::") }
    end

    # Whether a definition of the texts may answer the name in place of a
    # library's own method. A prepend counts for the names its module defines
    # alone.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    #: (Hash[String, String], String) -> bool
    def self.replaces?(texts, name) = ClosedWorld.may_replace?(texts, name)

    # The mixers of each text that the booted app ran and shows the hosts of,
    # by path (Outline.boot_mixers). One in a file the boot did not load, or
    # in a part of one that it may have left out, may run later. With them,
    # where the name stands that a send which mixes in nothing takes, and
    # RSpec's matchers of the name, `expect(page).to include(title)`.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Hash[String, Set[Integer]]
    def shown_mixers(texts, facts)
      booted = ran(facts)
      held = booted_names(facts)
      boot = ClosedWorld.boot(texts, hooks(facts), Redefined.definitions(texts))
      expected = HandedModules.expects?(texts, boot)
      texts.to_h do |path, text|
        found = booted.include?(path) ? Outline.boot_mixers(text, held) : Set.new #: Set[Integer]
        unless found.empty?
          skipped = ClosedWorld.skipped(text, boot)
          found = found.reject { |offset| skipped.any? { _1.cover?(offset) } }.to_set
        end
        found |= HandedModules.matchers(Trees.parse(text).value).map { _1.location.start_offset } if expected && ClosedWorld.spec?(path)
        # A send whose every name the callers write, none of them a mixer's.
        [path, found | GivenNames.names_in(path, text).reject { |_, names| names.any? { Outline::MIXING.include?(_1.to_sym) } }.keys]
      end
    end

    # The methods of the app's classes and modules that the booted app holds
    # and a file it ran defines, so the class statement around such a def
    # opened the class or module of that name.
    # @rbs facts: Facts
    #: (Facts) -> Set[[String, String]]
    def self.held_defs(facts)
      facts.namespaces.flat_map { |space| space.defined_methods.reject(&:singleton).map { ["::#{space.name.delete_prefix("::")}", _1.name] } }.to_set #: Set[[String, String]]
    end

    # Whether the app may put another method of a name in the place of the
    # one an action's `respond_to` runs through (FormatArms), nil where it
    # may for the methods every arm runs through, so no arm is read. A
    # definition on a class that no controller inherits from reaches none.
    # One that ran at boot counts for the collector alone: the facts say
    # that the booted app holds Rails' own `respond_to`, and nothing of the
    # collector.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs late: Array[Redefined::Definition]
    # @rbs every: Array[Redefined::Definition]
    #: (Hash[String, String], Facts, Array[Redefined::Definition], Array[Redefined::Definition]) -> (^(Symbol) -> bool)?
    def displaced_arms(texts, facts, late, every)
      return if Contracts.unkept(@contracts, facts.bodies, RESPOND_TO)

      spaces = [*facts.namespaces, *(facts.outside || []).map(&:namespace)]
      controllers = facts.controllers.to_set { _1.name.delete_prefix("::") }
      above = spaces.select { controllers.include?(_1.name) }.filter_map { _1.superclass&.delete_prefix("::") }
      apart = spaces.select { _1.kind == "class" && !_1.name.match?(/\A(?:Action|Abstract)Controller\b/) }.map(&:name).to_set - controllers - above
      reaching = late.reject { |each| each.owners&.all? { apart.include?(_1.delete_prefix("::")) } }
      reaching += (every - late).select { |each| !Redefined::READ_APART.include?(each.label) && (each.owners.nil? || each.owners.any? { COLLECTOR.match?(_1.delete_prefix("::")) }) }
      return if COLLECTING.any? { ClosedWorld.may_define?(texts, _1, definitions: reaching) }

      ->(name) { ClosedWorld.may_define?(texts, name.to_s, definitions: reaching) }
    end

    # The variables of each write whose name the method computes from the
    # name of its object's class (ClassNamed), by the path and the offset:
    # for each class, the one the booted app gives. None where the booted app
    # does not hold a class that the texts put below the method's owner, or
    # where a text may give one of the calls another body after the boot.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs late: Array[Redefined::Definition]
    # @rbs booted: Set[String]
    # @rbs hosted: Receivers::Hierarchy -- hierarchy, with each module open that unseen code may take
    #: (Hash[String, String], Facts, Receivers::Hierarchy, Array[Redefined::Definition], Set[String], Receivers::Hierarchy) -> Hash[[String, Integer], Hash[String, String]]
    def self.class_named(texts, facts, hierarchy, late, booted, hosted)
      return {} if facts.class_named.empty?

      kinds = facts.namespaces.to_h { [_1.name, _1.kind] }
      # A module's def of a call's name may come to a class or a string by a
      # mixin that runs later.
      definitions = Redefined.definitions(texts)
      lent = definitions.select { |each| each.owners&.any? { kinds[_1.delete_prefix("::")] == "module" } }
      aliases = texts.each_value.map { ClassNamed.aliases(_1) }.reduce(Set.new, :|) #: Set[String]
      values = association_holders(facts, hosted, definitions)
      pages = facts.templates.filter_map { |one| [one.path, one.code] if one.code }.to_h #: Hash[String, String]
      shown = ValueCopies.scan(pages.merge(texts), values) do |name|
        rows = facts.namespaces.flat_map(&:defined_methods).select { _1.name == name }
        !rows.empty? && rows.all? { _1.visibility == "private" }
      end
      texts.sort.flat_map do |path, text|
        ClassNamed.writes(text).filter_map do |write|
          row = facts.class_named.find { _1.owner == write.owner && _1.wording == write.wording }
          next if row.nil? || !booted.include?(path)

          hosts = row.names.keys
          below = [write.owner, *hierarchy.hosts.fetch(write.owner, [])].flat_map { [_1, *Receivers.descendants(hierarchy, _1)] }.uniq - [write.owner]
          next unless (below - hosts).empty?

          last = hosts.to_set { _1.split("::").last.to_s }
          next if texts.any? { |at, each| ClassNamed.adds?(each, write.owner.split("::").last.to_s, last, booted: booted.include?(at), aliases:, shown: shown.fetch(at, Set.new)) }
          next if write.calls.intersect?(ClassNamed::INFLECTED) && texts.any? { |at, each| ClassNamed.inflects?(each, booted: booted.include?(at)) }

          names = [*write.calls, "class", *write.through.keys, write.method]
          near = [*CLASS_NAMING, write.owner, *hosts.flat_map { Receivers.ancestry(hierarchy.parents, _1).first }].to_set
          next if late.any? { |each| names.any? { |name| ClosedWorld.gives?(each, name) } && (each.owners.nil? || each.owners.any? { near.include?(_1.delete_prefix("::")) }) }
          next if late.any? { |each| each.names.nil? && each.owners&.any? { near.include?(_1.delete_prefix("::")) } }
          next if lent.any? { |each| each.owners != [write.owner] && each.owners != ["::#{write.owner}"] && names.any? { |name| ClosedWorld.gives?(each, name) } }

          [[path, write.offset], row.names] #: [[String, Integer], Hash[String, String]]
        end
      end.to_h
    end

    # The classes and modules whose objects all hold an association, by its
    # name: the models that the booted app shows with it, and the modules that
    # only those take. A record that an association gives is no class, unless
    # a text gives the name another method.
    # @rbs facts: Facts
    # @rbs hosted: Receivers::Hierarchy
    # @rbs definitions: Array[Redefined::Definition]
    #: (Facts, Receivers::Hierarchy, Array[Redefined::Definition]) -> Hash[String, Set[String]]
    def self.association_holders(facts, hosted, definitions)
      found = {} #: Hash[String, Set[String]]
      facts.models.each { |model| model.associations.each { (found[_1.name] ||= Set.new) << model.name.delete_prefix("::") } }
      found.reject! { |name, _| definitions.any? { ClosedWorld.gives?(_1, name) } }
      takers = hosted.modules.to_h { [_1, Receivers.takers(hosted, _1)] }.compact #: Hash[String, Array[String]]
      found.to_h { |name, models| [name, models | takers.select { |_, classes| classes.all? { models.include?(_1) } }.keys] }
    end

    # What answers the calls that make a name from a class's.
    CLASS_NAMING = %w[String Symbol Class Module Object Kernel BasicObject Comparable ActiveSupport::Inflector].freeze #: Array[String]

    # Each variable the texts write by instance_variable_set, with the first
    # place, and the first place of a call that may write any variable.
    # responders names the controllers whose `respond_to` blocks run on
    # their own self (Outline.responded_blocks).
    # @rbs texts: Hash[String, String]
    # @rbs responders: Set[String]
    # kept names, by path, where the blocks start that run with the self
    # around them (BlockSelf.kept).
    # shown holds the mixers whose hosts the booted app gives (shown_mixers),
    # and held the defs it holds of a file it ran (held_defs), with ran.
    # @rbs kept: Hash[String, Set[Integer]]
    # @rbs shown: Hash[String, Set[Integer]]
    # @rbs held: Set[[String, String]]
    # @rbs ran: Set[String]
    # named gives the variables of the calls whose name the class of the
    # object settles, by the path and the offset (class_named).
    # @rbs named: Hash[[String, Integer], Hash[String, String]]
    #: (Hash[String, String], ?responders: Set[String], ?kept: Hash[String, Set[Integer]], ?shown: Hash[String, Set[Integer]], ?held: Set[[String, String]], ?ran: Set[String], ?named: Hash[[String, Integer], Hash[String, String]]) -> [Hash[String, String], String?, Hash[[String, String?], String]]
    def self.variable_sets(texts, responders: Set.new, kept: {}, shown: {}, held: Set.new, ran: Set.new, named: {})
      # A format method a text defines by any way may run its block with
      # another self.
      formats = responders.empty? ? Set.new : Outline::RESPONSE_FORMATS.reject { replaces?(texts, _1) }.to_set #: Set[String]
      # A core iterator's block writes on the caller's self where no text
      # gives the iterator another body on its class.
      iterators = ClosedWorld.core_answers(texts, Outline::CORE_ITERATORS)
      names = {} #: Hash[String, String]
      any = [] #: Array[String]
      own = {} #: Hash[[String, String?], String]
      settled = {} #: Hash[String, Array[[Hash[String, String], String]]]
      none_kept = Set.new #: Set[Integer]
      unsure = Set.new #: Set[[String, String?]]
      owned = texts.values.map { Loaders.owned(Trees.of(_1).value) }.reduce(Set.new, :|) #: Set[String?]
      texts.sort.each do |path, text|
        Outline.own_variable_sets(text).each do |owner, name, line, offset, method|
          each_named = named[[path, offset]] if name.nil?
          if each_named
            (settled[owner] ||= []) << [each_named, "#{path}:#{line}"]
          else
            own[[owner, name]] ||= "#{path}:#{line}"
          end
          unsure << [owner, name] unless ran.include?(path) && held.include?([owner, method])
        end
        tag = text.lines.index { _1.match?(Loaders::TAG) } if path.end_with?(".yml", ".yaml")
        any << "#{path}:#{tag + 1}" if tag
        Outline.variable_sets(text, iterators:, responders:, formats:, owned:, kept: kept.fetch(path, none_kept), mails: GivenNames.mails_in(path, text)).each do |name, line|
          place = "#{path}:#{line}"
          name ? names[name] ||= place : any << place
        end
      end
      # A class that a constant write may name may be another class, so its
      # writes on self count on every class.
      written = texts.values.flat_map { Outline.constant_writes(_1) }
      # A definition of instance_variable_set, by a def or another way, may
      # send the write elsewhere.
      redefined = replaces?(texts, "instance_variable_set")
      # A module that code mixes in where no static mixin says so may have
      # any host.
      mixed = texts.flat_map { |path, text| Outline.dynamic_mixins(text, known: shown.fetch(path, none_kept)).map(&:first) }.map { _1 && _1.split("::").last }.to_set #: Set[String?]
      elsewhere = lambda do |owner, name|
        parts = owner.delete_prefix("::").split("::")
        redefined || (written.include?(nil) && unsure.include?([owner, name])) || parts.any? { written.include?(_1) } || mixed.include?(nil) || mixed.include?(parts.last)
      end #: ^(String, String?) -> bool
      settled.each do |owner, calls|
        calls.each do |variables, place|
          keys = elsewhere.call(owner, nil) ? [[owner, nil]] : variables.map { |host, name| ["::#{host}", name] } #: Array[[String, String?]]
          keys.each { own[_1] ||= place }
        end
      end
      own.reject! do |(owner, name), place|
        next false unless elsewhere.call(owner, name)

        name ? names[name] ||= place : any << place
        true
      end
      # A load with a safe form is named only where no other line does the
      # same, since what it holds back is free only then.
      safer = any.empty? ? {} : Loaders.safer(texts) #: Hash[String, String]
      [names, any.find { !safer.key?(_1) } || any.first, own]
    end

    # The name of the value that a writer made by attr_writer takes, which
    # Ruby leaves unnamed.
    STORED = "value" #: String

    # Why each writer that stays open does, by its class and the variable.
    # @rbs decisions: Array[Parameters::Decision]
    #: (Array[Parameters::Decision]) -> Hash[[String, String], String]
    def self.open_writers(decisions)
      decisions.reject(&:type).to_h { [[_1.owner, "@#{_1.method.delete_suffix("=")}"], _1.reason.to_s] }
    end

    # The reason of a variable or of a reader that a writer keeps untyped, with
    # why the writer is open.
    # @rbs reason: String?
    # @rbs owner: String
    # @rbs why: Hash[[String, String], String]
    #: (String?, String, Hash[[String, String], String]) -> String?
    def self.with_writer(reason, owner, why)
      return reason if reason.nil? || why.empty?

      writer, name = reason.match(/an attribute writer on (\S+) can store other values in (@\w+), so/)&.captures
      return reason.sub(", so", ": #{why[[writer, name]].to_s[/\A.*?(?=, so sigfactory|\z)/]}, so") if why.key?([writer.to_s, name.to_s])

      name = reason[/\Ait is Ruby's attribute reader of (@\w+), for which sigfactory decides no type,/, 1].to_s
      why.key?([owner, name]) ? "it is Ruby's attribute reader of #{name}, which stays untyped: #{why[[owner, name]]}" : reason
    end

    # The attribute writers that stay open, and what the others store, from
    # the types that the calls of each pass to it: one write of the variable,
    # at the place of the attribute, or none where no call reaches the writer.
    # @rbs decisions: Array[Parameters::Decision]
    # @rbs attributes: Hash[[String, String], [String, Integer]]
    #: (Array[Parameters::Decision], Hash[[String, String], [String, Integer]]) -> [Array[[String, String]], Array[Results::Assignment]]
    def self.stored(decisions, attributes)
      settled = decisions.select { _1.type || _1.reason.to_s.start_with?(Parameters::UNREACHED) }.to_h { [[_1.owner, "@#{_1.method.delete_suffix("=")}"], _1.type] } #: Hash[[String, String], String?]
      writes = settled.filter_map do |(owner, name), type|
        next if type.nil?

        path, line = attributes.fetch([owner, name])
        Results::Assignment.new(path:, line:, owner:, name:, type:, input: nil, within: "#{name.delete_prefix("@")}=", singleton: false, built: false)
      end
      [attributes.keys - settled.keys, writes]
    end

    # The app's files with code that the checker does not read: the ones the
    # check leaves out, and each template, less the ones whose Ruby the
    # checker is given. A template is given as its Ruby where the facts
    # hold it, which tells a call from the text of the page. The strings
    # that a checked class ran as code count too (StringBodies).
    # @rbs project: Project
    # @rbs checked: Array[String]
    # @rbs facts: Facts
    #: (Project, Array[String], Facts) -> Hash[String, String]
    def unread_code(project, checked, facts)
      ruby = facts.templates.filter_map { |template| (code = template.code) && [template.path, code] }.to_h
      strings = @evaluations.empty? ? {} : StringBodies.new(@evaluations).apart(checked.to_h { |path| [path, code_text(path)] }) #: Hash[String, String]
      others = left_out(checked + ruby.keys).merge(by_own_names(strings))
      project.reads_templates? ? others : others.merge(ruby)
    end

    # The names that a file which is no Ruby may call a method by, each with
    # the first path that holds it: a word in the ERB of a config file, which
    # Rails runs, and a name after a dot in any such file, as a line of a
    # schedule or a Procfile writes a call.
    # @rbs read: Array[String]
    #: (Array[String]) -> Hash[String, String]
    def spoken(read)
      _ruby, templates, rest = code_files
      texts = templates.merge(rest).except(*read, *other_texts([]).keys)
      found = {} #: Hash[String, String]
      texts.sort.each do |path, text|
        text = text.scrub
        text.scan(/\.\s*([a-z_]\w*[?!]?)/) { |word,| found[word.to_s] ||= path }
        text.scan(/<%(.*?)%>/m) { |code,| code.to_s.scan(/[a-z_]\w*[?!]?/) { |word| found[word.to_s] ||= path } }
      end
      found
    end

    # Research, for the closed-world rule: each word of the app's files
    # whose calls the rounds do not weigh (templates, and code files the
    # check does not read), with the first path that holds it.
    # @rbs checked: Array[String]
    #: (Array[String]) -> Hash[String, String]
    def closed_world_unread(checked)
      @closed_world_unread ||= begin
        found = {} #: Hash[String, String]
        other_texts(checked).each { |path, text| text.scan(/[a-z_][a-zA-Z0-9_]*[?!]?/) { |word| found[word.to_s] ||= path } }
        found
      end
    end

    # Writes the signatures and asks the checker what types it gives the
    # bodies of the app's own methods and the values written to their
    # instance variables, and the types every call passes to a private
    # method or to new, writes those, and asks again, until a round
    # changes nothing or, after ROUNDS of them, one does more than add a
    # type where there was none. Each type is one the checker
    # accepted the code at over the signatures it read, so the code holds
    # it by construction. settled names the variables that every way into
    # their reads writes first. The decisions of the last run stand in
    # RESULTS with a key of what they depend on, the checked files among
    # them, so a run with nothing changed asks the checker nothing.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs settled: Array[[String, String]]
    # @rbs &check: (Results::Decisions, bool plain, ?bool hints) -> Array[Diagnostic] -- what a check says with the signatures of the decisions, or the checker by itself (plain), with its hints too (hints)
    #: (Project, Facts, Declarations, Array[Outline::Namespace], ?settled: Array[[String, String]], ?guards: (^(Results::Decisions, Hash[String, Set[Integer]]) -> Hash[String, Hash[Integer, [String, String]]])?, ?judged: Declarations?) ?{ (Results::Decisions, bool plain, ?bool hints) -> Array[Diagnostic] } -> Settled
    def settle(project, facts, declared, outlines, settled: [], guards: nil, judged: nil, &check)
      previous = project.signed
      begin
        project.signing(nullable_interfaces(previous, facts, declared, project))
        # What the texts are written out as stands on the same definitions.
        Redefined.from_bodies do
          writing_out(project, facts) do
            knowing(project.checked_files, facts, declared) { rounds(project, facts, declared, outlines, settled:, guards:, judged:, &check) }
          end
        end
      ensure
        project.signing(previous)
      end
    end

    # Nil can satisfy a structural interface. Without an explicit nil the
    # checker discards a reachable branch such as "when nil" in the body.
    # Read these parameters as optional only while inferring results.
    #: (Hash[String, String], Facts, Declarations, Project) -> Hash[String, String]
    def nullable_interfaces(previous, facts, declared, project)
      texts = Declarations.app_files(@root).to_h { |path| [path, previous.fetch(path) { code_text(path) }] }
      return previous unless texts.each_value.any? { _1.match?(/\binterface\s/) } || declared.held_interfaces.any?

      claims = HandLines.claims(texts)
      interfaces = claims.select { _1.parameter == "interface member" && _1.kind == "relation" }
                         .group_by(&:owner).transform_values { _1.map(&:name) }
      arguments = claims.select { _1.kind == "argument" && _1.type.match?(/\A(?:::)?(?:[A-Z]\w*::)*(?:_[A-Z]|[a-z])\w*\z/) }
      return previous if arguments.empty?

      compatible = project.nil_interfaces(interfaces.keys, texts.keys)
      held = declared.held_interfaces.to_h { |names, name| ["::Sigfactory::#{name}", names] }
      # The structural check includes inherited interface members. Only a
      # copied name lacks a declaration in the application's own files.
      answered = nil_answers(facts, declared, held.values.flatten.uniq)
      changes = previous.dup
      arguments.group_by(&:path).each do |path, entries|
        lines = texts.fetch(path).lines
        entries.uniq { [_1.line, _1.column] }.sort_by { [_1.line, _1.column] }.reverse_each do |entry|
          methods = held[entry.type]
          next unless compatible.key?([entry.path, entry.line, entry.column]) ||
                      (methods && methods.all? { answered.include?(_1) })

          line = lines.fetch(entry.line - 1)
          next unless line[entry.column, entry.type.size] == entry.type

          line.insert(entry.column + entry.type.size, "?")
        end
        changes[path] = lines.join if lines.join != texts[path]
      end
      changes
    end

    # The writes with each one in a block that Rails runs on the test told as
    # that of an instance method (BlockSelf.test_writes), where the checker
    # says that the block's call is Rails' own. A list or a hash that such a
    # block may change is left out, since only the defs are read for what
    # they put in one.
    # @rbs assigned: Array[Results::Assignment]
    # @rbs calls: Array[Parameters::Call]
    # @rbs writes: Hash[String, Hash[Integer, BlockSelf::TestWrite]]
    # @rbs places: Set[[String, Integer, String]]
    # @rbs changed: Set[String] -- the variables (BlockSelf.changed)
    #: (Array[Results::Assignment], Array[Parameters::Call], Hash[String, Hash[Integer, BlockSelf::TestWrite]], Set[[String, Integer, String]], Set[String]) -> Array[Results::Assignment]
    def on_tests(assigned, calls, writes, places, changed)
      ran = calls.select { places.include?([_1.path, _1.line, _1.name]) }.group_by { [_1.path, _1.line, _1.name] }.select { |_, rows| BlockSelf.on_test?(rows) }
      assigned.map do |row|
        write = writes.fetch(row.path, nil)&.fetch(row.line, nil)
        row.within.nil? && write && ran.key?([row.path, write.call, write.name]) && !(changed.include?(row.name) && row.type.match?(/[\[{]/)) ? row.with(within: write.name, singleton: false) : row
      end
    end

    attr_reader :inference_round #: Integer?
    attr_reader :core_observations #: Array[CoreObservations::Row]?
    # @rbs @line_observations: Array[CoreObservations::Row]?

    # Scope the extra comparison to one explicit report, even if writing fails.
    #: () { () -> void } -> Array[CoreObservations::Row]
    def with_line_premises
      earlier = @line_observations
      extra = [] #: Array[CoreObservations::Row]
      begin
        @line_observations = extra
        yield
        extra
      ensure
        @line_observations = earlier
      end
    end

    #: (Array[Results::Variable], Array[Results::Decision], Hash[String, String]) ?{ () -> [Facts, Array[Results::Assignment]] } -> void
    def observe_core(variables, methods, texts)
      @core_observations = CoreObservations.collect(variables, methods, texts)
      if (extra = @line_observations)
        extra.replace(CoreObservations.collect(variables, methods, texts, line_premises: true))
      end
    end

    attr_writer :round_progress #: RbsProgress?

    # What the rules said of the written lines in a settle with judged.
    attr_reader :judged #: Leaks::Judged?

    # The methods that a person's signature gives a parameter, as the rules
    # name them.
    #: () -> Set[[String, String]]
    def judged_lines
      texts = Declarations.app_files(@root).to_h { [_1, Inputs.text(File.join(@root, _1))] }
      HandLines.claims(texts).to_set { |one| [one.owner, one.singleton ? "self.#{one.name}" : one.name] }
    end

    # The methods whose type gives a collection that the code may change with
    # no type of sigfactory's own in doubt: the ones a person's signature
    # types, and the readers of columns that hold a list.
    #: (Facts) -> [Hash[Symbol, bool], Set[String]]
    def listed_readers(facts)
      names, full = Declarations.listing(Declarations.app_files(@root).map { Inputs.text(File.join(@root, _1)) })
      facts.models.each do |model|
        model.attributes.each do |attribute|
          type = attribute.reads.to_s
          next unless type.match?(Declarations::LISTED)

          name = attribute.name.to_sym
          names[name] = names.fetch(name, false) || type.match?(Declarations::LISTS)
          full.merge(["", "::_Record", "::_Unsaved"].map { "::#{model.name}#{_1}##{name}" })
        end
      end
      [names, full]
    end

    # The outlines of a plain project with what its concerns do to the
    # classes that include them. A booted app says that itself.
    # @rbs outlines: Array[Outline::Namespace]
    #: (Array[Outline::Namespace]) -> Array[Outline::Namespace]
    def with_concerns(outlines)
      names = outlines.to_set(&:name)
      known = ->(name) { names.include?(name) } #: ^(String) -> bool
      Concerns.applied(InheritedNames.written(outlines, known), known, ->(reference, among) { Signatures.resolve(reference, among) })
    end

    # Yields while the checker and every reader of the app's code here read
    # the methods that the app's own macros make as defs (WrittenOut), and a
    # send by a name of a table as a send of each name (TableSends). What a
    # reader kept of the files as they are goes, before and after. Only a
    # booted app says which method a macro made, and of a model alone.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs &: () -> Settled
    #: (Project, Facts) { () -> Settled } -> Settled
    def writing_out(project, facts, &)
      unless @evaluations == facts.evaluations
        @evaluations = facts.evaluations
        forget_texts
      end
      checked = project.checked_files.select { _1.end_with?(".rb") && File.file?(File.join(@root, _1)) }
      placed = ->(owner, name) { facts.model(owner)&.unsaved&.defined&.fetch(name, nil) } #: ^(String, String) -> Facts::Place?
      others, compiled, uncompiled = other_code(checked, facts)
      # A template's Ruby may yield, which stands in a method alone.
      templates = compiled.transform_values { "def template\n#{_1}\nend" }
      texts = others.merge(templates, uncompiled, uncompiled_code(uncompiled), checked.to_h { [_1, code_text(_1)] })
      written = {} #: Hash[String, String]
      written = WrittenOut.of(texts, facts.library_calls, placed) unless plain?
      # A template stands here as its Ruby, which is not the text of its file.
      written = written.merge(TableSends.of(texts.merge(written)).slice(*checked, *others.keys))
      return yield if written.empty?

      begin
        project.writing_out(@written_out = written)
        forget_texts
        yield
      ensure
        project.writing_out(@written_out = {})
        forget_texts
      end
    end

    # Reads the app's code again when it is asked next.
    #: () -> void
    def forget_texts
      @kernels_raises = @other_texts = @code_texts = @renamed = @closed_world_unread = @known_names = @all_definitions = @code_files = nil
    end

    # A file's text as the rounds read it.
    # @rbs path: String
    #: (String) -> String
    def code_text(path) = @written_out.fetch(path) { Inputs.text(File.join(@root, path)) }

    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs settled: Array[[String, String]]
    # @rbs &check: (Results::Decisions, bool plain, ?bool hints) -> Array[Diagnostic]
    #: (Project, Facts, Declarations, Array[Outline::Namespace], settled: Array[[String, String]], ?guards: (^(Results::Decisions, Hash[String, Set[Integer]]) -> Hash[String, Hash[Integer, [String, String]]])?, ?judged: Declarations?) ?{ (Results::Decisions, bool plain, ?bool hints) -> Array[Diagnostic] } -> Settled
    def rounds(project, facts, declared, outlines, settled:, guards: nil, judged: nil, &check)
      # The rules answer for the written lines too, which only the checker and
      # the files it reads take from sig/ then (Leaks).
      read_by_checker = declared
      declared = judged if judged
      # A plain project's type comments are its author's claims, which the
      # checker takes as given: the rounds read the text without them
      # (Asserted), so a body gives only the type its code gives.
      project.plain_inference(true) if plain?
      project.exact_joins(true)
      project.generic_tails(true)
      checked = project.checked_files.select { Project.ruby?(_1) }
      # Assumption reports neither load nor save the ordinary inference decisions.
      key = decisions_key(project, facts) unless judged
      writes = written_variables(project.checked_files - project.only_read.to_a, facts, declared)
      calls = module_calls(project.checked_files)
      if key && (kept = decisions(key))
        sources_for_check = checked.to_h { |path| [path, code_text(path)] }
        observe_core(kept.variables, kept.methods, by_own_names(sources_for_check))
        return Settled.new(decisions: kept, rounds: 0, touched: write_signatures(facts, declared, outlines, kept, written: writes, calls:, project:), bounded: false)
      end

      writer = Signatures::Writer.new(facts, declared, outlines, @contracts, written: writes, calls:)
      project.raise_ends(raise_ends(checked, facts, writer))
      checked_sources = checked.to_h { |path| [path, code_text(path)] }
      unread = Assigned.run(left_out(checked_sources.keys + facts.templates.map(&:path))).except(*checked_sources.keys, *facts.inputs.files.keys.select { facts.inputs.autoloaded?(_1) && !facts.unloaded.include?(_1) }) #: Hash[String, String]
      sources = Assigned.run(left_out(checked_sources.keys + facts.templates.map(&:path))).merge(checked_sources)
      # What the app may replace or call by name is read as in the files that
      # the check leaves out.
      own_names = by_own_names(sources)
      overrides = Overrides.new(own_names, outlines, facts.namespaces.to_set(&:name), unread:, hooks: HOOKS, pages: page_code(project.checked_files, facts))
      mixing = {} #: Hash[String, Set[String]]
      # The outlines hold what a text mixes in from outside the body too.
      [*sources.each_value.flat_map { Outline.of(_1, hooks: HOOKS) }, *outlines].each { |each| (mixing[each.name] ||= Set.new).merge([*each.includes, *each.extends].map { |one| one.path.split("::").last.to_s }) }
      methods = writer.own_methods(overrides, mixing: mixing).reject { tag_element?(facts, outlines, _1) }
      # A template calls the app's helpers with what its page holds. The
      # rounds read those calls alone: a template gives no result, and its
      # variables have a rule of their own (ViewVariables).
      read_pages = @closed_world && facts.check_templates ? Templates.read(facts, @contracts) + Templates.routes(facts) : [] #: Array[Templates::Read]
      default_values = DefaultValues.new(@closed_world ? checked_sources : {})
      read_there = read_pages + default_values.pages
      project.templating(read_there) unless read_there.empty?
      takers = writer.own_parameters(templates: project.reads_templates?)
      deliveries = writer.own_deliveries if @closed_world
      # What delivers a job or a mail decides for its parameters.
      delivered = deliveries ? (deliveries[:jobs] + deliveries[:mailers]).to_set { [_1.owner, _1.name] } : Set.new #: Set[[String, String]]
      # Rails takes what `tag.div(...)` passes, so it is no method to decide for.
      open_to_all = lambda do |kept|
        writer.own_publics(every: true, templates: project.reads_templates?, kept:).reject { _1.parameters.equal?(TAG_PARAMETERS) || delivered.include?([_1.owner, _1.name]) }
      end #: ^(Set[[String, bool]]) -> Array[Parameters::Method]
      publics = @closed_world ? open_to_all.call(Set.new) : [] #: Array[Parameters::Method]
      written_defs = Needs.new(sources, ->(_, _) { [] }).methods
      literals = Parameters.defaults(written_defs) #: Hash[[String, String, String], String]
      # Research: the premise on a private method's callers (Parameters::SPELLED_CALLERS).
      fitted = ENV["SIGFACTORY_SPELLED_CALLERS"] == "1" ? Parameters.fitted(checked_sources.merge(unread_code(project, checked, facts))) : nil
      unseen = unread_code(project, checked, facts)
      unread_words = @closed_world ? spoken(checked + facts.templates.map(&:path)).merge(Parameters.words(unseen)) : {} #: Hash[String, String]
      entities = facts.namespaces.filter_map do |space|
        space.name.delete_prefix("::") if space.kind == "class" && space.superclass&.delete_prefix("::") == "Grape::Entity"
      end.to_set
      unless entities.empty?
        texts = sources.values + unseen.values
        entities.subtract(ClosedWorld.constants_given(texts, entities.to_a))
      end
      names = checked.flat_map { |path| Parameters.names_in(path, own_names.fetch(path), data: true, entities:) } + unseen.flat_map { |path, text| Parameters.affixes(path, text) }
      # A send by a computed name in a template may run a method of the view,
      # which mixes in each helper, so it counts for every method.
      page_names = read_pages.flat_map { |page| Parameters.names_in(page.path, page.text, data: true) }.map { %w[dynamic public].include?(_1.how) ? _1.with(owner: nil) : _1 }
      lost = DataNames.lost(names + page_names, sources.merge(unseen), plain? ? {} : writer.related_classes(overrides.loose, overrides.unread))
      if lost
        names = DataNames.settled(names, lost)
        page_names = DataNames.settled(page_names, lost)
      end
      said = names + page_names
      modules = writer.own_modules
      related = writer.related_classes(overrides.loose, overrides.unread)
      ancestors = writer.ancestor_classes
      # Each attribute writer, with the first line that spells the attribute.
      attribute_places = {} #: Hash[[String, String], [String, Integer]]
      checked.each do |path|
        text = checked_sources.fetch(path)
        Outline.attribute_writers(text, hooks: HOOKS).each do |owner, name|
          attribute_places[[owner, name]] ||= [path, text.each_line.find_index { _1.match?(/\battr.*\b#{name.delete_prefix("@")}\b/) }.to_i + 1]
        end
      end
      attributes = attribute_places.keys
      generated, publics = publics.partition { writer.stores?(_1) && attribute_places.key?([_1.owner, "@#{_1.name.delete_suffix("=")}"]) }
      generated.map! { _1.with(parameters: [Facts::Parameter.new(kind: "req", name: STORED)]) }
      keyed_writers = nil #: KeyedWriters?
      around = (generated + publics).select { _1.name.end_with?("=") }.to_h do |method|
        holders = method.name.start_with?("self.") ? [] : [method.owner, *method.callers].map { _1.delete_prefix("::") }.uniq #: Array[String]
        [[method.owner, method.name], writer.around(holders)]
      end #: Hash[[String, String], [Array[String], Array[String]]]
      open_writers = ->(methods, calls) { keyed_writers ? keyed_writers.opened(methods, calls, around) : methods } #: ^(Array[Parameters::Method], Array[Parameters::Call]) -> Array[Parameters::Method]
      forwards, unforwarded = helper_forwards(facts)
      class_forwards, class_unforwarded = current_forwards(facts, checked)
      delegations = checked.flat_map do |path|
        Outline.delegations(checked_sources.fetch(path), hooks: HOOKS).map do |owner, name, method, to, allow_nil|
          Results::Delegation.new(owner:, name:, method:, to:, allow_nil:)
        end
      end
      delegations.concat(included_delegations(checked, facts, delegations))
      delegators = facts.library_delegators
      macro_calls = delegators&.any? ? DelegationMacros.calls(checked_sources, delegators, all_texts: sources.merge(unseen)) : [] #: Array[DelegationMacros::Call]
      existing_delegated = delegations.to_set { [_1.owner, _1.name] } #: Set[[String, String]]
      macro_made = DelegationMacros.delegations(macro_calls).reject { existing_delegated.include?([_1.owner, _1.name]) }
      macro_delegations = macro_made.to_set { [_1.owner, _1.name] } #: Set[[String, String]]
      delegations.concat(macro_made)
      undelegated = delegations.all? { macro_delegations.include?([_1.owner, _1.name]) } ? nil : Contracts.unforwarded(@contracts, facts.bodies, DELEGATE)
      nil_methods = nil_answers(facts, declared, delegations.map(&:method).uniq)
      readers_written = written_readers(Signatures.unsettled(facts, writes), declared, writer)
      unless delegations.empty?
        delegation_names = delegations.map(&:method).compact.to_set #: Set[String]
        declared_returns, declared_ambiguous = declared_delegate_results(delegation_names)
        unless declared_returns.empty? && declared_ambiguous.empty?
          (facts.namespaces + outlines).select { _1.kind == "class" }.map { _1.name.delete_prefix("::") }.uniq.each do |klass|
            lineage = writer.lineage_of("::#{klass}")
            model = facts.model(klass)
            delegation_names.each do |mname|
              next if readers_written.key?(["::#{klass}", mname]) || model&.replaced&.key?(mname) || writer.late(klass, false, mname)

              lineage.each do |anc|
                break if declared_ambiguous.include?([anc, mname])

                found = declared_returns[[anc, mname]]
                if found
                  readers_written[["::#{klass}", mname]] = found
                  break
                end
              end
            end
          end
        end
      end
      readers = checked.flat_map { |path| Outline.attribute_readers(checked_sources.fetch(path), hooks: HOOKS) }
                       .to_h { |owner, name, variable| [[owner, name], variable] } #: Hash[[String, String], String]
      in_blocks = checked.flat_map { |path| Outline.block_defs(checked_sources.fetch(path), once: RUNS_ONCE).map { "#{path}:#{_1}" } }
      ending = raising_defs(checked, facts, writer)
      module_supers = checked.flat_map { |path| Outline.module_supers(checked_sources.fetch(path)).map { "#{path}:#{_1}" } }
      under = checked.flat_map { |path| Outline.class_supers(checked_sources.fetch(path)).map { "#{path}:#{_1}" } }
      called_early = checked.flat_map { |path| Outline.called_early(checked_sources.fetch(path)).map { "#{path}:#{_1}" } }
      # In a plain project no boot says which classes Ruby or a gem holds.
      in_blocks -= made_in_blocks(checked, facts, declared) unless in_blocks.empty? || plain?
      in_blocks |= checked.flat_map { |path| Outline.after_return(checked_sources.fetch(path)).map { "#{path}:#{_1}" } }
      # The checker keeps a local at the type of its first write past a
      # write it does not follow (Reassigned): the defs that read one stay
      # untyped, and so does a value written or passed on a line that reads
      # one, unless each round's types of the local's writes settle it.
      reassigned = checked.to_h { |path| [path, Reassigned.scan(checked_sources.fetch(path))] }
      reads = checked.flat_map { |path| Outline.variable_reads(checked_sources.fetch(path)).map { |line, written, read| [path, line, written, read] } } #: Array[[String, Integer, String, String]]
      texts = by_own_names(checked_sources)
      next_arguments = NextArguments.of(texts)
      # A key that a call computes may be one it spells too.
      computed_keys = Hash.new { |found, path| found[path] = LiteralArguments.with_computed_keys(texts[path] || read_pages.find { _1.checked == path }&.text.to_s) } #: Hash[String, Set[[Integer, String]]]
      hierarchy = receivers(texts.values, facts)
      # A send whose name is a key
      # of attachment_reflections sends only the names of the app's
      # attachments, where the contract that types that reader stands.
      attachments = attachment_names(facts)
      macro_sends = attachments.empty? ? {} : Redefined.attachment_sends(texts, attachments, unrecorded(facts)) #: Hash[[String, Integer], Array[String]]
      unless macro_sends.empty?
        names = names.flat_map do |name|
          sent = %w[dynamic public].include?(name.how) ? macro_sends.fetch([name.path, name.line], nil) : nil
          sent ? sent.map { name.with(name: _1, how: "symbol", passes: nil) } : [name]
        end
      end
      # An initializer or a Rake task can set a variable by name too. The
      # callers of a gem outside its own text are not shown at all.
      apart = Assigned.run(left_out(texts.keys + facts.templates.map(&:path))).merge(defining_templates(facts)) #: Hash[String, String]
      # A `private` that the app answers itself leaves its methods public. The
      # booted app says of each method it holds what the call made of it.
      if (directive = ClosedWorld.directive(texts.merge(apart)))
        held = facts.namespaces.flat_map { |space| space.defined_methods.filter_map { |method| ["::#{space.name.delete_prefix("::")}", method.name] if !method.singleton && method.visibility == "private" } }.to_set
        takers = takers.map do |method|
          sure = method.open || method.name == "initialize" || method.name.start_with?("self.") || held.include?([method.owner, method.name])
          sure ? method : method.with(open: "the definition at #{directive} may answer the call that makes it private")
        end
      end
      # How a model's defs read the super that Rails generates (SuperReads).
      supers = facts.models.any? { !_1.supers.empty? } ? texts.flat_map { |path, text| SuperReads.scan(text).map { [[path, _1.line, _1.method], _1] } }.to_h : {} #: Hash[[String, Integer, String], SuperReads::Found]
      # The defs whose body ends with `@x ||= value` (MemoEnds), which
      # Results types from the variable's decision.
      memo_ends = ENV["SIGFACTORY_IVAR_MEMO"] == "0" ? [] : texts.flat_map { |path, text| MemoEnds.scan(text).map { [path, _1] } } #: Array[[String, MemoEnds::Found]]
      # The checkers solve a block's type from the value its body ends with
      # and read no `next` (NextValues): a def that holds a block that ends
      # early with a value stays untyped, and so does a value written or
      # passed in it.
      early = {} #: Hash[[String, Integer], String]
      wrapped = {} #: Hash[[String, Integer], String]
      early_lines = Set.new #: Set[[String, Integer]]
      texts.each do |path, text|
        found = NextValues.scan(text)
        found.defs.each { |line, why| early[[path, line]] = why }
        found.lines.each { early_lines << [path, _1] }
        used = MemoEnds.used(text)
        used.defs.each { |line, why| early[[path, line]] ||= why }
        used.lines.each { early_lines << [path, _1] }
        # So does a def that may give a key of its `**rest` out (RestKeys).
        keyed = RestKeys.scan(text)
        keyed.defs.each { |line, why| early[[path, line]] ||= why }
        keyed.lines.each { early_lines << [path, _1] }
        # And one that holds a form they read in another way than Ruby
        # (MisreadForms).
        other = MisreadForms.scan(text)
        other.defs.each { |line, why| early[[path, line]] ||= why }
        other.lines.each { early_lines << [path, _1] }
        # And one that uses the value of a condition they type too narrowly
        # (ConditionValues).
        narrow = ConditionValues.scan(text)
        narrow.defs.each { |line, why| early[[path, line]] ||= why }
        narrow.lines.each { early_lines << [path, _1] }
        # A booted app says which method the call left, and a text does not.
        next unless facts.read_from == "text"

        Outline.wrapped(text).each { |line, call| wrapped[[path, line]] = "`#{call}` gets the def as its argument and may put another method in its place" }
      end
      early.merge!(wrapped) { |_, why, _| why }
      # What a def gives where its text alone says it, whatever the checkers
      # take its other lines for (TextEnds). Not a def that a call takes: what
      # the call puts in its place gives its own.
      # Each operator sees the same definitions. Redefined does not keep
      # them between queries for a single file.
      operator_definitions = Redefined.definitions(texts)
      operators = TextEnds::KEPT.flat_map do |type, names|
        owners = type.include?("Array") ? LiteralConstants::LISTS : LiteralConstants::TEXTS
        names.select { answered?(texts, facts, _1.to_s, owners, false, definitions: operator_definitions) }
      end.to_set #: Set[Symbol]
      told = {} #: Hash[[String, Integer], String]
      texts.each { |path, text| TextEnds.of(text, operators).each { |line, type| told[[path, line]] = type unless wrapped.key?([path, line]) } }
      # Where the checkers read `self` as another object than it was said of.
      declaring = signature_texts(project, writer)
      changers = CapturedSelf::CHANGES | Declarations.other_selves(declaring)
      mixed = Declarations.mixed_blocks(declaring)
      turned = texts.transform_values { CapturedSelf.scan(_1, changers) }
      away = turned.flat_map { |path, found| found.returns.map { "#{path}:#{_1}" } }
      capturing = turned.reject { |_, found| found.captures.empty? && found.copies.empty? }
      # Tests for a class that an object of another one passes (ClassTests).
      whole = apart.merge(texts)
      held_names = facts.namespaces.flat_map { [*_1.defined_methods, *_1.generated_methods] }.to_set(&:name)
      parameter_defs = facts.namespaces.reject { writer.outside?(_1.name) }.to_h do |space|
        owner = "::#{space.name.delete_prefix("::")}"
        [owner, space.defined_methods.to_set { |m| "#{owner}#{m.singleton ? "." : "#"}#{m.name}" }]
      end #: Hash[String, Set[String]]
      # A module included or extended only in RBS has no runtime namespace.
      declared.names.each do |name|
        parameter_defs["::#{name.delete_prefix("::")}"] ||= Set.new if declared.own?(name)
      end
      # A def on a module does not prove that the receiver includes it.
      # An edge written only in RBS can hide a forward to another method.
      # The checker can name a def further up the module's own chain.
      # Follow extensions too, since a declared superclass can supply
      # singleton methods through them.
      ancestry = Signatures.above_each(facts)
      facts.namespaces.each { |space| ancestry.fetch(space.name).concat(space.extends) }
      # Generated signatures can supply a name missing from handwritten
      # declarations. With an unresolved import or alias we cannot exclude
      # any application definition on the strength of its owner alone.
      relationships = declared.claims(->(name) { ancestry.key?(name) }).relations
      pending_ancestors = relationships.filter_map(&:name)
      parameter_defs.each_value(&:clear) if pending_ancestors.size < relationships.size
      visited_ancestors = Set.new #: Set[String]
      while (ancestor_name = pending_ancestors.pop)
        ancestor_name = ancestor_name.delete_prefix("::")
        next unless visited_ancestors.add?(ancestor_name)

        parameter_defs["::#{ancestor_name}"] = Set.new if parameter_defs.key?("::#{ancestor_name}")
        pending_ancestors.concat(ancestry.fetch(ancestor_name, []))
      end
      definitions = Redefined.definitions(whole)
      changed_methods = Interfaces.replaced(definitions, whole, held_names)
      class_tests = ClassTests.new(whole, facts.stand_ins, changed_methods)
      checks = class_checks(facts, writer, changed_methods, whole, definitions) if texts.any? { |_, text| text.include?("===") }
      project.checked_reads(checks ? checked_returns(texts, checks) : Set.new)
      tested = texts.select { |_, text| class_tests.may?(text) || text.scrub.match?(MisreadForms::TAKES_APART) }.keys
      nil_writers = NilReaders.written(whole.values)
      record_classes = facts.models.to_set { "::#{_1.name}" }
      temporal = DateWrites.columns(facts)
      declared_library = ->(name) { declared.library?(name) } #: ^(String) -> bool
      # Files that may hold an enumerator of two values (YieldedValues).
      paired = texts.select { |_, text| text.match?(YieldedValues::MAY) }
      with_types = nil #: Set[String]?
      groups = outlines.map(&:name).select { _1.start_with?("#{Specs::NAMESPACE}::") }.to_set #: Set[String]
      classes = (outlines + facts.namespaces).select { _1.kind == "class" }.to_set { |one| one.name.delete_prefix("::") } #: Set[String]
      blocks = BlockSelves.new(texts, apart, ->(method) { (with_types ||= typed_blocks(writer, declared)).include?(method) }, changers, groups: Specs.opened_apart?(definitions) || (groups.any? && Specs.written_again?(definitions, whole, classes)) ? Set.new : groups)
      shadows = ClosedWorld.shadowed_calls(texts, hierarchy) if plain?
      elsewhere = ReplacedCalls.new(apart.merge(texts), texts, hierarchy, ->(name) { declared.library?(name) },
                                    booted: (booted_app(facts) unless plain?),
                                    stops: Declarations.stopping(declaring), readers: declared.pure | RepeatedReads::KNOWN,
                                    hidden: overrides.hidden, mixed: overrides.mixins.to_set(&:mixed))
      # A type is written for every object that runs a module's method, so
      # where one that no text shows may hold the module, the rounds read it
      # with no word of its known holders. The signatures that stay keep the
      # self type, since a check only looks for what none of those answers.
      held_unseen = ->(name) { elsewhere.held_unseen?(name, declared.library_module?(name)) } #: ^(String) -> bool
      project.held_elsewhere(held_unseen)
      bare = facts.namespaces.map { _1.self_type && held_unseen.call(_1.name) ? _1.with(self_type: nil) : _1 }
      shared = facts.namespaces.select { _1.kind == "module" && (writer.held_by_library_too?(_1.name) || held_unseen.call(_1.name)) }.to_set(&:name)
      reading = bare == facts.namespaces && shared.empty? && judged.nil? ? writer : Signatures::Writer.new(facts.with(namespaces: bare), read_by_checker, outlines, @contracts, written: writes, calls:, shared:)
      # What the rules say of a written line is for no file: it is there.
      unwritten = lambda do |tried|
        next tried unless judged

        tried.with(
          methods: tried.methods.reject { read_by_checker.member?(_1.owner.delete_prefix("::"), _1.singleton ? :singleton : :instance, _1.name) },
          variables: tried.variables.reject { reading.declares_variable?(_1.owner.delete_prefix("::"), _1.name) },
          parameters: tried.parameters.reject { |row| own = row.method.start_with?("self."); read_by_checker.member?(row.owner.delete_prefix("::"), own ? :singleton : :instance, row.method.delete_prefix("self.")) }
        )
      end #: ^(Results::Decisions) -> Results::Decisions
      shared = SharedCollections.new(texts, apart)
      listed, owners = listed_readers(facts)
      signed = SignedLists.new(texts, apart, listed, owners, shared: Declarations.listing(library_signatures(project).map(&:last)))
      choices = ElementChoices.new(texts, ->(call, block) { project.choice_by_elements?(call, block) })
      # A class below may override a library's method that the checker reads
      # from the type above it (OverriddenCalls).
      every_text = apart.merge(texts)
      at_boot = plain? ? ->(_) { false } : at_boot(every_text, ClosedWorld.boot(every_text, hooks(facts), Redefined.definitions(every_text)), ran(facts)) #: ^(Redefined::Definition) -> bool
      # Rails mixes a helper into a test by the test's name, and a script or a
      # Rake file may hold it in a class that no fact lists, so a method that
      # such a text defines may stand ahead of what a helper calls on self.
      unlisted = Redefined.definitions(every_text).reject { at_boot.(_1) || (_1.label == "delegate" && _1.settled) }
      beside = {} #: Hash[String, String?]
      let_places, unnamed_let = Specs.let_names(every_text)
      beside_views = lambda do |name|
        beside.fetch(name) { beside[name] = unnamed_let || let_places[name] || ClosedWorld.defined_names(unlisted, every_text, [name, Signatures::MISSING]).values.first }
      end #: ^(String) -> String?
      firsts = writer.answering_first(overrides, at_boot, given: elsewhere.given)
      ahead = ->(owner, singleton, name, from, any = false) { firsts.(owner, singleton, name, from, any) || (beside_views.(name) if !singleton && writer.viewed?(owner)) } #: ^(String, bool, String, Set[[String, bool]]?, ?bool) -> String?
      # What a view answers from the app's helpers, and from a library.
      # Neither where a text may give a view another helper than the ones the
      # booted app shows: that one comes ahead of what its views hold.
      # A page can do so to its own view.
      page_mixes = page_codes(facts).each_value.any? { ViewWrites.mixes?(_1) }
      kept_views = plain? || (!page_mixes && helped_later(every_text, facts).nil?)
      answering = kept_views ? writer.views_answering(overrides, at_boot, given: elsewhere.given) : ->(_, _) {} #: ^(String, String) -> Array[String]?
      # No contract asks the texts about a named route's method, so any other
      # definition of its name takes the type away. A class's own delegate is
      # where the call starts.
      asked_routes = facts.route_helpers.to_a & delegations.map(&:method)
      beside_routes = asked_routes.empty? ? [] : Redefined.definitions(every_text).reject { _1.label == "delegate" && _1.settled } #: Array[Redefined::Definition]
      replaced_routes = ClosedWorld.defined_names(beside_routes, every_text, asked_routes)
      inheriting = kept_views ? writer.views_inheriting(ahead, routes: asked_routes.reject { replaced_routes.key?(_1) }) : ->(_, _) {} #: ^(String, String) -> [String, String]?
      viewed = lambda do |klass, name, rows; helper, helping, library, one|
        helper = klass.delete_prefix("::")
        next if beside_views.(name)

        if (helping = answering.(helper, name))
          Results::ViewAnswer.new(type: Results.answered_by(helping, name, rows), takes: nil)
        elsif (library = inheriting.(helper, name))
          one = Signatures.one_result(library.last)
          Results::ViewAnswer.new(type: one, takes: one ? nil : "::#{library.first}##{name}") unless one == "untyped"
        end
      end #: ^(String, String, Hash[[String, String, bool], Results::Decision]) -> Results::ViewAnswer?
      asked_of_views = writer.view_calls.flat_map { |helper, names| names.filter_map { |name| (answering.(helper, name) unless beside_views.(name))&.then { [helper, name, _1] } } } #: Array[[String, String, Array[String]]]
      overridden = OverriddenCalls.new(texts, methods.to_set { "#{_1.owner}#{_1.singleton ? "." : "#"}#{_1.name}" }, ahead,
                                       groups:, hosted: writer.answering_classes(ahead), written: writer.written_for(overrides, at_boot))
      # A def whose name the texts define again on its owner is not
      # evidence of what a call returns: Ruby keeps the last definition. A
      # file that the check leaves out may define it again after the boot.
      late = plain? ? Redefined.definitions(apart.merge(texts)) : later_definitions(texts, apart, facts)
      redefined = ClosedWorld.replaceable_defs(texts, among: late)
      # The callers of a gem are outside its texts, and any may assign a
      # value that the checker reads by the parameter's type.
      kept_arguments = plain? ? Set.new : KeptArguments.decide(methods, late, open: KeptArguments.open([*texts.values, *apart.values, *facts.templates.filter_map(&:code)]), ancestors: ancestors, booted: ruby_writers(facts))
      # Research: the static hypothesis (Redefined.places), for a plain
      # project, as a gem's derivation reads it. Every type of the run then
      # stands on it, so the signatures and the kept decisions say so.
      @hypotheses = []
      if plain? && ENV["SIGFACTORY_STATIC_HYPOTHESIS"] == "1"
        static = ClosedWorld.replaceable_defs(texts, static: true)
        @hypotheses = [STATIC_HYPOTHESIS] if static.size < redefined.size
        redefined = static
      else
        # A module's own defs count where the boot ran them too: code may mix
        # it in later.
        redefined = OtherBodies.reasons(every_text, plain? ? late : Redefined.definitions(every_text), elsewhere.given, made: ->(name) { overrides.made_with(name) }).merge(redefined)
      end
      @replaceable = redefined.keys.to_set
      keyed_writers = KeyedWriters.new(checked_sources.merge(unseen, read_pages.to_h { [_1.path, _1.text] }), mixed: writer.mixed, answers: facts.controllers.to_h { |one| [one.name.delete_prefix("::"), one.defined.keys.to_set] }, lasting: ->(path, line) { texts.key?(path) && !redefined.key?([path, line]) }) if (generated + publics).any? { _1.name.end_with?("=") }
      aliases = lasting_aliases(texts, late, redefined)
      responding = responders(texts, facts)
      shown = shown_mixers(apart.merge(texts), facts)
      held = Workspace.held_defs(facts)
      booted = ran(facts)
      # What a class or a module holds itself.
      templates = facts.templates.map { File.join(@root, _1.path) }.select { File.file?(_1) }.map { Inputs.text(_1) }
      class_state = ClassState.scan(facts.templates.filter_map { |one| [one.path, one.code] if one.code }.to_h.merge(every_text), raw: templates)
      everywhere = Workspace.on_every_object(hierarchy, facts, ->(name) { declared.library?(name) })
      libraries = library_names(facts)
      patched_writes = BlockSelf.library_writes(every_text, ->(name) { declared.library?(name) || libraries.include?(name) || libraries.include?("::#{name}") })
      mixins = texts.sort.flat_map { |path, text| Outline.dynamic_mixins(text, known: shown.fetch(path, Set.new)).map { |name, line| [name, "#{path}:#{line}"] } } #: Array[[String?, String]]
      seconds = every_text.each_value.map { Outline.second_names(_1) }.reduce(Set.new) { _1 | _2 } #: Set[String?]
      stated = facts.namespaces.map { _1.name.split("::").last.to_s }.to_set #: Set[String]
      renamed = texts.sort.flat_map { |path, text| Outline.renamed_mixins(text, seconds, stated, known: shown.fetch(path, Set.new)).map { |name, line| [name, "#{path}:#{line}"] } } #: Array[[String?, String]]
      mixins += renamed
      mixins += page_mixins(facts, hierarchy)
      mixins = Workspace.held_mixins(mixins, hierarchy.modules)
      # What the booted app says of its classes stands; the rest is as the
      # texts settle it.
      placed = Placed.scan(every_text, hierarchy, templates: facts.templates.filter_map { |one| [one.path, one.code] if one.code }.to_h, second: seconds, booted: facts.read_from == "text" ? Set.new : facts.namespaces.to_set(&:name), known: shown, library: ->(name) { declared.library?(name) })
      reached_hosts = Placed.loosened(Workspace.patched(hierarchy, facts), placed, mixins)
      class_named = @class_named = Workspace.class_named(every_text, facts, hierarchy, late.reject { at_boot.(_1) }, booted, reached_hosts)

      apart_texts = apart.merge(texts)
      silent = Set.new #: Set[String]
      if SpecViews.assigns?(apart_texts)
        silent = SpecViews.still(apart_texts, Redefined.definitions(apart_texts), theirs: libraries - app_modules(facts)) do |one|
          facts.views.any? { Receivers.lands?(reached_hosts, "#{Templates::VIEWS}#{_1.owner}".delete_prefix("::"), one.delete_prefix("::")) }
        end
      end
      # A template's own `assign` writes on its view too.
      on_views = ViewAssigns.written(facts.templates.to_h { [_1.path, _1.code.to_s] }.merge(apart_texts.reject { |path, _| silent.include?(path) }))
      # What a spec gives a view that renders nothing is read by the methods
      # of the helpers, and by no page.
      off_pages = [{}, nil, ViewAssigns.written(apart_texts.select { |path, _| silent.include?(path) }).to_h { |name, place| [["::#{Receivers::VIEW}", name], place] }] #: [Hash[String, String], String?, Hash[[String, String?], String]]
      with_specs = lambda do |held|
        next held if off_pages[2].empty?

        pages, others = held.partition { _1.owner.start_with?(Templates::VIEWS, Templates::SHARED) }
        pages + Workspace.set_writes(others, off_pages, related, hierarchy: reached_hosts)
      end #: ^(Array[Results::Variable]) -> Array[Results::Variable]
      # The blocks that run with the self around them change what a write
      # reaches, and the checker's word on a call may change with a round.
      # @type var sets_of: ^(Hash[String, Set[Integer]]) -> [Hash[String, String], String?, Hash[[String, String?], String]]
      sets_of = lambda do |kept|
        sets = Workspace.variable_sets(apart.merge(texts), responders: responding, kept:, shown:, held:, ran: booted, named: class_named)
        sets[0].merge!(overrides.written_anywhere) { |_, first, _| first }
        overrides.written_on.each { |(owner, name), place| sets[2][["::#{owner}", name]] ||= place }
        patched_writes.each { |key, place| sets[2][key] ||= place }
        on_views.each { |name, place| sets[2][["::#{Receivers::VIEW}", name]] ||= place }
        Workspace.with_every(sets, everywhere)
      end
      written_apart = overrides.written_on.keys.to_set { |owner, name| ["::#{owner}", name] } #: Set[[String, String]]
      kept = {} #: Hash[String, Set[Integer]]
      sets = sets_of.call(kept)
      block_sites = texts.transform_values { BlockSelf.sites(_1) }.reject { _2.empty? }
      core_held = block_sites.empty? ? Set.new : Workspace.core_held(facts) #: Set[String]
      yielding = block_sites.empty? ? Set.new : BlockSelf.yielders(texts, Redefined.definitions(apart.merge(texts))) #: Set[String]
      # Rails runs these blocks of a class on the test, so what they write is
      # an instance's variable, as in a def.
      test_writes = texts.transform_values { |text| BlockSelf.test_writes(text).to_h { [_1.line, _1] } }.reject { _2.empty? }
      test_calls = test_writes.flat_map { |path, found| found.each_value.map { [path, _1.call, _1.name] } }.to_set #: Set[[String, Integer, String]]
      block_changed = test_calls.empty? ? Set.new : BlockSelf.changed(texts.values) #: Set[String]
      # A macro whose names no text gives may make a writer of any variable
      # that a class holds itself, where its methods may run on a class.
      any_writer = Redefined.definitions(every_text).any? do |one|
        one.names.nil? && Outline::WRITER_MACROS.include?(one.label) &&
          (one.singleton != false || one.owners.nil? || one.owners.empty? || one.owners.any? { ClassState.on_classes?(reached_hosts, _1) })
      end
      unshown = Workspace.with_every(Workspace.made_writers(every_text, attribute_places.keys, facts, at_boot), everywhere)
      # A Binding writes a local by its name, from any file (FrameWrites).
      outside = library(facts, texts.keys)
      every, unread = framed(texts, apart, facts)
      by_name = binding_writer(every, unread, facts)
      seen_sends = sends_seen(every.merge(unseen), by_name, outside)
      names = Parameters.settled(names, seen_sends)
      page_names = page_names.flat_map { |name| seen_sends.names.key?([name.path, name.line]) && %w[dynamic public].include?(name.how) ? page_names.take(0) : [name] }
      all = every.merge(unseen)
      renamed = Elsewhere.renamed(all)
      unshared = @closed_world ? unshared_objects(writer, facts, said, unseen, seen_sends.names) : {} #: Hash[[String, bool], UnsharedObjects::Kept]
      publics = open_to_all.call(unshared.reject { |_, held| held.thrown }.keys.to_set { |owner, own| [owner.delete_prefix("::"), own] }) unless unshared.empty?
      unless plain? && unseen.empty?
        unread_calls = Elsewhere.new(unseen, settled: seen_sends.reads, own_new: all.any? { |path, text| Elsewhere.own_new?(path, text) }, renamed: renamed)
      end
      macro_sends = macro_sends.merge(seen_sends.names) { |_, one, other| one | other }
      named = {} #: Hash[[String, Integer], String]
      texts.each do |path, text|
        found = FrameWrites.scan(text, by_name, GivenNames.names_in(path, text))
        found.defs.each { |line, why| named[[path, line]] = why }
        found.lines.each { early_lines << [path, _1] }
      end
      unless read_there.empty?
        page_texts = read_there.to_h { [_1.checked, _1.text] }
        page_holds = PageHolds.new(page_texts, page_texts.transform_values { FrameWrites.scan(_1, by_name).lines }, pure: declared.pure | RepeatedReads::KNOWN,
          replaced: ReplacedCalls.new(every_text, page_texts, hierarchy, ->(name) { declared.library?(name) }, booted: booted_app(facts)),
          overridden: OverriddenCalls.new(page_texts, methods.to_set { "#{_1.owner}#{_1.singleton ? "." : "#"}#{_1.name}" }, writer.answering_first(overrides, at_boot)),
          tests: class_tests, library: declared_library)
      end
      foreign_classes = ForeignClasses.new(every_text.merge(unseen).values, (facts.namespaces + (facts.outside || []).map(&:namespace).select { _1.kind == "class" }).map(&:name))
      foreign = Hash.new { |all, path| all[path] = foreign_classes.calls(texts.fetch(path, "")) } #: Hash[String, Hash[Integer, String]]
      code = Assigned::Code.new(texts, facts.templates, library: outside, replaced: replaced_halts(texts, facts), sends: seen_sends.reads)
      handing = undelegated ? {} : delegate_takes(delegations, methods, writer, facts, apart.merge(texts)) #: Hash[[String, String], String]
      handing = handing.merge(helper_takes(forwards, methods, writer, facts, apart.merge(texts)))
      bodies = Needs.new(texts, ->(_, _) { [] }, others: apart.values)
      classes_handed = HandedClasses.new(every)
      takers = Workspace.following(bodies, takers).map { classes_handed.opening(_1) }
      # The names that raise on nil (NilCalls), which the rounds alone
      # declare so: the files written at the end hold no such line.
      nil_calls = nil_calls(facts, declared, texts, apart, elsewhere.mixed, project)
      outside_kinds = ((facts.outside || []).map(&:namespace) + facts.patches).to_h { [_1.name.delete_prefix("::"), _1.kind] } #: Hash[String, String]
      library_class = lambda do |name|
        kind = outside_kinds.fetch(name, nil)
        kind ? kind == "class" : declared.library?(name) && !declared.alias?(name) && !declared.module?(name)
      end #: ^(String) -> bool
      stops = NilStops.new(every_text, Redefined.definitions(every_text), related, above: library_class, hides: ->(name) { nil_calls&.raises_or_stands_in?(name) || false }, from: project.added_tests) { nil_calls&.raises?(_1) || false }
      publics = Workspace.following(bodies, publics).map { _1.with(stops:) }
      # What runs a job or a mailer's action is written on its class
      # (Performed), in a page as in a file.
      if deliveries && !(deliveries[:jobs] + deliveries[:mailers]).empty?
        performed = Performed.new(**deliveries, jobs: Workspace.following(bodies, deliveries[:jobs]).map { _1.with(stops:) }, mailers: Workspace.following(bodies, deliveries[:mailers]).map { _1.with(stops:) }, selves: writer.own_selves, records: Workspace.found_records(facts),
          texts: texts.merge(read_pages.to_h { [_1.checked, _1.text] }), unread: unseen, spoken: spoken_files.except(*checked, *facts.templates.map(&:path)))
      end
      # A variable an attribute reader hands out, or one the texts read by
      # reflection, may hold a collection that code outside changes.
      exposed = { CollectionFlow::ANY_OWNER => CollectionFlow.reflected(every_text.values) } #: Hash[String, Set[String]]
      readers.each { |(owner, _), variable| (exposed[code.modules.key?(owner) ? CollectionFlow::ANY_OWNER : owner] ||= Set.new) << variable }
      # Ruby's generated reader has no def line for replaceable_defs to
      # mark. Its variable says nothing about a later implementation.
      unless readers.empty?
        late.each do |mine|
          next unless %w[attr_reader attr_accessor attr].include?(mine.label) && mine.singleton == false && texts.key?(mine.path)

          name = mine.names&.first
          next unless name.is_a?(String) && (owners = mine.owners)
          next unless owners.any? { readers.key?(["::#{_1}", name]) } && Redefined.other(mine, late)

          owners.each { readers.delete(["::#{_1}", name]) }
        end
      end
      sent_names = CollectionFlow.named(texts.values) | (directive ? [CollectionFlow::ANY_NAME] : [])
      unheld = CollectionFlow.held_hashes(texts.values).last
      module_named = ->(name) { hierarchy.modules.include?(name.delete_prefix("::")) || declared.module?(name.delete_prefix("::")) } #: ^(String) -> bool
      # A record gives a list with a type only where a column holds one, which
      # SignedLists asks about: what a method of the app gives of the record's
      # own is changed already.
      model_names = facts.models.to_set { "::#{_1.name}" } | ["::ActiveRecord::Relation"] #: Set[String]
      record_named = ->(name) { model_names.include?(name) } #: ^(String) -> bool
      compares = elsewhere.gives?(%w[<=>])
      literal_orders = compares && !elsewhere.on_library?("<=>") ? RubySignatures.literal_orders(texts) : Set.new #: Set[[String, Integer]]
      made = CollectionFlow::UNTYPED
      collections = CollectionFlow.new(code, exposed, related, sent_names, unheld, texts:)
      # A def that reads a changed collection keeps its types where the
      # checker can be told that the elements are in doubt.
      widened = Widened.new(constants: class_constants(code, apart.merge(texts), hierarchy), kept: kept_lists(facts), apart: lone_objects(hierarchy, elsewhere))

      concerns = Assigned.concerns(code, facts.controllers, hierarchy)
      ahead = nil #: WrittenFirst?
      unless plain?
        ahead = written_first(code, texts, facts, writer, hierarchy, redefined.keys.to_set, mixins.map(&:first).to_set)
        @written_first = ahead
        concerns = concerns.map { |row| row.reason && ahead.reason(row.owner, row.name).nil? ? row.with(reason: nil) : row }
        pairs = code.classes.keys.select { ahead.controller?(_1) }.flat_map { |name| code.written(name).map { [name, _1.to_s] } } #: Array[[String, String]]
        settled += pairs.reject { settled.include?(_1) }.select { |name, variable| ahead.reason(name, variable).nil? }
        # A module's own defs run on its hosts alone, so what holds on each
        # of them holds there.
        code.modules.each do |name, body|
          written = body.defs.each_value.flat_map { |one| Assigned::Code.writes(one.node).map(&:to_s) }.uniq
          first = written.select { |variable| ahead.module_reason(name, variable, reached_hosts).nil? }.map { |variable| [name, variable] } #: Array[[String, String]]
          settled += first
        end
      end
      shapes = call_shapes(texts, facts, every_text, writes)
      requested, request_closed, conversions = request_values(texts, facts, every_text, writes)
      project.conversions(conversions)
      replaced = Replaced.writes(code, facts.controllers)
      lets = memoized(texts, facts).map { |path, owner, name, line, refused| [path, owner, name, line, refused || named[[path, line]]] } #: Array[[String, String, String, Integer, String?]]
      # The readers whose value the checker takes to stand (RepeatedReads).
      pure = declared.pure | RepeatedReads::KNOWN
      repeated = RepeatedReads::Rounds.new
      defined = RepeatedReads::Names.of(apart.merge(texts))
      decisions = Results::NONE
      # What the last round saw, which the ledger reads its deps from.
      mutations = {} #: Hash[String, Array[String]]
      seen = nil #: [Array[Results::Result], Array[Parameters::Call], Array[Results::Assignment], Array[Parameters::Call]]?
      # The lines whose types the last round did not take from the checker.
      doubted = Set.new #: Set[[String, Integer]]
      # Those of them where the call itself is in doubt, and not only what
      # the values of its def hold.
      moved = Set.new #: Set[[String, Integer]]
      held_back = Set.new #: Set[[String, Integer]]
      before = written_signatures.to_h { [_1, held_text(_1)] } #: Hash[String, String?]
      rounds = 0
      definitions = Redefined.definitions(texts)
      iterators = (Parameters::ITERATORS + SelfArguments::YIELDERS).reject { |name| definitions.any? { ClosedWorld.gives?(_1, name) } }
      macros = Signatures.callback_macros.reject { |name, _| definitions.any? { ClosedWorld.gives?(_1, name) } }
      macros.clear unless SelfArguments.callbacks_stand?(apart.merge(texts)) { defined.include?(_1) }
      selves = passed_selves(texts, written_defs, facts, declared, outlines, iterators, macros, (SelfArguments.carried(every_text) unless plain?))
      built = LibraryObjects.built(facts.untyped_constants, facts.templates.filter_map { |one| [one.path, one.code] if one.code }.to_h.merge(texts), apart)
      own_roots = (facts.namespaces + outlines).filter_map { _1.name.delete_prefix("::")[/\A\w+/] }.to_set
      placed_there = {} #: Hash[String, Hash[[Integer, String], PlacedArguments::Placed]]
      @core_observations = nil
      bounded = false
      earlier = nil #: Results::Decisions?
      views = nil #: ViewVariables::Decision?
      # No controller's view runs these as the facts tell it, but a render in
      # one counts all the same.
      unrun = page_codes(facts).except(*facts.templates.select(&:code).map(&:path))
      partial_locals = PartialLocals.new(facts.templates.filter_map { |one| [one.path, one.code] if one.code }.to_h.merge(texts), facts.models.to_set(&:name), away: apart.except(*facts.templates.map(&:path)).merge(unrun).select { |_, text| Trees.parse(text).success? },
                                         replaced: replaced_renders(Redefined.definitions(whole), facts))
      # The defs that give a new list of one fixed length (TupleEnds), and
      # those typed as a tuple, each with the Array type it had.
      listed = {} #: Hash[[String, Integer, String], Integer]
      passed = Set.new #: Set[[String, Integer, String]]
      scopes = {} #: Hash[String, Array[TupleEnds::Scope]]
      spread = texts.each_value.flat_map { TupleEnds.spread(_1) }.to_set #: Set[String]
      texts.each { |path, text| TupleEnds.scan(text).each { listed[[path, _1.line, _1.name]] = _1.size unless spread.include?(_1.name) } }
      unless listed.empty?
        texts.each { |path, text| TupleEnds.passed(text).each { |line, name| passed << [path, line, name] } }
        scopes = texts.transform_values { TupleEnds.scopes(_1) }
      end
      tuples = {} #: Hash[[String, String, bool], [Integer, String]]
      # What the methods hand their blocks (BlockTypes), and the decisions that
      # settled with none of it.
      yielded = texts.transform_values { BlockTypes.read(_1) }.reject { |_, (defs, _)| defs.empty? } #: Hash[String, [Array[BlockTypes::Found], String]]
      yielding_texts = yielded
      unhanded = nil #: Results::Decisions?
      # The same for the defs that give a new hash with its keys written out
      # (RecordEnds), and the names called again after a test.
      keyed = keyed_defs(project, texts, facts) #: Hash[[String, Integer, String], Array[Symbol]]
      twice = keyed.empty? ? Set.new : texts.each_value.reduce(Set.new) { |names, text| names | RecordEnds.repeated(text) } #: Set[String]
      record_scopes = keyed.empty? ? {} : texts.transform_values { TupleEnds.scopes(_1, RecordEnds::READS) } #: Hash[String, Array[TupleEnds::Scope]]
      records = {} #: Hash[[String, String, bool], Array[Symbol]]
      sure = keyed.empty? ? {} : texts.flat_map { |path, text| RecordEnds.scan(text).map { [[path, _1.line, _1.name], _1.sure] } }.to_h.slice(*keyed.keys) #: Hash[[String, Integer, String], Set[Symbol]]
      own = keyed.empty? ? {} : texts.each_value.reduce(Set.new) { |names, text| names | RecordEnds.defined(text) }.to_h { [_1, []] } #: Hash[String, Array[String]]
      methods.each { own[_1.name]&.push("#{_1.owner}#{_1.singleton ? "." : "#"}#{_1.name}") }
      handed = keyed.empty? ? {} : texts.transform_values { RecordEnds.handed(_1, keyed.keys.to_set(&:last)) } #: Hash[String, RecordEnds::Handed]
      stored_calls = listed.empty? && keyed.empty? ? Set.new : texts.each_value.reduce(Set.new) { |names, text| names | TupleEnds.stored(text) } #: Set[String]
      asked = Set.new #: Set[[String, String, bool]]
      last = ROUNDS
      # What the bodies that the booted app runs give (Reading), the rounds'
      # own answers without it, and whether it may still be asked.
      @program = nil
      bodied = [] #: Array[NewLines::Written]
      unbodied = nil #: Results::Decisions?
      asking = !check.nil? && !plain?
      if asking
        mixed_in = ClosedWorld.mixins_later(every_text, ran: ran(facts), held: booted_names(facts), boot: ClosedWorld.boot(every_text, hooks(facts), Redefined.definitions(every_text)))
        mixed_in = OtherBodies.carried(every_text, mixed_in) if mixed_in
        helpers = facts.namespaces.map(&:name).select { writer.viewed?(_1) }.to_set { _1.delete_prefix("::") } unless kept_views
        extending = ClosedWorld.extending(every_text)
        extending = OtherBodies.carried(every_text, extending.compact.map { [nil, _1] }).map(&:last) | extending.reject { _1 }
        ahead_later = Reading::Late.new(late.reject { at_boot.(_1) }, mixins: mixed_in, joined: ClosedWorld.joined(every_text), extending:, helpers:,
                                        beside: ->(helper, name) { writer.viewed?(helper) && !beside_views.(name).nil? })
        decisions = decisions.with(library: library_types(texts, apart, writer, project, facts, ahead_later))
      end
      restarted = Set.new #: Set[[String, String]]
      never_typed = Set.new #: Set[[String, String]]
      # The rows whose types kept changing, untyped from then on.
      moving = Set.new #: Set[Array[String | bool]]
      # The lines that say which variables hold a value there (Guarded), the
      # rounds' own answers without them, and how often they were asked for.
      guarded = {} #: Hash[String, Hash[Integer, [String, String]]]
      unguarded = nil #: Results::Decisions?
      guard_asks = 0
      # A call that reaches a model's copy of a concern's method runs the
      # concern's def, which the methods and their families go by.
      copied = writer.module_copies
      # The parameters that take no value of a request, since the body hands it
      # to a call that the checker then refuses.
      refused_values = Set.new #: Set[[String, String, String]]
      opened = [] #: Array[Results::Result]
      called = [] #: Array[Parameters::Call]
      project.returning_nil(true)
      # A file whose target the switch did not reach answers nothing, so
      # its methods stay untyped rather than lose a nil.
      typed = checked - project.without_nil(checked)
      displaced = displaced_arms(texts, facts, late, Redefined.definitions(apart.merge(texts)))
      # The locals that no type can settle have their note from the first
      # round on.
      local_notes = LocalNotes::Rounds.new(texts)
      unsaid_writes = UnsaidWrites.new(texts.slice(*typed))
      open = reassigned.slice(*typed).to_h { |path, each| [path, each.checks.select { _1.first.nil? }] } #: Hash[String, Array[Reassigned::Check]]
      local_notes.take(Workspace.noted_locals(open, {}))
      project.locals_at(local_notes.notes)
      alike = every_value(facts, texts, apart, declared)
      project.untyped_answers(alike)
      raising = Set.new #: Set[String]
      taken = Set.new #: Set[String]
      # The readers of CurrentAttributes attributes, typed from their
      # writes in the rounds alone (current_hidden): current_rows are the
      # marked reader decisions, added to the methods the writer
      # emits, and current_marks declares the marks, merged
      # like NIL_SIGNATURE. Both are empty until a round fills them, and in
      # a plain project they stay so.
      current = plain? ? [] : writer.current_attributes(CurrentAttributes.stated(every_text.values)) #: Array[CurrentAttributes::Attribute]
      unless current.empty?
        answered = current.group_by { _1.owner.delete_prefix("::") }.to_h { |owner, each| [owner, each.flat_map { |one| [one.name, "#{one.name}="] }.to_set.merge(writer.own_names(owner))] }
        pages = page_code(texts.keys, facts)
        reached_past = CurrentAttributes.loose(pages.merge(every_text), answered, unread: pages.keys.to_set - read_pages.map(&:path))
        current = current.map { |each| (why = reached_past[each.owner.delete_prefix("::")]) && each.open.nil? ? each.with(open: why) : each }
      end
      own_assertions = current.empty? ? Set.new : CurrentAttributes::ASSERTIONS.select { |name| every_text.any? { |_, text| text.match?(/\bdef #{name}\b/) } }.to_set #: Set[String]
      current_reads = current.empty? ? [] : texts.flat_map { |path, text| CurrentAttributes.read_only_lines(path, text, own_assertions) } #: Array[[String, Integer]]
      current_rows = [] #: Array[Results::Decision]
      current_marks = "" #: String
      # The marks alone, with no other change. The post-loop
      # passes read the signatures as they always did, so a run with no
      # typed CurrentAttributes reader is unchanged by this rule; where one
      # is typed, they only gain the marks its readers name.
      current_marked = lambda do |files|
        current_marks.empty? ? files : files.merge(CURRENT_SIGNATURE => Signatures::HEADER + current_marks)
      end
      read = lambda do |found|
        files = found.transform_values { Signatures.answering(Signatures.finding_nil(Signatures.unmarked(_1)), alike) }
        files = files.merge(NIL_SIGNATURE => Signatures::HEADER + NilCalls.signature(raising)) unless raising.empty?
        files = files.merge(RUBY_SIGNATURE => Signatures::HEADER + RubySignatures::SIGNATURE)
        files = files.merge(PICK_SIGNATURE => Signatures::HEADER + PickedValues::SIGNATURE) unless project.picked.empty?
        files = files.merge(CONVERSION_SIGNATURE => Signatures::HEADER + RequestConversions::SIGNATURE) unless conversions.empty?
        current_marked.call(files)
      end
      loop do
        @inference_round = rounds + 1
        @round_progress&.advance(rounds + 1)
        # A pure reader keeps what a test of it said past a change that the
        # checker does not follow, and no result may stand on that: in the
        # rounds a column that can be nil can be nil at each read.
        project.widened_at(Widened.beside(widened.lines, local_notes.notes))
        moved_views = project.view_locals(ViewVariables.nilable(rounds.zero? ? [] : decisions.variables), guarded, passed: PartialLocals.types(rounds.zero? ? [] : decisions.parameters))
        project.reread_signatures(write_wanted(read.call(rounds.zero? && decisions.library.empty? ? reading.files : reading.files_for(unwritten.call(decisions), hypotheses: @hypotheses))))
        project.reread if moved_views
        literal_exits = Set.new #: Set[String]
        results = project.is_a?(ScarpProject) ? project.results(typed, literal_exits: literal_exits, replaced: displaced) : project.results(typed)
        results = with_known_keys(project, results, sure) unless sure.empty?
        found_calls = calls_by_own_names(project.calls(typed))
        found_calls = found_calls.map { |call| call.with(reached: call.reached.map { |name| copied.fetch(name, name) }) } unless copied.empty?
        keeping = SelfArguments.kept(found_calls, iterators + macros.keys, own_roots)
        observed = found_calls.map do |found|
          of_self = SelfArguments.type(selves[[found.path, found.line, found.name]], found.path, keeping)
          call = LibraryObjects.building(SelfArguments.building(SelfArguments.named(found, of_self), of_self), built)
          # An if keeps the block one value, as below.
          if call.spread
            call.with(placed: (placed_there[call.path] ||= PlacedArguments.of(texts.fetch(call.path, "")))[[call.line, call.name]])
          else
            call
          end
        end
        # A name found in this round is declared in the next one, and one that
        # a call of this round takes away no more, for good: a round that
        # changes the names is not the last.
        raising_next = raising
        if nil_calls
          taken.merge(nil_calls.taken(observed))
          raising_next = (raising | NilCalls.refused(observed).select { nil_calls.raises?(_1) }) - taken
        end
        observed = NilCalls.told(observed, raising) unless raising.empty?
        # So does a def that reads the value a writer was given (WrittenValues).
        repeats = repeated.add(WrittenValues.of(texts, observed).merge(RepeatedReads.of(texts, observed, pure, defined)) { |_, a, b| b.with(lines: a.lines | b.lines) })
        repeat_lines = repeats.flat_map { |(path, _), found| found.lines.map { [path, _1] } }.to_set #: Set[[String, Integer]]
        # Which names hold a collection is the checker's to say, and each
        # round may type more of them.
        assigned = project.assignments(typed)
        unsaid = unsaid_writes.sets(assigned, project.failed.keys)
        assigned = on_tests(assigned, observed, test_writes, test_calls, block_changed) unless test_calls.empty?
        written = project.local_writes(typed)
        # A record that a call takes where it is made has no other name, so
        # what the call does with it changes nothing the code reads.
        alone = {} #: Hash[String, bool]
        grown = CollectionFlow.typed(written, assigned, observed, module_named, record_named) { |call, place, type| !!handed[call.path]&.places&.include?([call.line, call.name, place]) && RecordEnds.record?(type) && alone.fetch(type) { alone[type] = RecordEnds.fresh?(type, written, results, keyed, handed) } }
        now = grown
        # A note takes the elements' types away, so what an earlier round
        # called a collection stays one.
        grown = made.with_more(now)
        if grown != made
          made = grown
          unless collections.same_answers?(grown)
            collections = CollectionFlow.new(code, exposed, related, sent_names, unheld, texts:, typed: grown)
          end
        end
        bases = collections.doubtful.keys.map(&:first).uniq.to_h { [_1, project.noted_text(_1)] } #: Hash[String, String]
        given = decisions.parameters.group_by { [_1.method, _1.parameter] }.transform_values { |rows| rows.map { _1.type || "untyped" } } #: Hash[[String, String], Array[String]]
        again = widened.read(collections.doubtful, bases, project.local_writes(typed), observed, given, ->(call) { now.changes?(call) })
        changed_defs, doubts = collections.without { widened.stands?(_1) }
        result_apart = apart_results(project, results, observed, collections.doubtful.select { |place, _| changed_defs.include?(place) }, given)
        write_apart = apart_writes_of(project, assigned, observed, collections.doubtful.reject { |place, _| widened.stands?(place) }, given)
        released = collections.lines - doubts #: Set[[String, Integer]]
        wide = ->(type) { type.nil? ? nil : widened.type(type) || "untyped" } #: ^(String?) -> String?
        results = results.map { |row| released.include?([row.path, row.line]) ? row.with(body: wide.(row.body).to_s, returns: row.returns.map { wide.(_1).to_s }) : row }
        assigned = assigned.map { |row| released.include?([row.path, row.line]) ? row.with(type: wide.(row.type).to_s) : row }
        observed = observed.map do |row|
          if released.include?([row.path, row.line])
            row.with(arguments: row.arguments.map { [_1[0], wide.(_1[1]).to_s] }, keywords: row.keywords.transform_values { wide.(_1).to_s }, spread: wide.(row.spread))
          else
            row
          end
        end
        results = results.map do |row|
          place = [row.path, row.line] #: [String, Integer]
          if result_apart.include?(place)
            row.with(body: wide.(row.body).to_s, returns: row.returns.map { wide.(_1).to_s })
          else
            changed_defs.include?(place) ? row.with(body: "untyped", input: "mutable array") : row
          end
        end
        had_notes = local_notes.notes
        unfollowed, unfollowed_lines, loose = unfollowed_locals(project, reassigned, typed, literal_exits, local_notes)
        captured, captured_lines = captured_selves(project, capturing, observed)
        # The holds of every rule but the collections': a write that stands
        # apart from its def's collections, or an argument that does, still
        # answers to them.
        other_lines = unfollowed_lines | early_lines | repeat_lines | captured_lines
        unfollowed_lines.merge(doubts)
        unfollowed_lines.merge(early_lines)
        unfollowed_lines.merge(repeat_lines)
        unfollowed_lines.merge(captured_lines)
        results = shaped(results, shapes, observed) unless shapes.empty?
        # What the text of a def settles stands on none of the lines that a
        # rule doubts (TextEnds).
        settled_apart = unfollowed.map { |place| place.rpartition(":").then { |path, _, line| [path, line.to_i] } }.to_set & told.keys #: Set[[String, Integer]]
        unfollowed = unfollowed.reject { settled_apart.include?(_1.rpartition(":").then { |path, _, line| [path, line.to_i] }) } unless settled_apart.empty?
        doubted_defs = lambda do |found|
          settled_apart.merge(found.keys & told.keys)
          found.except(*told.keys)
        end #: ^(Hash[[String, Integer], String]) -> Hash[[String, Integer], String]
        reasons = named.merge(doubted_defs.call(captured.merge(repeats.transform_values(&:why), early)), redefined)
        unless lets.empty?
          rows, refused = let_results(project, lets)
          results += rows
          reasons = reasons.merge(refused)
        end
        results = results.map { reasons.key?([_1.path, _1.line]) ? _1.with(body: "untyped", input: nil) : _1 } unless reasons.empty?
        if shadows
          shadowed, affected = shadows.affected(results, observed)
          reasons = reasons.merge(shadowed)
          unfollowed_lines.merge(affected)
          other_lines.merge(affected)
          results = results.map { reasons.key?([_1.path, _1.line]) ? _1.with(body: "untyped", input: nil) : _1 }
        end
        turned_calls, turned_lines = blocks.affected(observed)
        by_file = observed.group_by(&:path)
        dated = DurationSums.dated([*project.local_writes(typed), *assigned])
        columns = DurationSums.columns(facts)
        lengths = DurationSums.given(observed, every_text, library: declared_library, numbers: class_tests.timed? ? declared.written_numbers : Set.new)
        (by_file.keys | tested | dated.keys).each do |path|
          found_there = by_file.fetch(path) { [] } #: Array[Parameters::Call]
          text = texts[path] or next
          defs, on = paired.key?(path) ? YieldedValues.new(text, found_there).misread : [{}, Set.new]
          [DateWrites.scan(text, found_there, temporal), MisreadForms.hashes(text, found_there), MisreadForms.spread(text, found_there), SpreadBlocks.scan(text, found_there, mixed), class_tests.scan(text, found_there),
           DurationSums.scan(text, found_there, dated.fetch(path, Set.new), timed: class_tests.timed?, library: declared_library, given: lengths, columns:)].each do |found|
            defs = found.defs.merge(defs)
            on |= found.lines
          end
          defs.each { |line, why| turned_calls[[path, line]] ||= why }
          on.each { turned_lines << [path, _1] }
        end
        unless turned_lines.empty? && turned_calls.empty?
          reasons = reasons.merge(doubted_defs.call(turned_calls)) { |_, held, _| held }
          unfollowed_lines.merge(turned_lines)
          other_lines.merge(turned_lines)
          results = results.map { reasons.key?([_1.path, _1.line]) ? _1.with(body: "untyped", input: nil) : _1 }
        end
        said_less = ListedRecords.wrong(observed, record_classes, texts, given: ->(name) { elsewhere.answers?(name) },
                                                                               listed: ->(name) { %w[Array Enumerable].any? { writer.everyone_answers?(name, on: _1) } || elsewhere.on_library?(name) })
        ruby = RubySignatures.wrong(observed, hierarchy, lists: elsewhere.gives?(%w[to_a to_ary]), coerces: elsewhere.gives?(%w[coerce]),
                                    compares:, literals: literal_orders, written: nil_writers)
        replaced_calls, on_lines = elsewhere.affected(observed, below: overridden.found(results, observed), wrong: said_less + ruby,
                                                                kept: overridden.kept(observed))
        unless on_lines.empty?
          reasons = reasons.merge(doubted_defs.call(replaced_calls)) { |_, held, _| held }
          unfollowed_lines.merge(on_lines)
          other_lines.merge(on_lines)
          results = results.map { reasons.key?([_1.path, _1.line]) ? _1.with(body: "untyped", input: nil) : _1 }
        end
        [choices.affected(observed), shared.affected(observed, project.local_writes(typed), assigned, results, grown.stores), signed.affected(observed, grown.stores)].each do |chosen, on_lines|
          next if on_lines.empty?

          reasons = reasons.merge(doubted_defs.call(chosen)) { |_, held, _| held }
          unfollowed_lines.merge(on_lines)
          other_lines.merge(on_lines)
          results = results.map { reasons.key?([_1.path, _1.line]) ? _1.with(body: "untyped", input: nil) : _1 }
        end
        mutations = signed.changes(observed, grown.stores, reasons.values) if judged
        assignments = Replaced.applied(assigned, replaced).map do |write|
          place = [write.path, write.line] #: [String, Integer]
          keeps_type = !other_lines.include?(place) &&
                       (collections.apart?(write.path, write.line, write.name) ||
                        (collections.fresh?(write.path, write.line, write.name) && widened.wide?(write.type)))
          if !unfollowed_lines.include?(place) || keeps_type then write
          else write.with(type: !other_lines.include?(place) && write_apart.include?([write.path, write.line, write.name]) ? wide.(write.type).to_s : "untyped")
          end
        end
        spelled_there = {} #: Hash[String, Hash[[Integer, String], [Hash[Integer, String], Hash[String, String]]]]
        reached = observed.map do |call|
          # What the text spells stands, whatever became of the locals.
          # An if keeps the block one value; `next call` made the checkers
          # read a break of the block type unsolved.
          if unfollowed_lines.include?([call.path, call.line])
            emptied = LiteralArguments.kept(call, (spelled_there[call.path] ||= LiteralArguments.of(texts.fetch(call.path, "")))[[call.line, call.name]] || LiteralArguments::NONE)
            !other_lines.include?([call.path, call.line]) ? collections.clear_arguments(emptied, call) : emptied
          elsif !call.keywords.empty? && computed_keys[call.path].include?([call.line, call.name])
            LiteralArguments.keyless(call)
          else
            call
          end
        end
        reached = reached.map do |call|
          next call unless call.name == "new" && call.receiver == "const" && call.kind != "typed" && (constant = foreign[call.path][call.line])

          call.with(receiver_type: ForeignClasses.type(constant))
        end
        reached = NextArguments.apply(reached, next_arguments, assignments, unfollowed_lines)
        reached = reached.map { collections.arguments(_1) }
        reached = requesting(reached, found_calls, requested, request_closed) unless requested.empty?
        refused_values.merge(RequestValues.refused(found_calls, decisions.parameters, texts)) unless requested.empty?
        paged = page_holds ? page_holds.calls(project.template_calls, project.template_local_writes, lengths) : [] #: Array[Parameters::Call]
        of_defaults, paged = paged.partition { default_values.own?(_1) }
        literals = Parameters.defaults(written_defs, default_values.types(of_defaults))
        paged = paged.map { !_1.keywords.empty? && computed_keys[_1.path].include?([_1.line, _1.name]) ? LiteralArguments.keyless(_1) : _1 }
        paged = paged.map { LibraryObjects.building(_1, built) }
        unless macro_sends.empty?
          by_macro = lambda do |call|
            first = call.arguments.first
            macro_sent = ClosedWorld::SENDS.include?(call.name.to_sym) && first && !%w[sym str].include?(first[0]) && macro_sends.key?([call.path, call.line])
            macro_sent && first ? call.with(arguments: [["sym", first[1]], *call.arguments.drop(1)]) : call
          end #: ^(Parameters::Call) -> Parameters::Call
          reached = reached.map { by_macro.(_1) }
          paged = paged.map { by_macro.(_1) }
        end
        rows = results
        results = as_tuples(results, tuples, ->(tuple) { TupleEnds.kept?(tuple, rows, stored_calls) || TupleEnds.changed?(tuple, observed, assigned, passed) || TupleEnds.renamed?(tuple, observed, project.local_writes(typed), scopes) }) unless tuples.empty?
        results = as_records(results, records, twice, record_changes(observed, assigned, project.local_writes(typed), rows, keyed, handed, own, stored_calls, record_scopes)) unless records.empty?
        results = results.map do |row|
          place = [row.path, row.line] #: [String, Integer]
          type = told.fetch(place, nil)
          next row if type.nil? || reasons.key?(place)

          settled_apart.include?(place) || [row.body, *row.returns].include?("untyped") ? row.with(body: type, returns: [], input: nil) : row
        end
        opened = results
        called = reached
        seen = [results, reached, assignments, paged]
        doubted = unfollowed_lines
        moved = repeat_lines | on_lines
        moved.merge(affected) if affected
        # The defs whose locals or calls the checker may read wrong, though
        # what they give stands apart from that.
        held_back = reasons.keys.to_set | changed_defs | unfollowed.map { |place| place.rpartition(":").then { |path, _, line| [path, line.to_i] } } #: Set[[String, Integer]]
        unchecked = Parameters.words(project.failed.keys.select { checked.include?(_1) }.to_h { [_1, code_text(_1)] })
        unless current.empty?
          current_rows, current_marks = Workspace.current_hidden(CurrentAttributes.decide(current, reached + paged, names + page_names, unchecked, read_only: current_reads, plain: ->(type) { Workspace.current_plain(type) }))
        end
        rounds += 1
        written = assignments.map { [_1.owner.to_s, _1.name] }.uniq #: Array[[String, String]]
        concerns.each { |row| written << [row.owner, row.name] }
        known = written.select { |owner, name| !owner.empty? && writer.declares_variable?(owner.delete_prefix("::"), name) }
        unless block_sites.empty?
          still = BlockSelf.kept(block_sites, observed, core_held, on_lines, yielding:, tests: test_calls)
          sets = sets_of.call(still) if still != kept
          kept = still
        end
        parameter_names = Parameters::Names.new(names + page_names, parameter_defs)
        public_rows = @closed_world ? Parameters.decide_public(open_writers.(publics, reached + paged), reached + paged, names + page_names, unread_words.merge(unchecked), defaults: literals, kept: unshared, indexed: parameter_names) : [] #: Array[Parameters::Decision]
        # What Ruby's own writers store is what the calls of them pass.
        stores = generated.empty? ? [] : Parameters.decide_public(open_writers.(generated, reached + paged), reached + paged, names + page_names, unread_words.merge(unchecked)) #: Array[Parameters::Decision]
        stores = KeptArguments.stores(stores, kept_arguments, assignments, reached_hosts)
        attributes, stored = Workspace.stored(stores, attribute_places)
        assignments += stored
        seen = [results, reached, assignments, paged]
        last_variables = Results.waiting_rows(decisions.variables, assignments, reads, related)
        last_variables = last_variables.map { never_typed.include?([_1.owner, _1.name]) && _1.type.nil? ? _1.with(reason: Results::NEVER_TYPED) : _1 } unless never_typed.empty?
        variables = Results.variables(assignments, declared: known, modules: modules, settled: settled, related: related, attributes: attributes, reads: reads, before: last_variables, unchecked: unchecked,
                                      ancestors: ancestors, hosted: reached_hosts, mixins: hierarchy)
        variables = Results.with_concerns(variables, assignments, concerns, hierarchy, known, attributes:, unchecked:, ancestors:, reads:, before: last_variables)
        rooted = Workspace.written_by_every(assignments, attributes, everywhere)
        # A view's variable takes its controllers' types, so the writes the
        # checker does not see withhold the controllers' rows first.
        withheld = lambda do |held|
          held = with_specs.call(Workspace.set_writes(held, sets, related, hierarchy: reached_hosts, unread: written_apart))
          held = Workspace.set_writes(held, unshown, related, by: "the writer that a call makes")
          held = Workspace.set_writes(held, unsaid, related, by: "code that the checker does not read", hierarchy: reached_hosts)
          Workspace.set_writes(held, rooted, by: "a method of every object")
        end #: ^(Array[Results::Variable]) -> Array[Results::Variable]
        variables = withheld.call(variables)
        views ||= @page_views = view_variables(texts, facts, ahead)
        if views
          view_lands = ->(reader, by) { Receivers.lands?(reached_hosts, reader.delete_prefix("::"), by.delete_prefix("::")) } #: ^(String, String) -> bool
          own_mixed = ->(klass, name) { Receivers.mixed_into?(reached_hosts, klass.delete_prefix("::"), name.delete_prefix("::")) } #: ^(String, String) -> bool
          variables += views.variables(variables, assignments, lands: view_lands, mixed: own_mixed, settled: ->(row) { foreign_writes(withheld.call([row])).fetch(0) })
        end
        variables = foreign_writes(variables)
        variables = with_specs.call(Workspace.set_writes(variables, sets, related, hierarchy: reached_hosts, unread: written_apart))
        variables = Workspace.set_writes(variables, unshown, related, by: "the writer that a call makes")
        variables = Workspace.set_writes(variables, unsaid, related, by: "code that the checker does not read", hierarchy: reached_hosts)
        variables = Workspace.set_writes(variables, rooted, by: "a method of every object")
        variables = Workspace.mixed_writes(variables, assignments, mixins, modules, writers: attributes)
        open_why = Workspace.open_writers(stores)
        variables = variables.map { |row| row.type ? row : row.with(reason: Workspace.with_writer(row.reason, row.owner, open_why)) } unless open_why.empty?
        shown_writes = assignments.map { [_1.owner.to_s.delete_prefix("::"), _1.name, "#{_1.path}:#{_1.line}", _1.type] } + attributes.map { |owner, name| [owner.delete_prefix("::"), name, "an attribute writer of #{owner}", nil] } #: Array[[String, String, String, String?]]
        variables = Placed.agreed(Placed.settle(variables, shown_writes, reached_hosts, placed), reached_hosts)
        variables = ClassState.reached(variables, assignments, reached_hosts)
        variables = ClassState.decide(variables, assignments, class_state, sets: [sets, ClassState.landing(reached_hosts, unshown)], any_writer:, hierarchy: reached_hosts)
        found = Results::Decisions.new(
          methods: Results.decide(methods, results, away: away, in_blocks: in_blocks, raising: ending, supers: module_supers, under: under, early: called_early, unfollowed: unfollowed, loose: loose, memos: Workspace.memos(memo_ends, assignments), readers: readers, variables: variables, forwards: forwards, unforwarded: unforwarded,
                                   class_forwards: class_forwards, class_unforwarded: class_unforwarded,
                                   delegations: delegations, undelegated: undelegated, nil_answers: nil_methods, written: readers_written, aliases: aliases,
                                   writers: kept_arguments, viewed: viewed,
                                   overridden_below: lambda do |klass, mname|
                                     base = klass.delete_prefix("::")
                                     base_lineage = writer.lineage_of("::#{base}").to_set
                                     writer.below(base).any? do |sub|
                                       writer.defines?(sub, false, mname) ||
                                         declared.answers?(sub, :instance, mname) ||
                                         writer.late(sub, false, mname) ||
                                         (writer.lineage_of("::#{sub}") - base_lineage.to_a).any? do |extra|
                                           writer.defines?(extra, false, mname) || declared.answers?(extra, :instance, mname)
                                         end
                                     end
                                   end,
                                   macro_delegations: macro_delegations) + current_rows,
          variables: variables,
          parameters: Parameters.decide(takers, reached + paged, names + page_names, elsewhere: unread_calls, unchecked: unchecked,
                                                                     fitted: fitted, defaults: literals, kept: unshared, indexed: parameter_names) + public_rows +
                      (performed ? performed.decide(reached + paged, names + page_names, unread_words.merge(unchecked), unchecked, literals) : []) +
                      (views && @partial_locals ? partial_locals.rows(facts.templates, reached + paged) { views.renders_of(_1) } : []),
          interfaces: [],
          blocks: decisions.blocks,
          answers: [],
          library: decisions.library,
          read: [],
          untyped_answers: alike
        )
        # Parameters names the rests of a delegate too where Ruby or a gem may
        # call its name. One row says why.
        handed_on = delegate_rests(delegations, handing, undelegated, writer)
        places = handed_on.to_set { [_1.owner, _1.method, _1.parameter] }
        found = found.with(methods: found.methods.map { |row| (takes = row.singleton ? nil : handing[[row.owner, row.name]]) ? row.with(takes:) : row },
                           parameters: found.parameters.reject { handing.key?([_1.owner, _1.method]) || places.include?([_1.owner, _1.method, _1.parameter]) } + handed_on)
        found = without_requests(found, refused_values) unless refused_values.empty?
        found = found.with(methods: with_supers(found.methods, results, supers, facts)) unless supers.empty?
        found = found.with(methods: found.methods.map { |row| row.type ? row : row.with(reason: Workspace.with_writer(row.reason, row.owner, open_why)) }) unless open_why.empty?
        unless reasons.empty?
          withheld = {} #: Hash[[String, String, bool], String]
          results.each do |row|
            why = reasons.fetch([row.path, row.line], nil)
            withheld[[row.owner.to_s, row.name, row.singleton]] = why if why
          end
          found = found.with(methods: found.methods.map do |row|
            why = withheld.fetch([row.owner, row.name, row.singleton], nil)
            why ? row.with(type: nil, reason: why, pure: false) : row
          end)
        end
        found = Workspace.answering_views(found, asked_of_views)
        found = Workspace.bodied(found, bodied) unless bodied.empty?
        found = Workspace.without_moving(found, moving) unless moving.empty?
        named_same = raising_next == raising
        raising = raising_next
        if named_same && had_notes == local_notes.notes && Results.settled?(decisions, found) && !again
          # A cycle of variables that met a value with no type yet starts
          # again now that what it reads has settled, once for each.
          stuck = Results.stuck(assignments, reads, decisions.variables).reject { restarted.include?([_1.owner, _1.name]) }
          unless stuck.empty?
            restarted.merge(stuck.map { [_1.owner, _1.name] })
            decisions = decisions.with(variables: decisions.variables - stuck)
            earlier = nil
            last = rounds + ROUNDS
            next
          end
          never = Results.never_typed(assignments, reads, decisions.variables, related).reject { never_typed.include?([_1.owner, _1.name]) }
          unless never.empty?
            never_typed.merge(never.map { [_1.owner, _1.name] })
            earlier = nil
            last = rounds + ROUNDS
            next
          end
          # The types of a list's elements are asked for once the types
          # they read have settled, and the rounds go on from the tuples,
          # since a caller of one may gain a type or lose one.
          wanted = lists_to_ask(listed, results, decisions, methods, asked)
          hashes = hashes_to_ask(keyed, results, decisions, methods, asked)
          unless wanted.empty? && hashes.empty?
            asked.merge(wanted.keys, hashes.keys)
            questions = decisions.with(methods: decisions.methods.map do |row|
              asker = [row.owner, row.name, row.singleton] #: [String, String, bool]
              list = wanted.fetch(asker, nil)
              next row.with(type: TupleEnds.asked(list[0], list[1])) if list

              keys = hashes.fetch(asker, nil)
              keys ? row.with(type: RecordEnds.asked(keys), reason: nil) : row
            end)
            project.reread_signatures(write_wanted(read.call(reading.files_for(unwritten.call(questions), hypotheses: @hypotheses))))
            answers = with_known_keys(project, project.results(typed), sure)
            given = tuples_given(answers, wanted)
            tuples.merge!(wanted.slice(*given.keys))
            rows = records_given(answers, results, hashes, twice)
            records.merge!(hashes.slice(*rows.keys))
            given = given.merge(rows)
            decisions = decisions.with(methods: decisions.methods.map { |row| (type = given.fetch([row.owner, row.name, row.singleton], nil)) ? row.with(type: type, reason: nil) : row })
            last = rounds + ROUNDS
            next
          end
          # A block's own code may settle more once the checker knows what it is
          # handed, and that is asked again under what then settles, until the
          # types that the decisions stand on are the ones that they give.
          handed_now = handed_blocks(decisions, methods, opened.reject { in_blocks.include?("#{_1.path}:#{_1.line}") }, texts, writer, project, doubted | held_back, called, local_notes.notes, yielded)
          project.locals_at(local_notes.notes)
          handed_now = handed_now.reject { |row| row.types.all?("untyped") }
          if handed_now.to_set != decisions.blocks.to_set
            last = rounds + ROUNDS if unhanded.nil?
            unhanded ||= decisions
            earlier = nil
            decisions = decisions.with(blocks: handed_now)
            next
          end
          # A body may read what no signature types, and what it gives may
          # type a call that the rounds then follow. It stands on their
          # types and they on it, so it is read again until it gives the
          # same.
          if ahead_later && asking
            unbodied ||= decisions
            stripped = Workspace.unbodied(decisions, bodied)
            read_now = read_from_bodies(stripped, methods, texts, apart, writer, project, facts, ahead_later, held_unseen)
            if read_now.to_set != bodied.to_set
              bodied = read_now
              last = rounds + ROUNDS
              earlier = nil
              decisions = Workspace.bodied(stripped, bodied)
              next
            end
          end
          # A guard keeps a nil from a read, by the types of the values that
          # are written, and those may stand on such a read. So the notes are
          # made again until they are the ones that the types stand on, and
          # none stands where they do not settle.
          if guards && guard_asks < GUARD_ASKS
            guard_asks += 1
            lines = local_notes.notes.merge(widened.lines) { |_, one, other| one.merge(other) }.transform_values { _1.keys.to_set }
            told_now = guards.call(unwritten.call(decisions), lines)
            told_now = told_now.clear if guard_asks == GUARD_ASKS && told_now != guarded
            if told_now != guarded
              without = unguarded || decisions
              unguarded = without
              guarded = told_now
              project.held_at(guarded)
              last = rounds + ROUNDS
              earlier = nil
              decisions = without if guarded.empty?
              next
            end
          end
          decisions = decisions.with(variables: Results.explain_concerns(decisions.variables, assignments, concerns))
          break
        end

        # A round that gives what the one before the last gave will give the
        # last one's again: a type that takes its own reason away comes and
        # goes, and more rounds settle nothing.
        circles = named_same && !again && !earlier.nil? && Results.settled?(earlier, found)
        if circles
          # Two variables that read each other may take turns: each round
          # gives a type to the one that read the other's type in the round
          # before. The rounds go on once from the types of both, and stand
          # on them only if a round then gives the same ones.
          turns = Results.taking_turns(decisions.variables, found.variables).reject { restarted.include?([_1.owner, _1.name]) }
          unless turns.empty?
            restarted.merge(turns.map { [_1.owner, _1.name] })
            typed_rows = turns.to_h { [[_1.owner, _1.name], _1] }
            decisions = found.with(variables: found.variables.map { typed_rows.fetch([_1.owner, _1.name], _1) })
            project.locals_at(local_notes.notes)
            earlier = nil
            last = rounds + ROUNDS
            next
          end
        end
        # A type that grows may never end, so those rounds have a number.
        grows = Results.grew?(decisions, found) || (rounds < LONGEST && Results.grown?(decisions, found))
        ends = circles || (rounds >= last && !grows)
        if ends && unhanded && !yielded.empty?
          # What the blocks are handed did not settle, so nothing stands on it.
          decisions = unhanded
          yielded = {}
          earlier = nil
          last = rounds + ROUNDS
          next
        end
        if ends && !bodied.empty?
          # Nor does anything stand on bodies whose types did not settle.
          decisions = unbodied || decisions
          bodied = []
          asking = false
          earlier = nil
          last = rounds + ROUNDS
          next
        end
        if ends && !guarded.empty?
          # Nor on notes whose types did not settle.
          decisions = unguarded || decisions
          guarded = {}
          guard_asks = GUARD_ASKS
          project.held_at(guarded)
          earlier = nil
          last = rounds + ROUNDS
          next
        end
        if ends
          # The types that still moved are not ones the checker accepted
          # the code at, so only the ones two rounds agree on stand.
          # The rest may stand on a type that goes away here, so the rounds
          # go on without it until they settle.
          bounded = true
          more = Workspace.moving(decisions, found) - moving
          decisions = Workspace.without_moving(found, moving.merge(more)).with(blocks: [], library: decisions.library)
          break if more.empty?

          project.locals_at(local_notes.notes)
          earlier = nil
          last = rounds + ROUNDS
          next
        end
        earlier = decisions
        decisions = found
        project.locals_at(local_notes.notes)
      end
      @inference_round = nil
      @round_progress&.advance(nil)
      @round_progress&.preview do
        needed(writer.files_for(decisions, hypotheses: @hypotheses), facts, declared, outlines, decisions, writes, project)
      end
      if judged
        # The files stay as the run that settled left them.
        # What the checker says before that is what the leaks are read from,
        # with the signatures of a round: the guards have written others.
        project.locals_at(local_notes.notes)
        project.reread_signatures(write_wanted(read.call(reading.files_for(unwritten.call(decisions), hypotheses: @hypotheses))))
        asked = [project.results(typed), project.calls(typed) + project.template_calls, project.assignments(typed)] #: [Array[Results::Result], Array[Parameters::Call], Array[Results::Assignment]]
        # Save coverage before the ensure block resets the checker.
        unchecked = (checked - typed) | project.unchecked_sources(typed) | project.unchecked_templates
        more = {} #: Hash[[String, String, String], Array[String]]
        said_names = names + page_names
        every_call = called + (seen ? seen[3] : [])
        lines = judged_lines
        # All methods start with the same calls and names. Once a site is
        # removed, neither index describes the remaining evidence.
        initial_calls = Parameters.sorted(every_call)
        initial_names = Parameters::Names.new(said_names, parameter_defs)
        asking_rules = [[takers, true], [open_writers.(publics, every_call), false]] #: Array[[Array[Parameters::Method], bool]]
        asking_rules.each do |asked_methods, own|
          asked_methods.each do |method|
            next unless lines.include?([method.owner.delete_prefix("::"), method.name])

            # After reporting a call by name, inspect ordinary calls too.
            Leaks.behind(method, said_names, every_call) do |one, some_names, some_calls, unread, gone, except|
              remaining = Leaks.remaining(unshared, one.owner, !own && one.name.start_with?("self."), gone, except:)
              sorted_calls = gone.empty? ? initial_calls : Parameters.sorted(some_calls)
              indexed = gone.empty? ? initial_names : Parameters::Names.new(some_names, parameter_defs)
              if own
                Parameters.decide([one], some_calls, some_names, elsewhere: (unread_calls if unread), fitted:, defaults: literals, kept: remaining, sorted: sorted_calls, indexed:)
              else
                Parameters.decide_public([one], some_calls, some_names, unread ? unread_words : {}, defaults: literals, kept: remaining, sorted: sorted_calls, indexed:)
              end
            end.each { |parameter, why| more[[method.owner.delete_prefix("::"), method.name, parameter]] = why }
          end
        end
        # Contextual typing can prevent generating a generic writer signature.
        # When checking a handwritten one, only the writer's behavior matters.
        writers = KeptArguments.decide(methods, late, open: Set.new, ancestors: ancestors, booted: ruby_writers(facts))
        # Keeping the input describes one implementation. An override
        # may answer the same call and return an unrelated value.
        writers = writers - methods.filter_map do |method|
          next if method.family.empty? && !method.replaced && !method.taken

          [method.owner, method.name, method.singleton] #: [String, String, bool]
        end
        # A constant read by its short name may find a different value
        # under a surrounding namespace, or one assigned by a test.
        nested = (outlines + facts.namespaces).map { _1.name.delete_prefix("::") }.grep(/::/).to_set { _1.split("::").last.to_s }
        simple = classes.reject { _1.include?("::") || nested.include?(_1) || facts.stand_ins.include?(_1) }.to_a
        known_classes = simple - ClosedWorld.constants_given(every_text.values, simple, beside: true)
        # The checker sees the handwritten types again in asked. The
        # reasons, however, refer to the values of the last rule round.
        fillings = keyed_writers&.fillings(generated, seen ? seen[1] + seen[3] : [], around) || {}
        accessors = definitions.select { _1.label.match?(/\A[cm]attr_(accessor|reader)\z/) }
        inputs = seen && Leaks::Inputs.new(mutations:, fillings:, accessors:, methods:, results: seen[0], writes: seen[2], settled:)
        # A gem's tests and scripts can reopen a class even though left_out
        # limits inference to the checked directories.
        # A Ruby script containing just a constant assignment can look
        # like a settings file. It can still replace a guard namespace.
        scripts = code_texts.first.slice(*tool_files.to_a).select do |path, text|
          # Extensionless scripts include dotfiles such as .simplecov.
          kind = File.extname(path)
          (kind.empty? || RUBY_KINDS.include?(kind) || CODE_KINDS.include?(kind) || path.start_with?("bin/", "exe/", "script/")) &&
            text.match?(/\b[A-Z]\w*\s*(?:\|\||&&)?=/) && Trees.of(text).success?
        end
        outside = scripts.merge(other_texts(whole.keys))
        outside_writes = Leaks.outside_writes(outside)
        sources = (plain? ? outside : scripts).merge(whole)
        inventory = Redefined.definitions(sources)
        parents, nested, unmixed = Leaks.entry_classes(hierarchy.parents, sources.values, nested)
        class_tests = ClassTests.new(sources, facts.stand_ins, Interfaces.replaced(inventory, sources, held_names))
        other_each = Interfaces.replaced_on_lists(inventory, sources, facts.namespaces).call(:each)
        dynamic_constants = sources.each_value.any? { _1.match?(/\b(?:remove_const|const_missing|const_set|autoload)\b/) }
        jobs = deliveries ? deliveries[:jobs].to_set(&:owner) : Set.new #: Set[String]
        mailers = deliveries ? deliveries[:mailers].to_h { |action| [[action.owner, action.name], action.forwarders] } : {} #: Hash[[String, String], Array[String]]
        @judged = Leaks::Judged.new(jobs:, mailers:, unchecked:, dynamic_constants:, outside_writes:, parents:, nested:, unmixed:, inventory:, named:, other_each:, inputs:, class_tests:, records: record_classes, classes: known_classes.to_set, writers:, decisions:, more:, seen: asked, rounds:)
        return Settled.new(decisions:, rounds:, touched: [], bounded:)
      end
      project.locals_at({})
      decisions = decisions.with(
        methods: decisions.methods.map { (type = _1.type) ? _1.with(type: RecordEnds.as_rbs(type)) : _1 }
      ) unless records.empty?
      project.widened_at({})
      # with_blocks writes them again, once a check speaks against none.
      decisions = decisions.with(blocks: []) unless decisions.blocks.empty?
      # Each step below starts with what a check says of the decisions that
      # the step before it ended with, so the last answer is kept. Other
      # signatures may have been written since, and they are put back.
      heard = nil #: [Results::Decisions, Array[Diagnostic]]?
      hinted = lambda do |tried|
        next [] unless check

        project.returning_nil(false)
        write_wanted(current_marked.call(writer.files_for(tried, hypotheses: @hypotheses)))
        if (last_heard = heard) && last_heard.first == tried
          project.reread
          next last_heard.last
        end

        rows = check.call(tried, false, true) + check.call(tried, true, true)
        heard = [tried, rows]
        rows
      end #: ^(Results::Decisions) -> Array[Diagnostic]
      decisions = with_bot(decisions, methods, opened, texts, writer, facts, &hinted) if check
      decisions = fitting_requests(decisions, texts, &hinted) if check && !requested.empty?
      if check && seen
        open = redefined.merge(named, wrapped)
        # The interfaces are held to what a check says, and a check joins
        # types as the checker does.
        project.exact_joins(false)
        # What Results decides where some writes have another type, with
        # all that takes a type away (Stored).
        decide = lambda do |assignments; written, known, rows|
          written = assignments.map { [_1.owner.to_s, _1.name] }.uniq #: Array[[String, String]]
          concerns.each { |row| written << [row.owner, row.name] }
          known = written.select { |owner, name| !owner.empty? && writer.declares_variable?(owner.delete_prefix("::"), name) }
          rows = Results.variables(assignments, declared: known, modules:, settled:, related:, attributes:, reads:, before: decisions.variables, ancestors:, mixins: hierarchy)
          rows = Results.with_concerns(rows, assignments, concerns, hierarchy, known, attributes:, unchecked: {}, ancestors:, reads:, before: decisions.variables)
          Workspace.mixed_writes(Workspace.set_writes(foreign_writes(rows), sets, related), assignments, mixins, modules)
        end #: ^(Array[Results::Assignment]) -> Array[Results::Variable]
        keeping = (Keeping.new(assignments: seen[2], readers:, decide:) if project.failed.empty?)
        project.untyped_answers({})
        decisions = decisions.with(interfaces: interfaces(decisions, writer, facts, methods, texts, read_pages, apart, seen[1], seen[3], doubted, moved, open, keeping, project.only_read) do |tried|
          project.returning_nil(false)
          write_wanted(current_marked.call(writer.files_for(tried, hypotheses: @hypotheses)))
          [check.call(tried, false), check.call(tried, true)]
        end)
      end
      # What the bodies give comes back below, where none of these rules gives
      # a type: a value that no call reads is void, whatever its body gives.
      decisions = Workspace.unbodied(decisions, bodied)
      ruled = decisions
      decisions = with_void(decisions, methods, opened, called, texts, writer, facts, declared) unless plain?
      decisions = with_literals(decisions, methods, opened, texts, &hinted) if check
      decisions = with_same(decisions, methods, opened, texts, writer, facts, &hinted) if check
      decisions = decisions.with(parameters: KeptArguments.taken(decisions.methods, decisions.parameters, decisions.variables))
      decisions = decisions.with(methods: KeptArguments.held(decisions.methods, decisions.variables))
      if check
        again = lambda do |tried|
          project.reread_signatures(write_wanted(writer.files_for(tried, hypotheses: @hypotheses)))
          calls_by_own_names(project.calls(typed))
        end #: ^(Results::Decisions) -> Array[Parameters::Call]
        decisions = with_answers(decisions, methods, opened, called, texts, apart, writer, declaring, again, &hinted)
      end
      if asking || !decisions.library.empty?
        pages = facts.templates.to_h { [_1.path, _1.code.to_s] }
        read_now = decisions.library.map { NewLines::Written.new(owner: _1.owner, name: _1.name, singleton: _1.singleton, type: _1.type.to_s, values: []) }
        still_open = decisions.methods.reject(&:type).to_set { [_1.owner, _1.name, _1.singleton] } | decisions.variables.reject(&:type).to_set { [_1.owner, _1.name, false] } #: Set[[String, String, bool]]
        read_now += bodied.select { still_open.include?([_1.owner, _1.name, _1.singleton]) }
        around = pages.merge(texts).transform_values { NewLines.scopes(_1) }
        decisions = without_new_lines(decisions, read_now, around, libraries: true, &hinted)
        decisions = without_followers(decisions, unbodied, ruled, bodied, around, &hinted) if unbodied && !bodied.empty?
      end
      decisions = with_lost_keys(decisions, methods, opened, texts, &hinted) if check
      decisions = with_blocks(decisions, ruled, methods, opened.reject { in_blocks.include?("#{_1.path}:#{_1.line}") }, texts, writer, project, doubted | held_back, called, local_notes.notes, yielding_texts, &hinted) if check
      if check
        exits = lambda do |tried, places|
          project.reread_signatures(write_wanted(writer.files_for(tried, hypotheses: @hypotheses)))
          project.printed_exits(places)
        end #: ^(Results::Decisions, Set[[String, Integer, String]]) -> Hash[[String, Integer, String], Array[String]]
        decisions = with_block_answers(decisions, ruled, methods, opened, texts, facts, writer, doubted | held_back, exits, &hinted)
      end
      decisions = steadied(decisions, methods, opened, called, texts, readers, declared, facts) if seen
      decisions = Workspace.clear_current(decisions) unless current.empty?
      decisions = Workspace.answering_views(decisions, asked_of_views)
      decisions = decisions.with(read: Workspace.read_places(decisions, bodied))
      # Compare the same final decisions on cold runs and cache hits.
      observe_core(decisions.variables, decisions.methods, texts) { [facts, seen ? seen.fetch(2) : []] }
      marked = write_wanted(needed(Signatures.answering_files(writer.files_for(decisions, hypotheses: @hypotheses), decisions.untyped_answers), facts, declared, outlines, decisions, writes, project))
      project.reread_signatures(marked) unless marked.empty?
      # The rounds write files that the end writes back.
      touched = (before.keys | written_signatures).reject { before[_1] == held_text(_1) }
      write_decisions(key, decisions) if key
      write_ledger(decisions, seen, texts, readers, delegations, aliases, methods, writer.hypotheses) if seen && ENV["SIGFACTORY_LEDGER"] == "1"
      Settled.new(decisions: decisions, rounds: rounds, touched: touched.sort, bounded: bounded)
    ensure
      @body_signatures.clear
      @inference_round = nil
      project.returning_nil(false)
      project.plain_inference(false) if plain?
      project.generic_tails(false)
      project.locals_at({})
      project.widened_at({})
      project.exact_joins(false)
      project.untyped_answers({})
    end

    # The decisions with a mark on each result that can be nil and gives the
    # same value twice (SteadyResults).
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs calls: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    # @rbs readers: Hash[[String, String], String]
    # @rbs declared: Declarations
    # @rbs facts: Facts
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Array[Parameters::Call], Hash[String, String], Hash[[String, String], String], Declarations, Facts) -> Results::Decisions
    def steadied(decisions, methods, results, calls, texts, readers, declared, facts)
      return decisions if decisions.methods.none? { SteadyResults.nilable?(_1.type) }

      nodes = Hash.new { |all, path| all[path] = Workspace.defs_by_line(texts.fetch(path)) } #: Hash[String, Hash[Integer, Prism::DefNode]]
      defs = {} #: Hash[String, [String, Prism::DefNode]?]
      results.each do |row|
        next unless texts.key?(row.path)

        name = "#{row.owner}#{row.singleton ? "." : "#"}#{row.name}"
        node = nodes[row.path][row.line]
        defs[name] = defs.key?(name) || node.nil? ? nil : [row.path, node]
      end
      known = Signatures.reader_declarations(facts).first | readers.each_key.map { |owner, name| "#{owner}##{name}" }.to_set |
              decisions.methods.select { _1.pure && !_1.singleton }.to_set { "#{_1.owner}##{_1.name}" }
      families = methods.reject(&:singleton).to_h { |method| ["#{method.owner}##{method.name}", method.family.map { |owner| "#{owner}##{method.name}" }] } #: Hash[String, Array[String]]
      decisions.with(methods: SteadyResults.mark(decisions.methods, defs, calls, known, families))
    end

    # The defs of a text by the line each starts on; none for a line that
    # holds two.
    # @rbs text: String
    #: (String) -> Hash[Integer, Prism::DefNode]
    def self.defs_by_line(text)
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      defs = nodes.filter_map { _1 if _1.is_a?(Prism::DefNode) }
      shared = defs.map { _1.location.start_line }.tally
      defs.to_h { [_1.location.start_line, _1] }.select { |line, _| shared[line] == 1 }
    end

    # What Results says of a result that every hold on its method let
    # through and only its body leaves untyped.
    ENDS_UNTYPED = /\A(?:its body never returns a value|the value its body ends with\b)/ #: Regexp

    # The decisions with `bot` for each method that always raises
    # (BotResults): the smallest set in which each way through a body ends
    # in Kernel's raise or in a call on self that only methods of the set
    # answer. It comes after the rounds, so no other type stands on it, and
    # only those stay that no line of a check speaks against
    # (without_new_lines): the checkers take `name ||= stop!` for a bot.
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Hash[String, String], Signatures::Writer, Facts) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def with_bot(decisions, methods, results, texts, writer, facts, &check)
      names, owners, = kernels_raises(texts.keys, facts, writer)
      return decisions unless (BotResults::RAISES - names).empty?

      ends = texts.transform_values { BotResults.of(_1) }.reject { |_, found| found.empty? } #: Hash[String, Hash[Integer, Array[Array[String]]]]
      places = results.group_by { [_1.owner.to_s, _1.name, _1.singleton] }
      open = decisions.methods.select { _1.type.nil? && _1.reason.to_s.match?(ENDS_UNTYPED) }.to_set { [_1.owner, _1.name, _1.singleton] }
      named = methods.group_by { [_1.name, _1.singleton] }
      asked = {} #: Hash[[String, String, bool], [Results::Method, Array[Array[String]]]]
      methods.each do |method|
        key = [method.owner, method.name, method.singleton] #: [String, String, bool]
        found = places.fetch(key, []) #: Array[Results::Result]
        place = found.first
        next if place.nil? || found.size > 1 || !open.include?(key)

        lists = ends[place.path]&.fetch(place.line, nil) or next
        owner = method.owner.delete_prefix("::")
        next unless owners.include?([owner, method.singleton ? :singleton : :instance]) && writer.unshadowed?(owner, method.singleton, BotResults::RAISES)

        asked[key] = [method, lists] unless writer.library_above?(owner, method.singleton, method.name)
      end
      bots = Set.new #: Set[[String, String, bool]]
      stops = lambda do |key|
        method, lists = asked.fetch(key)
        lists.any? { |names| names.all? { |name| only_bots?(name, method, named.fetch([name, method.singleton], []), bots, writer) } }
      end #: ^([String, String, bool]) -> bool
      loop do
        more = asked.keys.select { |key| !bots.include?(key) && stops.call(key) }
        break if more.empty?

        bots.merge(more)
      end
      # A caller may hold an object of any class of the family.
      loop do
        lost = bots.reject { |key| asked.fetch(key)[0].family.all? { bots.include?([_1, key[1], key[2]]) } && stops.call(key) }
        break if lost.empty?

        bots.subtract(lost)
      end
      left = bots.map { |owner, name, singleton| NewLines::Written.new(owner: owner, name: name, singleton: singleton, type: "bot", values: []) }
      without_new_lines(decisions, left, texts.transform_values { NewLines.scopes(_1) }, &check)
    end

    # Whether each method that may answer the name on the method's self is
    # one of the bots, and one surely does.
    # @rbs name: String
    # @rbs method: Results::Method
    # @rbs others: Array[Results::Method]
    # @rbs bots: Set[[String, String, bool]]
    # @rbs writer: Signatures::Writer
    #: (String, Results::Method, Array[Results::Method], Set[[String, String, bool]], Signatures::Writer) -> bool
    def only_bots?(name, method, others, bots, writer)
      owner = method.owner.delete_prefix("::")
      return false if writer.library_above?(owner, method.singleton, name)

      side = method.singleton ? :singleton : :instance #: Symbol
      met = others.select { writer.meet?(owner, _1.owner.delete_prefix("::"), side) }
      met.all? { bots.include?([_1.owner, _1.name, _1.singleton]) } && met.any? { _1.owner == method.owner || (!method.singleton && writer.held_with?(owner, _1.owner.delete_prefix("::"))) }
    end

    # The decisions with `void` for each untyped method whose value nobody
    # reads (VoidResults). It comes after the rounds, since it stands on no
    # type and gives none to a caller.
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs calls: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    # @rbs declared: Declarations
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Array[Parameters::Call], Hash[String, String], Signatures::Writer, Facts, Declarations) -> Results::Decisions
    def with_void(decisions, methods, results, calls, texts, writer, facts, declared)
      untyped = decisions.methods.select { _1.type.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      decided = decisions.methods.to_set { [_1.owner, _1.name, _1.singleton] }
      places = results.group_by { [_1.owner.to_s, _1.name, _1.singleton] }.transform_values { |rows| rows.map { [_1.path, _1.line] } } #: Hash[[String, String, bool], Array[[String, Integer]]]
      actions = {} #: Hash[[String, Integer], Array[String]]
      routed = facts.routes.to_set { [_1.controller, _1.action] }
      facts.controllers.each do |controller|
        mailer = writer.holds?(controller.name.delete_prefix("::"), "ActionMailer::Base") || controller.name == "ActionMailer::Base"
        controller.defined.each do |action, place|
          next unless routed.include?([controller.name, action]) || (mailer && controller.actions.include?(action))

          (actions[[place.path, place.line]] ||= []).concat(controller.arounds.select { _1.runs?(action) }.map { _1.method.to_s })
        end
      end
      hidden = facts.namespaces.flat_map { |space| space.defined_methods.select { _1.visibility == "private" }.map { |one| ["::#{space.name.delete_prefix("::")}", one.name, one.singleton] } }.to_set
      shown = facts.namespaces.flat_map { |space| space.defined_methods.select { _1.visibility == "public" }.map { |one| ["::#{space.name.delete_prefix("::")}", one.name, one.singleton] } }.to_set
      # The call's lexical owner is the API class. The checker sees the
      # endpoint and the helper module that actually supplies the method.
      helpers = Set.new #: Set[String]
      if (endpoints = facts.endpoints)
        modules = endpoints.helpers.flat_map(&:modules).to_set
        calls.each do |call|
          next unless call.kind == "typed" && !call.receiver && call.reached.size == 1 && endpoints.files.include?(call.path)

          target = call.reached.fetch(0)
          owner, _, name = target.rpartition("#")
          helpers << target if name == call.name && modules.include?(owner.delete_prefix("::"))
        end
      end
      routed_helpers = Set.new #: Set[String]
      asked = methods.filter_map do |method|
        key = [method.owner, method.name, method.singleton] #: [String, String, bool]
        next if method.declared || method.taken
        # A type that the body gives stays, and a method above it can be
        # void beside it. The typed one is asked about too: a call may reach
        # either, and its `super` hands the value of the one above on.
        family = method.family.map { [_1, method.name, method.singleton] } #: Array[[String, String, bool]]
        next unless [key, *family].any? { untyped.include?(_1) } && family.all? { decided.include?(_1) }
        next if declared.interface_method?(method.name)

        name = method.owner.delete_prefix("::")
        found = places.fetch(key, []) #: Array[[String, Integer]]
        action = !method.singleton && !found.empty? && found.all? { actions.key?(_1) }
        job = method.name == "perform" && !method.singleton && writer.held_with?(name, VoidResults::JOB)
        moves = VoidResults::MIGRATES.include?(method.name) && !method.singleton && writer.holds?(name, VoidResults::MIGRATION)
        listens = !method.singleton && writer.held_with?(name, VoidResults::CHANNEL) &&
          (VoidResults::SUBSCRIBES.include?(method.name) || (shown.include?(key) && !writer.library_above?(name, false, method.name))) #: bool
        connects = VoidResults::CONNECTS.include?(method.name) && shown.include?(key) && !method.singleton && writer.held_with?(name, VoidResults::CONNECTION) #: bool
        # What runs a job or a channel drops the value of any body that
        # answers, so one that a text puts ahead changes nothing there.
        next if method.replaced && !job && !listens && !connects
        unless action || job || moves || listens || connects
          next if method.library || writer.library_adds?(name, method.singleton, method.name)
          if writer.library_above?(name, method.singleton, method.name)
            target = "#{method.owner}##{method.name}"
            next if method.singleton || !helpers.include?(target) || writer.library_above?(name, false, method.name, endpoint: true)

            routed_helpers << target
          end
        end

        through = if moves then VoidResults::RUNS_MIGRATION
                  elsif job then VoidResults::RUNS_JOB
                  elsif listens then VoidResults::RUNS_CHANNEL
                  elsif connects then VoidResults::RUNS_CONNECTION
                  else VoidResults::RUNS_ACTION
                  end
        VoidResults::Asked.new(owner: method.owner, name: method.name, singleton: method.singleton, places: found, hidden: hidden.include?(key), action: action || moves || job || listens || connects,
                                through:, arounds: found.flat_map { actions.fetch(_1, []) }.uniq)
      end
      types = calls.group_by { [_1.path, _1.line, _1.name] }.transform_values { |rows| rows.map { _1.receiver_type || "untyped" }.uniq } #: Hash[[String, Integer, String], Array[String]]
      reader = void_reader(texts, writer, facts, types)
      related = meeting(writer)
      # A macro of a concern runs on the class itself.
      called = ->(one, other) { related.call(one, other) || writer.class_answers?(one.to_s.delete_prefix("::"), other.delete_prefix("::")) } #: ^(String?, String) -> bool
      dropped = reader.dropped(asked, related, called:, helpers: routed_helpers).to_set { [_1.owner, _1.name, _1.singleton] } & untyped
      decisions.with(methods: decisions.methods.map { |row| dropped.include?([row.owner, row.name, row.singleton]) ? row.with(type: "void", reason: nil) : row })
    end

    # The calls that reach no instance method of the app's controllers,
    # though their receiver may have no type (ApartCalls), as a rename tool
    # reads them: every text they were read from with a digest, and the calls
    # by method name and by the path that calls.json gives the text. A
    # template is read at its compiled path, whose line 1 starts with what
    # Templates writes in front.
    #
    # The rounds ask the same reader which results are void, and take code from
    # outside to change nothing, and a send to call by the names of the app's
    # own callers alone. So does this, and the rows name both premises: without
    # them one `load ARGV.first` in a script leaves no row.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    # @rbs pages: Array[Templates::Read]
    #: (Hash[String, String], Facts, Signatures::Writer, Array[Templates::Read]) -> Hash[String, untyped]
    def apart_calls(texts, facts, writer, pages)
      Redefined.from_bodies(on: @outside_code) { knowing(texts.keys, facts) { apart_rows(texts, facts, writer, pages) } }
    end

    # The calls that stand on a record of Active Record or on nil, though the
    # checker knows no type for what they stand on (RecordCalls), as a rename
    # tool reads them: the class, and the calls by method name and by the path
    # that calls.json gives the text. None where a text of the app may keep
    # another object in an association, or where a class below the model that
    # the boot did not hold may answer the name.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    # @rbs &calls: (Regexp) -> [Array[Hash[String, untyped]], Hash[String, String]] -- what the checker found in the texts with one of the names, and each text as it read it
    #: (Hash[String, String], Facts, Signatures::Writer) { (Regexp) -> [Array[Hash[String, untyped]], Hash[String, String]] } -> Array[Hash[String, untyped]]
    def record_calls(texts, facts, writer)
      known = facts.models.to_set(&:name)
      readers = facts.polymorphic_readers.flat_map do |model, names|
        below = writer.below(model)
        next [] unless known.include?(model) && below.all? { known.include?(_1) }

        names.reject { |name| [model, *below].any? { writer.late(_1, false, name) } }.flat_map { ["::#{model}##{_1}", "#{Signatures.record_interface(model)}##{_1}"] }
      end
      return [] if readers.empty?

      whole = other_texts(texts.keys).merge(facts.templates.filter_map { |page| (text = page.code) && [page.path, text] }.to_h, texts)
      names = readers.map { _1.split("#").last.to_s }.to_set #: Set[String]
      return [] if RecordCalls.held_open(whole, names, facts.posers)

      files, read = yield(Regexp.union(names.to_a))
      calls = RecordCalls.found(files, readers.to_set, read)
      calls.empty? ? [] : [{ "classes" => ["::ActiveRecord::Base"], "assumes" => RecordCalls::PREMISE, "calls" => calls }]
    end

    # The reader of the places that name the app's methods.
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    # @rbs types: Hash[[String, Integer, String], Array[String]] -- what the checker gave the receiver of each call
    #: (Hash[String, String], Signatures::Writer, Facts, Hash[[String, Integer, String], Array[String]]) -> VoidResults
    def void_reader(texts, writer, facts, types)
      others = other_texts(texts.keys + facts.templates.map(&:path))
      ruby, words = others.partition { |path, text| !path.end_with?(".erb", ".haml", ".slim", ".yml", ".yaml") && Trees.of(text).success? }
      pages, unread = facts.templates.partition { |page| page.code && Trees.parse(page.code.to_s).success? }
      raw = unread.filter_map { |page| (file = File.join(@root, page.path)) && File.file?(file) ? Inputs.text(file) : nil }
      bodies = texts.merge(ruby.to_h)
      definitions = overriding(bodies, Redefined.definitions(bodies))
      VoidResults.new(bodies, pages.to_h { [_1.path, _1.code.to_s] }, words.map(&:last) + raw, ->(owner, above) { writer.held_with?(owner.delete_prefix("::"), above) }, types,
                               definitions:, relations: facts.models.flat_map { |model| model.associations.map(&:name) }.to_set,
                               owned: ->(name) { writer.own_kind(name.delete_prefix("::")) }, mixed: ->(owner, above) { writer.written_on?(owner.delete_prefix("::"), above) },
                               code: words.map { |path, text| path.end_with?(".yml", ".yaml", ".json", ".md") ? text.scan(/<%.*?%>/m).join("\n") : text } + raw,
                               classes: facts.namespaces.map(&:name))
    end

    # Whether one object may answer the methods of both of two classes or
    # modules.
    # @rbs writer: Signatures::Writer
    #: (Signatures::Writer) -> ^(String?, String) -> bool
    def meeting(writer)
      lambda do |one, other|
        next true if one.nil?

        near, far = [one, other].map { _1.delete_prefix("::") } #: [String, String]
        %i[instance singleton].any? { |kind| writer.meet?(near, far, kind) }
      end
    end

    # The modules that a page puts on its view, or on an object it reads, as
    # `<% extend OrderReads %>`, each with its place. A page whose Ruby the
    # facts do not hold puts every module there that its text names.
    # @rbs facts: Facts
    # @rbs hierarchy: Receivers::Hierarchy
    #: (Facts, Receivers::Hierarchy) -> Array[[String?, String]]
    def page_mixins(facts, hierarchy)
      facts.templates.flat_map do |template| #$ [String?, String]
        code = template.code
        next Outline.dynamic_mixins(code).map { |name, line| [name, "#{template.path}:#{line}"] } if code

        file = File.join(@root, template.path)
        next [] unless File.file?(file)

        words = Inputs.text(file).scan(/\b[A-Z]\w*/).to_set
        hierarchy.modules.select { words.include?(_1.split("::").last.to_s) }.map { [_1, template.path] }
      end
    end

    # Which reads of a controller's variables come after a write.
    # @rbs code: Assigned::Code
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs replaced: Set[[String, Integer]] -- the defs that other code may give another body
    # @rbs mixed: Set[String?] -- the modules that code mixes in while it runs, nil for one it does not name
    #: (Assigned::Code, Hash[String, String], Facts, Signatures::Writer, Receivers::Hierarchy, Set[[String, Integer]], Set[String?]) -> WrittenFirst
    def written_first(code, texts, facts, writer, hierarchy, replaced, mixed)
      others = Assigned.run(other_texts(texts.keys + facts.templates.map(&:path))).select { |path, text| !path.end_with?(".yml", ".yaml") && Trees.of(text).success? }
      hidden = facts.namespaces.flat_map { |space| space.defined_methods.select { _1.visibility == "private" && !_1.singleton }.map { |one| ["::#{space.name.delete_prefix("::")}", one.name] } }.to_set
      bare = mixed.to_set { _1&.delete_prefix("::") }
      # The reader takes a second or two, so it waits until a def is asked for.
      reader = nil #: VoidResults?
      meeting = meeting(writer)
      handing = texts.values.flat_map { WrittenFirst.handing(_1) }.uniq
      # A bare call in a class that hands its calls on may reach a controller.
      related = lambda do |one, other|
        meeting.call(one, other) || (!one.nil? && !facts.controllers.any? { _1.name == one } && handing.any? { |name| name.nil? || name == one || writer.holds?(one.delete_prefix("::"), name.delete_prefix("::")) })
      end #: ^(String?, String) -> bool
      WrittenFirst.new(code, Assigned.run(texts).merge(others), facts.controllers, hierarchy,
        runs: ->(owner, other) { bare.include?(nil) || bare.include?(other.delete_prefix("::")) || writer.holds?(owner.delete_prefix("::"), other.delete_prefix("::")) },
        hidden: ->(owner, name) { hidden.include?([owner, name]) },
        library: ->(owner, name) { writer.library_above?(owner.delete_prefix("::"), false, name) },
        replaced:,
        loaded: ->(path) { facts.inputs.autoloaded?(path) && !facts.unloaded.include?(path) },
        callers: lambda do |controller, row, private|
          asks = (reader ||= void_reader(texts, writer, facts, {})) #: VoidResults
          asked = VoidResults::Asked.new(owner: controller.name, name: row.name.to_s, singleton: false, places: [[row.path, row.line]], hidden: private, action: true, through: VoidResults::RUNS_ACTION, arounds: [])
          asks.callers(asked, related)&.map { [_1.path, _1.line] }
        end)
    end

    # The methods typed as an Array whose def gives a new list of one fixed
    # length and that were not asked about before, each with that length
    # and its type. A method with a family keeps its Array type: the family
    # gets one type, and two lists of different lengths share an Array
    # type and no tuple. So does an override of a method that a signature
    # declares.
    # @rbs listed: Hash[[String, Integer, String], Integer]
    # @rbs results: Array[Results::Result]
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs asked: Set[[String, String, bool]]
    #: (Hash[[String, Integer, String], Integer], Array[Results::Result], Results::Decisions, Array[Results::Method], Set[[String, String, bool]]) -> Hash[[String, String, bool], [Integer, String]]
    def lists_to_ask(listed, results, decisions, methods, asked)
      types = decisions.methods.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] } #: Hash[[String, String, bool], String?]
      alone = methods.select { _1.family.empty? && _1.library.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      wanted = {} #: Hash[[String, String, bool], [Integer, String]]
      results.each do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        size = listed[[row.path, row.line, row.name]] or next
        type = types[key]
        wanted[key] = [size, type] if type && alone.include?(key) && !asked.include?(key)
      end
      wanted
    end

    # The tuple the checker gave each asked method, where it says of the
    # elements what the Array type says.
    # @rbs results: Array[Results::Result]
    # @rbs wanted: Hash[[String, String, bool], [Integer, String]]
    #: (Array[Results::Result], Hash[[String, String, bool], [Integer, String]]) -> Hash[[String, String, bool], String]
    def tuples_given(results, wanted)
      given = {} #: Hash[[String, String, bool], String]
      results.each do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        pair = wanted.fetch(key, nil) or next
        size, array = pair

        tuple = TupleEnds.joined([row.body, *row.returns], size)
        given[key] = tuple if tuple && TupleEnds.same?(tuple, array)
      end
      given
    end

    # The results of a round with one tuple for each method typed as one.
    # A method that lost its type this round keeps the reason it has. One
    # whose list may change after a caller has it goes back to its Array
    # type, and is not asked about again.
    # @rbs results: Array[Results::Result]
    # @rbs tuples: Hash[[String, String, bool], [Integer, String]]
    # @rbs changed: ^(String) -> bool
    #: (Array[Results::Result], Hash[[String, String, bool], [Integer, String]], ^(String) -> bool) -> Array[Results::Result]
    def as_tuples(results, tuples, changed)
      results.map do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        pair = tuples.fetch(key, nil)
        next row if pair.nil?

        size, array = pair

        tuple = TupleEnds.joined([row.body, *row.returns], size) or next row
        next row.with(body: tuple, returns: []) unless changed.call(tuple)

        tuples.delete(key)
        row.with(body: array, returns: [])
      end
    end

    # The defs that give a new hash with its keys written out (RecordEnds),
    # by the line each opens on. A method that a text names or hands on is
    # left out, since a wrapper may keep the hash, and so is one that a
    # template or a Rake file calls: the checker reads those too, and the
    # rounds do not ask what they do with the value.
    # @rbs project: Project | ScarpProject
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Project | ScarpProject, Hash[String, String], Facts) -> Hash[[String, Integer, String], Array[Symbol]]
    def keyed_defs(project, texts, facts)
      found = {} #: Hash[[String, Integer, String], Array[Symbol]]
      texts.each { |path, text| RecordEnds.scan(text).each { found[[path, _1.line, _1.name]] = _1.keys } }
      return found if found.empty?

      others = other_texts(texts.keys + facts.templates.map(&:path))
      pages = facts.templates.filter_map(&:code) + (project.checked_files - texts.keys).map { code_text(_1) } + others.values
      held = (texts.values + pages).reduce(Set.new) { |names, text| names | RecordEnds.named(text) } #: Set[String]
      held = pages.reduce(held) { |names, text| names | RecordEnds.called(text) }
      found.reject { |key, _| held.include?(key[2]) }
    end

    # The methods that Results leaves untyped only because the checker does
    # not keep the keys of their hash, each with those keys. As for a tuple,
    # a method with a family or of a library's is left out.
    # @rbs keyed: Hash[[String, Integer, String], Array[Symbol]]
    # @rbs results: Array[Results::Result]
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs asked: Set[[String, String, bool]]
    #: (Hash[[String, Integer, String], Array[Symbol]], Array[Results::Result], Results::Decisions, Array[Results::Method], Set[[String, String, bool]]) -> Hash[[String, String, bool], Array[Symbol]]
    def hashes_to_ask(keyed, results, decisions, methods, asked)
      return {} if keyed.empty?

      open = decisions.methods.select { _1.type.nil? && _1.reason.to_s.include?(Results::KEYS_LOST) }.to_set { [_1.owner, _1.name, _1.singleton] }
      alone = methods.select { _1.family.empty? && _1.library.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      wanted = {} #: Hash[[String, String, bool], Array[Symbol]]
      results.each do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        keys = keyed[[row.path, row.line, row.name]]
        wanted[key] = keys if keys && open.include?(key) && alone.include?(key) && !asked.include?(key)
      end
      wanted
    end

    # The record the checker gave each asked method, where it says of the
    # values what the hash type said before.
    # @rbs answers: Array[Results::Result]
    # @rbs before: Array[Results::Result]
    # @rbs wanted: Hash[[String, String, bool], Array[Symbol]]
    # @rbs twice: Set[String]
    #: (Array[Results::Result], Array[Results::Result], Hash[[String, String, bool], Array[Symbol]], Set[String]) -> Hash[[String, String, bool], String]
    def records_given(answers, before, wanted, twice)
      hashes = before.to_h { [[_1.owner.to_s, _1.name, _1.singleton], Results.union([_1.body, *_1.returns])] } #: Hash[[String, String, bool], String]
      given = {} #: Hash[[String, String, bool], String]
      answers.each do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        keys = wanted[key] or next
        record = RecordEnds.joined([row.body, *row.returns], keys, twice.include?(row.name))
        given[key] = record if record && RecordEnds.same?(record, hashes.fetch(key, ""))
      end
      given
    end

    # The results with a record for each def of the rule that is untyped only
    # because one of its values is (RecordEnds.known). A rule that holds the
    # def's result back comes after this.
    # @rbs project: Project | ScarpProject
    # @rbs results: Array[Results::Result]
    # @rbs sure: Hash[[String, Integer, String], Set[Symbol]]
    #: (Project | ScarpProject, Array[Results::Result], Hash[[String, Integer, String], Set[Symbol]]) -> Array[Results::Result]
    def with_known_keys(project, results, sure)
      place = ->(row) { [row.path, row.line, row.name] } #: ^(Results::Result) -> [String, Integer, String]
      open = results.select { |row| sure.key?(place.call(row)) && [row.body, *row.returns].include?("untyped") }.to_set(&place)
      return results if open.empty?

      printed = project.printed_exits(open)
      results.map do |row|
        types = printed.fetch(place.call(row), nil) or next row
        known = types.map { RecordEnds.known(_1, sure.fetch(place.call(row))) }
        known.include?(nil) ? row : row.with(body: known.compact.first || row.body, returns: known.compact.drop(1), input: nil)
      end
    end

    # Whether the code may change a hash that something still holds as the
    # record. A record that a call takes stands only where no other value of
    # its type can be the same hash.
    # @rbs calls: Array[Parameters::Call]
    # @rbs kept: Array[Results::Assignment]
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs results: Array[Results::Result]
    # @rbs keyed: Hash[[String, Integer, String], Array[Symbol]]
    # @rbs handed: Hash[String, RecordEnds::Handed]
    # @rbs own: Hash[String, Array[String]]
    # @rbs stored: Set[String]
    # @rbs scopes: Hash[String, Array[TupleEnds::Scope]]
    #: (Array[Parameters::Call], Array[Results::Assignment], Array[Reassigned::LocalWrite], Array[Results::Result], Hash[[String, Integer, String], Array[Symbol]], Hash[String, RecordEnds::Handed], Hash[String, Array[String]], Set[String], Hash[String, Array[TupleEnds::Scope]]) -> ^(String) -> bool
    def record_changes(calls, kept, writes, results, keyed, handed, own, stored, scopes)
      lambda do |record|
        places = RecordEnds.fresh?(record, writes, results, keyed, handed) ? handed : {} #: Hash[String, RecordEnds::Handed]
        TupleEnds.kept?(record, results, stored) || RecordEnds.changed?(record, calls, kept, places, own) || TupleEnds.renamed?(record, calls, writes, scopes)
      end
    end

    # The results of a round with one record for each method typed as one. A
    # method whose hash may change after a caller has it is untyped again.
    # @rbs results: Array[Results::Result]
    # @rbs records: Hash[[String, String, bool], Array[Symbol]]
    # @rbs twice: Set[String]
    # @rbs changed: ^(String) -> bool
    #: (Array[Results::Result], Hash[[String, String, bool], Array[Symbol]], Set[String], ^(String) -> bool) -> Array[Results::Result]
    def as_records(results, records, twice, changed)
      results.map do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        keys = records[key] or next row
        record = RecordEnds.joined([row.body, *row.returns], keys, twice.include?(row.name))
        next row.with(body: record, returns: []) if record && !changed.call(record)

        records.delete(key)
        row.body == "untyped" ? row : row.with(body: RecordEnds::KEYS_LOST, returns: [], built: true)
      end
    end

    # What the variables that keep a parameter are found from: the writes of
    # the last round, the variable that each reader Ruby makes returns, and
    # what is decided of the variables where some writes have another type.
    Keeping = Data.define(
      :assignments, #: Array[Results::Assignment]
      :readers, #: Hash[[String, String], String]
      :decide #: ^(Array[Results::Assignment]) -> Array[Results::Variable]
    )

    # The variables that keep a parameter (Stored), nil where the checker
    # failed on a file, whose writes it did not give.
    # @rbs keeping: Keeping?
    # @rbs methods: Hash[String, Array[Needs::Method]]
    # @rbs targets: ^(String, Prism::CallNode) -> Array[String]
    # @rbs writer: Signatures::Writer
    # @rbs texts: Hash[String, String] -- every text of the app
    #: (Keeping?, Hash[String, Array[Needs::Method]], ^(String, Prism::CallNode) -> Array[String], Signatures::Writer, Hash[String, String]) -> Stored?
    def stored(keeping, methods, targets, writer, texts)
      return nil if keeping.nil?

      stores, written = Stored.marked(methods, keeping.assignments)
      return nil if stores.empty?

      Stored.new(stores, keeping.decide.call(written), methods, keeping.readers, targets, ->(owner) { writer.sharing(owner) }, publics: ->(owner) { writer.publics(owner) }, texts:)
    end

    # The decisions with the union of its literals for each method whose
    # every exit is one (LiteralEnds). It comes last, so no other type stands
    # on a union, and only those stay that no line of a check speaks against
    # (without_new_lines).
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Hash[String, String]) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def with_literals(decisions, methods, results, texts, &check)
      found = {} #: Hash[[String, Integer, String], LiteralEnds::Found]
      texts.each { |path, text| LiteralEnds.scan(text).each { found[[path, _1.line, _1.name]] = _1 } }
      return decisions if found.empty?

      scopes = texts.transform_values { NewLines.scopes(_1) }
      silent = scopes.values.flatten.select(&:silent).reduce(Set.new) { |names, scope| names | scope.names } #: Set[String]
      alone = methods.select { _1.family.empty? && _1.library.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      types = decisions.methods.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }
      left = results.filter_map do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        each = found.fetch([row.path, row.line, row.name], nil)
        next unless each && alone.include?(key) && !silent.include?(row.name)

        type = LiteralEnds.union(each, types.fetch(key, nil)) or next
        NewLines::Written.new(owner: key[0], name: row.name, singleton: row.singleton, type: type, values: each.values)
      end
      without_new_lines(decisions, left.uniq, scopes, &check)
    end

    # The same for a method with an early exit too, which SameEnds reads.
    EXITS_UNTYPED = /#{ENDS_UNTYPED}|\Aa value it returns is untyped/ #: Regexp

    # What it says of a def whose values the checker may read wrong, which
    # says nothing against the def itself.
    VALUES_UNREAD = /\Aa (?:local (?:may be written|it reads holds)|block or a lambda it holds can end early)\b|\A(?:a |the )?def at .+ may answer .+ on line \d+ in place of the method the checker reads/ #: Regexp

    # The decisions with the type of its own argument for each method that
    # gives one back (SameEnds) and that nothing else leaves untyped. The
    # type is written on the parameter too, where no call and no interface
    # gave it one. It says more than that the parameter takes any value, so
    # it takes the place of such a type. It comes after the rounds, so no
    # other type stands on it.
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Hash[String, String], Signatures::Writer, Facts) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def with_same(decisions, methods, results, texts, writer, facts, &check)
      found = {} #: Hash[[String, Integer, String], SameEnds::Found]
      texts.each { |path, text| SameEnds.scan(text).each { found[[path, _1.line, _1.name]] = _1 } }
      return decisions if found.empty?

      names, owners, = kernels_raises(texts.keys, facts, writer)
      scopes = texts.transform_values { NewLines.scopes(_1) }
      silent = scopes.values.flatten.select(&:silent).reduce(Set.new) { |all, scope| all | scope.names } #: Set[String]
      open = decisions.methods.select { _1.type.nil? && _1.reason.to_s.match?(EXITS_UNTYPED) }.to_set { [_1.owner, _1.name, _1.singleton] }
      alone = methods.select { _1.family.empty? && _1.library.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      typed = decisions.parameters.select(&:type).to_set { [_1.owner, _1.method, _1.parameter] }
      asked = decisions.interfaces.select { _1.reason.nil? }.group_by { [_1.owner, _1.method] }
      given = {} #: Hash[[String, String, bool], [String, String]]
      left = results.uniq { [_1.path, _1.line, _1.owner, _1.name, _1.singleton] }.filter_map do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        each = found.fetch([row.path, row.line, row.name], nil)
        next unless each && open.include?(key) && alone.include?(key) && !silent.include?(row.name)

        owner = key[0].delete_prefix("::")
        method = row.singleton ? "self.#{row.name}" : row.name
        next if typed.include?([key[0], method, each.parameter]) || asked.fetch([key[0], method], []).any? { _1.parameter == each.parameter ? !Interfaces.any?(_1) : _1.asks != [Interfaces::TOP] }
        next if writer.library_above?(owner, row.singleton, row.name)
        next if each.raises && !((TupleEnds::RAISES.map(&:to_s) - names).empty? && owners.include?([owner, row.singleton ? :singleton : :instance]) && writer.unshadowed?(owner, row.singleton, BotResults::RAISES))

        type, taken = SameEnds.types(each)
        given[key] = [each.parameter, taken]
        NewLines::Written.new(owner: key[0], name: row.name, singleton: row.singleton, type: type, values: [])
      end
      # The parameter of each method that has the type has it too.
      whole = lambda do |tried|
        mine = tried.methods.select { given.key?([_1.owner, _1.name, _1.singleton]) && _1.type }
        rows = mine.map do |row|
          parameter, type = given.fetch([row.owner, row.name, row.singleton])
          Parameters::Decision.new(owner: row.owner, method: row.singleton ? "self.#{row.name}" : row.name, parameter: parameter, type: type, reason: nil)
        end
        Workspace.given_parameters(tried, rows)
      end #: ^(Results::Decisions) -> Results::Decisions
      whole.call(without_new_lines(decisions, left, scopes) { check.call(whole.call(_1)) })
    end

    # The decisions with the caller's own type for each method that is a
    # chain of calls on its argument (ArgumentAnswers) and that nothing else
    # types. A name of the chain that code of the app may answer in place of
    # a library's method, or whose signature does not say all it gives,
    # keeps the method untyped. It comes after the rounds, so no other type
    # stands on it, and `without_new_lines` asks the checker about the callers.
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs calls: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    # @rbs apart: Hash[String, String] -- the app's other code
    # @rbs writer: Signatures::Writer
    # @rbs declaring: Array[String] -- the signatures' texts
    # @rbs again: ^(Results::Decisions) -> Array[Parameters::Call] -- the calls with those decisions written
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Array[Parameters::Call], Hash[String, String], Hash[String, String], Signatures::Writer, Array[String], ^(Results::Decisions) -> Array[Parameters::Call]) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def with_answers(decisions, methods, results, calls, texts, apart, writer, declaring, again, &check)
      found = {} #: Hash[[String, Integer, String], ArgumentAnswers::Found]
      texts.each { |path, text| ArgumentAnswers.scan(text).each { found[[path, _1.line, _1.name]] = _1 } }
      return decisions if found.empty?

      scopes = texts.transform_values { NewLines.scopes(_1) }
      silent = scopes.values.flatten.select(&:silent).reduce(Set.new) { |all, scope| all | scope.names } #: Set[String]
      open = decisions.methods.select { _1.type.nil? && _1.reason.to_s.match?(EXITS_UNTYPED) }.to_set { [_1.owner, _1.name, _1.singleton] }
      alone = methods.select { _1.family.empty? && _1.library.nil? && _1.replaced.nil? && _1.taken.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      settled = decisions.parameters.select(&:type).to_set { [_1.owner, _1.method, _1.parameter] }
      asking = decisions.interfaces.select { _1.reason.nil? }.group_by { [_1.owner, _1.method] }
      # A method of the app's that gives back its argument has a type
      # parameter as one of a library's does.
      unsaid = Declarations.unsaid(declaring)
      decisions.methods.each { (unsaid[_1.name] ||= Set.new) << _1.owner if Signatures::Writer::GIVEN.include?(_1.type) }
      above = writer.above("String").map { "::#{_1.delete_prefix("::")}" }
      text = found.values.any? { |each| each.chain.any? { _1.first == "to_s" } } && Declarations.text?(declaring, :to_s)
      # What a def of the rule calls on its argument may be another one, whose type is no more than a variable then.
      found.each_value { |each| (unsaid[each.name] ||= Set.new) << "::Object" }
      handed = ->(call) { [*call.arguments.map(&:last), *call.keywords.values] } #: ^(Parameters::Call) -> Array[String]
      many = mixed_callers(calls)
      asked = calls.flat_map(&:reached).to_set
      strings = calls.reject { |call| handed.call(call).all? { %w[untyped ::String].include?(_1) } }.flat_map(&:reached).to_set
      # The methods that some caller hands a class, or a value of a type that may be one.
      objects = {} #: Hash[String, bool]
      plain = ->(type) { Results.arms(type).all? { |arm| %w[untyped nil].include?(arm) || (arm.match?(/\A::[A-Z][\w:]*(?:\[.*\])?\z/) && !%w[::Object ::BasicObject].include?(arm) && objects.fetch(arm) { objects[arm] = (writer.above(arm[/[A-Z][\w:]*/].to_s) & %w[Module Class]).none? }) } } #: ^(String) -> bool
      classes = calls.reject { |call| call.spread.nil? && handed.call(call).all?(&plain) }.flat_map(&:reached).to_set
      definitions = Redefined.definitions(texts.merge(apart))
      ahead = found.values.flat_map { |each| each.chain.map { _1.first.to_s } }.uniq.select { |name| definitions.any? { answers_ahead?(_1, name, writer) } }.to_set
      rows = results.uniq { [_1.path, _1.line, _1.owner, _1.name, _1.singleton] }.filter_map do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        each = found.fetch([row.path, row.line, row.name], nil)
        next unless each && open.include?(key) && alone.include?(key) && !silent.include?(row.name)
        method = row.singleton ? "self.#{row.name}" : row.name
        next if settled.include?([key[0], method, each.parameter])
        # The interface of the one method that the chain starts with says less.
        next if asking.fetch([key[0], method], []).any? { asks_beside?(_1, each) }
        next if writer.library_above?(key[0].delete_prefix("::"), row.singleton, row.name)

        next if each.chain.any? { ahead.include?(_1.first.to_s) }
        reached = "#{key[0]}#{row.singleton ? "." : "#"}#{row.name}"
        # With no caller to see, one of another project may hand it anything.
        next if many.include?(reached) || !asked.include?(reached)
        next if ArgumentAnswers.unsaid?(each.chain, unsaid, above, text: text, object: !classes.include?(reached), string: !strings.include?(reached))

        ArgumentAnswers::Row.new(owner: key[0], name: row.name, singleton: row.singleton, parameter: each.parameter, chain: each.chain)
      end
      # A name with two defs has no one chain.
      rows = rows.group_by { [_1.owner, _1.name, _1.singleton] }.values.filter_map { |all| all.first if all.one? }
      # The parameter of each method that has the type has it too.
      whole = lambda do |tried|
        typed = tried.methods.select { _1.type == ArgumentAnswers::TYPE }.to_set { [_1.owner, _1.name, _1.singleton] }
        kept = rows.select { typed.include?([_1.owner, _1.name, _1.singleton]) }
        names = ArgumentAnswers.names(kept)
        given = kept.map do |row|
          Parameters::Decision.new(owner: row.owner, method: row.singleton ? "self.#{row.name}" : row.name, parameter: row.parameter, type: ArgumentAnswers.type(names.fetch([row.owner, row.name, row.singleton])), reason: nil)
        end
        Workspace.given_parameters(tried, given).with(answers: kept)
      end #: ^(Results::Decisions) -> Results::Decisions
      # A value with no type may get one from this very rule, so the callers
      # are asked again with what it wrote.
      loop do
        left = rows.map { NewLines::Written.new(owner: _1.owner, name: _1.name, singleton: _1.singleton, type: ArgumentAnswers::TYPE, values: []) }
        tried = whole.call(without_new_lines(decisions, left, scopes) { check.call(whole.call(_1)) })
        return tried if tried.answers.empty?

        many = mixed_callers(again.call(tried))
        lost = tried.answers.select { many.include?("#{_1.owner}#{_1.singleton ? "." : "#"}#{_1.name}") }
        return tried if lost.empty?

        rows -= lost
      end
    end

    # The decisions with those of the parameters in the place of what was
    # decided for each before.
    # @rbs decisions: Results::Decisions
    # @rbs given: Array[Parameters::Decision]
    #: (Results::Decisions, Array[Parameters::Decision]) -> Results::Decisions
    def self.given_parameters(decisions, given)
      places = given.to_set { [_1.owner, _1.method, _1.parameter] }
      decisions.with(parameters: decisions.parameters.reject { places.include?([_1.owner, _1.method, _1.parameter]) } + given,
                     interfaces: decisions.interfaces.reject { places.include?([_1.owner, _1.method, _1.parameter]) })
    end

    # Whether an interface of a method says more than the chain of calls on
    # one of its parameters does.
    # @rbs decision: Interfaces::Decision
    # @rbs chain: ArgumentAnswers::Found
    #: (Interfaces::Decision, ArgumentAnswers::Found) -> bool
    def asks_beside?(decision, chain)
      return decision.asks != [Interfaces::TOP] if decision.parameter != chain.parameter

      decision.asks - [Interfaces::TOP] != [chain.chain.fetch(0).first.to_s] || decision.passes.any? || decision.given.any?
    end

    # The decisions with the type of what the block gives for each method
    # that only hands that on (BlockAnswers) and that nothing else types. A
    # method that reads as one may give back the value of a method of
    # another, so all of them are written at once, and the ones whose ways out
    # the checker does not print so are taken back until none is left. It
    # comes last, so no other type stands on it.
    # @rbs decisions: Results::Decisions
    # @rbs ruled: Results::Decisions -- the ones before a rule put a narrower type for an untyped result
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    # @rbs doubted: Set[[String, Integer]] -- the lines where the checker may read a value wrong, and of the defs that hold one
    # @rbs exits: ^(Results::Decisions, Set[[String, Integer, String]]) -> Hash[[String, Integer, String], Array[String]] -- what the checker prints for the ways out with those decisions
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Results::Decisions, Array[Results::Method], Array[Results::Result], Hash[String, String], Facts, Signatures::Writer, Set[[String, Integer]], ^(Results::Decisions, Set[[String, Integer, String]]) -> Hash[[String, Integer, String], Array[String]]) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def with_block_answers(decisions, ruled, methods, results, texts, facts, writer, doubted, exits, &check)
      found = texts.flat_map { |path, text| BlockAnswers.scan(text).map { |line, name| [path, line, name] } }.to_set #: Set[[String, Integer, String]]
      return decisions if found.empty?

      refused = [*texts.values, *facts.templates.filter_map(&:code)].reduce(Set.new) { |all, text| all | BlockAnswers.refused(text) } #: Set[String]
      scopes = texts.transform_values { NewLines.scopes(_1) }
      silent = scopes.values.flatten.select(&:silent).reduce(Set.new) { |all, scope| all | scope.names } #: Set[String]
      open = ruled.methods.select { _1.type.nil? && _1.reason.to_s.match?(EXITS_UNTYPED) }.to_set { [_1.owner, _1.name, _1.singleton] }
      alone = methods.select { _1.family.empty? && _1.library.nil? && _1.replaced.nil? && _1.taken.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      # The rule stands for what no type names yet, and void names none.
      open &= decisions.methods.select { [nil, "void"].include?(_1.type) }.to_set { [_1.owner, _1.name, _1.singleton] }
      left = {} #: Hash[NewLines::Written, [String, Integer, String]]
      results.uniq { [_1.path, _1.line, _1.owner, _1.name, _1.singleton] }.group_by { [_1.owner.to_s, _1.name, _1.singleton] }.each_value do |rows|
        row = rows.fetch(0)
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        place = [row.path, row.line, row.name] #: [String, Integer, String]
        next unless rows.one? && found.include?(place) && open.include?(key) && alone.include?(key) && !refused.include?(row.name) && !silent.include?(row.name)
        next if writer.library_above?(key[0].delete_prefix("::"), row.singleton, row.name)

        span = scopes.fetch(row.path).find { _1.lines.first == row.line && _1.name == row.name }&.lines
        next if span.nil? || span.any? { doubted.include?([row.path, _1]) }

        left[NewLines::Written.new(owner: key[0], name: row.name, singleton: row.singleton, type: BlockAnswers::TYPE, values: [])] = place
      end
      until left.empty?
        types = left.keys.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }
        tried = decisions.with(methods: decisions.methods.map do |row|
          type = types.fetch([row.owner, row.name, row.singleton], nil)
          type ? row.with(type: type, reason: nil) : row
        end)
        printed = exits.call(tried, left.values.to_set)
        now = left.to_h { |row, place| [row, BlockAnswers.type(printed.fetch(place, []))] }
        if now.any? { |row, type| type != row.type }
          left = left.filter_map { |row, place| (type = now[row]) && [row.with(type: type), place] }.to_h
          next
        end

        tried = without_new_lines(decisions, left.keys, scopes, &check)
        kept = tried.methods.select { types.key?([_1.owner, _1.name, _1.singleton]) && Signatures::Writer::GIVEN.include?(_1.type) }.to_set { [_1.owner, _1.name, _1.singleton] }
        return tried if kept.size == left.size

        left = left.select { |row, _| kept.include?([row.owner, row.name, row.singleton]) }
      end
      decisions
    end

    # The methods that a call hands a value of more than one class, or one
    # that the text does not spell.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Set[String]
    def mixed_callers(calls)
      calls.reject { |call| call.spread.nil? && [*call.arguments.map(&:last), *call.keywords.values].all? { ArgumentAnswers.one?(_1) } }.flat_map(&:reached).to_set
    end

    # Whether a definition of the app's may answer a method of the name
    # where the signatures speak of a library's: any but a def on a class of
    # the app's own that no library's method of the name stands above.
    # @rbs definition: Redefined::Definition
    # @rbs name: String
    # @rbs writer: Signatures::Writer
    #: (Redefined::Definition, String, Signatures::Writer) -> bool
    def answers_ahead?(definition, name, writer)
      names = definition.names
      return false if names && names.none? { _1 === name }

      owners = definition.owners
      return true if owners.nil? || owners.empty?

      owners.any? do |owner|
        plain = owner.delete_prefix("::")
        writer.namespace_named(plain).nil? || writer.outside?(plain) || writer.declared.library?(plain) || writer.library_above?(plain, definition.singleton == true, name) || writer.replaces?(plain, definition.singleton == true, name)
      end
    end

    # The decisions with what each method hands its block (BlockTypes), as
    # the checker types it once the rounds are done. A method that another
    # may answer for has no such row, and only those stay that no line of a
    # check speaks against.
    # @rbs decisions: Results::Decisions
    # @rbs ruled: Results::Decisions -- the ones before a rule put a narrower type for an untyped result
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs project: Project
    # @rbs doubted: Set[[String, Integer]] -- the lines where the checker may read a value wrong, and of the defs that hold one
    # @rbs calls: Array[Parameters::Call]
    # @rbs notes: Hash[String, Hash[Integer, [String, String]]] -- of the locals the rounds read as untyped (LocalNotes)
    # @rbs read: Hash[String, [Array[BlockTypes::Found], String]] -- as BlockTypes reads each text that yields
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Results::Decisions, Array[Results::Method], Array[Results::Result], Hash[String, String], Signatures::Writer, Project, Set[[String, Integer]], Array[Parameters::Call], Hash[String, Hash[Integer, [String, String]]], Hash[String, [Array[BlockTypes::Found], String]]) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def with_blocks(decisions, ruled, methods, results, texts, writer, project, doubted, calls, notes, read, &check)
      return decisions if read.empty?

      known = check.call(decisions).to_set { [_1.path, _1.line, _1.column, _1.id] }
      left = handed_blocks(ruled, methods, results, texts, writer, project, doubted, calls, notes, read)
      scopes = texts.transform_values { NewLines.scopes(_1) }
      until left.empty?
        tried = decisions.with(blocks: left)
        more = check.call(tried).reject { NewLines::UNREACHED.include?(_1.id) || known.include?([_1.path, _1.line, _1.column, _1.id]) }
        return tried if more.empty?

        named = left.map { NewLines::Written.new(owner: _1.owner, name: _1.name, singleton: _1.singleton, type: "", values: []) }
        blamed = more.flat_map do |line|
          scope = scopes.fetch(line.path, []).select { _1.lines.cover?(line.line) }.min_by { _1.lines.size }
          NewLines.blamed(line.message, line.line, scope, named)
        end
        left = left.reject { |row| blamed.any? { [_1.owner, _1.name, _1.singleton] == [row.owner, row.name, row.singleton] } }
      end
      decisions
    end

    # Where the signatures have the functions of Kernel's.
    KERNEL = %w[Object Kernel].freeze #: Array[String]

    # What each method hands its block under the decisions that the project
    # reads now.
    # @rbs ruled: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs project: Project
    # @rbs doubted: Set[[String, Integer]]
    # @rbs calls: Array[Parameters::Call]
    # @rbs notes: Hash[String, Hash[Integer, [String, String]]]
    # @rbs read: Hash[String, [Array[BlockTypes::Found], String]]
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Hash[String, String], Signatures::Writer, Project, Set[[String, Integer]], Array[Parameters::Call], Hash[String, Hash[Integer, [String, String]]], Hash[String, [Array[BlockTypes::Found], String]]) -> Array[Results::Block]
    def handed_blocks(ruled, methods, results, texts, writer, project, doubted, calls, notes, read)
      open = ruled.methods.select { _1.type || _1.reason.to_s.match?(EXITS_UNTYPED) }.to_set { [_1.owner, _1.name, _1.singleton] }
      # What the checker reads wrong in a def does not count where it yields nothing.
      bare = ruled.methods.select { _1.reason.to_s.match?(VALUES_UNREAD) }.to_set { [_1.owner, _1.name, _1.singleton] }
      # A function of Kernel's, as `open`, is called on the caller's own self.
      functions = Kernel.private_instance_methods(false).to_set(&:to_s)
      alone = methods.select { _1.family.empty? && (_1.library.nil? || (KERNEL.include?(_1.library) && functions.include?(_1.name))) && _1.replaced.nil? && _1.taken.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      written = [] #: Array[Reassigned::LocalWrite]
      project.locals_at(notes)
      project.telling({}, in_place: read.transform_values(&:last)) do
        written = project.local_writes(read.keys)
        []
      end
      project.locals_at({})
      types = written.select { _1.name.start_with?(BlockTypes::LOCAL) }.group_by { [_1.path, _1.name] }.transform_values { |rows| rows.map { _1.loose ? "untyped" : _1.type }.uniq }
      lone = handed_whole(texts, writer)
      runs = ClosedWorld.core_answers(texts, Outline::CORE_ITERATORS).to_set { "::#{_1}" }
      reached = calls.group_by { [_1.path, _1.line, _1.name] }.transform_values { |rows| rows.map(&:reached) }
      # A block keeps the def's self where Ruby's own iterator runs it.
      kept = ->(path, block) { !block.nil? && reached.fetch([path, *block], []).then { |all| all.any? && all.all? { |names| names.any? && names.all? { runs.include?(_1) } } } } #: ^(String, [Integer, String]?) -> bool
      forwarded = [] #: Array[[Results::Block, String]]
      left = results.uniq { [_1.path, _1.line, _1.owner, _1.name, _1.singleton] }.filter_map do |row|
        key = [row.owner.to_s, row.name, row.singleton] #: [String, String, bool]
        found = read.dig(row.path, 0)&.find do |entry|
          entry.lines.first == row.line && entry.name == row.name &&
            (!entry.target || entry.target == [key[0].delete_prefix("::"), row.singleton])
        end
        next unless found && alone.include?(key) && !writer.library_above?(key[0].delete_prefix("::"), row.singleton, row.name, but: functions.include?(row.name) ? KERNEL : [])

        nothing = found.yields.all?(&:empty?)
        next unless open.include?(key) || (nothing && bare.include?(key))
        next if !nothing && found.lines.any? { doubted.include?([row.path, _1]) }

        moved = found.bound.reject { |_, blocks| blocks.all? { kept.call(row.path, _1) } }
        given = found.yields.flatten.to_h { [_1, moved.key?(_1) ? ["untyped"] : types.fetch([row.path, _1], [])] }
        if (source = found.forward)
          line, name, owner = source
          target = "#{owner}.#{name}"
          if reached[[row.path, line, name]] == [[target]]
            forwarded << [Results::Block.new(owner: key[0], name: row.name, singleton: row.singleton, types: []), target]
          end
        end
        places = BlockTypes.types(found, given) { |arm| lone.call(arm == "self" ? key[0] : arm) && !(arm == "self" && row.singleton) } or next
        Results::Block.new(owner: key[0], name: row.name, singleton: row.singleton, types: places)
      end
      # Only copy a block checked independently in this pass. A single
      # concrete argument already passed the check for destructuring.
      names = forwarded.flat_map { |_, target| target.split(".").first.to_s.split("::").drop(1) }.uniq
      changed = [] #: Array[String]
      unless names.empty?
        all = texts.merge(other_texts(texts.keys)).values
        changed = ClosedWorld.constants_given(all, names, beside: true)
        all.grep(/\b(?:stub_const|const_set|remove_const|autoload)\b/).each do |text|
          changed |= names.select { |name| text.include?("remove_const") || ClosedWorld.shadows_namespace?(text, name) }
        end
      end
      sources = left.select(&:singleton).group_by { "#{_1.owner}.#{_1.name}" }
      forwarded.each do |block, target|
        next if target.split(".").first.to_s.split("::").intersect?(changed)

        rows = sources[target]
        next unless rows && rows.one?
        args = rows.fetch(0).types
        next unless args.one? && args.fetch(0).match?(/\A(?:::[A-Z]\w*)+\z/)

        left << block.with(types: args)
      end
      # A name with two defs has no one block.
      left.group_by { [_1.owner, _1.name, _1.singleton] }.values.filter_map { |rows| rows.first if rows.one? }
    end

    # Whether Ruby hands an object of a class to a block of two parameters
    # as it is: it takes one apart that answers `to_ary`.
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    #: (Hash[String, String], Signatures::Writer) -> ^(String) -> bool
    def handed_whole(texts, writer)
      definitions = Redefined.definitions(texts)
      answering = %w[to_ary method_missing respond_to_missing? respond_to?]
      gives = lambda do |name|
        definitions.select { |one| ClosedWorld.gives_in_sight?(one, name) { Outline.spelled_in(texts.fetch(one.path), [name]).to_set } }
      end #: ^(String) -> Array[Redefined::Definition]
      # A Struct, a reader, and a forwarder define it by its name, so any
      # text that spells the name counts.
      open = texts.merge(other_texts(texts.keys)).each_value.any? { _1.include?("to_ary") }
      # An object that answers names it does not define may answer this one,
      # and so may one whose class takes a module that the text does not show.
      missing = answering.flat_map { gives.call(_1) }
      open ||= missing.any? { _1.owners.nil? } || texts.each_value.any? { _1.include?("delegate_missing_to") }
      apart = missing.flat_map { _1.owners || [] }.map { _1.delete_prefix("::") }.uniq
      ->(arm) { %w[nil bool].include?(arm) || (!open && (BlockTypes.whole?(arm) || (arm.match?(/\A(?:::[A-Z]\w*)+\z/) && writer.handed_whole?(arm.delete_prefix("::"), apart)))) }
    end

    # The decisions with the methods that give a hash whose keys the checker
    # does not keep (Results::KEYS_LOST) as the hash they give. It says
    # nothing of the keys and the values: the callers may write others into
    # it, and `takes(**row)` runs as before.
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Array[Results::Method], Array[Results::Result], Hash[String, String]) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def with_lost_keys(decisions, methods, results, texts, &check)
      place = ->(row) { [row.owner.to_s, row.name, row.singleton] } #: ^(Results::Method | Results::Result | Results::Decision | NewLines::Written) -> [String, String, bool]
      lost = decisions.methods.select { _1.type.nil? && _1.reason.to_s.include?(Results::KEYS_LOST) }.to_set(&place)
      return decisions if lost.empty?

      types = results.select { lost.include?(place.call(_1)) }.group_by(&place).to_h { |key, rows| [key, Results.lost_hash(rows.flat_map { [_1.body, *_1.returns] })] }
      given = decisions.methods.to_h { [place.call(_1), _1.type] }.merge(types.compact)
      left = methods.filter_map do |method|
        type = types[place.call(method)] or next
        # A call on the class above may run any of the family.
        next unless method.family.all? { given[[_1, method.name, method.singleton]] == type }

        NewLines::Written.new(owner: method.owner, name: method.name, singleton: method.singleton, type: type, values: [])
      end
      without_new_lines(decisions, left, texts.transform_values { NewLines.scopes(_1) }, &check)
    end

    # What the rounds say of a variable that only a value with no type keeps
    # untyped.
    WRITTEN_UNTYPED = /\Athe value written at \S+ is untyped/ #: Regexp

    # The decisions with each of the types in place of none. What the rounds
    # type themselves keeps their type, and a row that takes one keeps the
    # rounds' reason beside it, which says that they gave none.
    # @rbs decisions: Results::Decisions
    # @rbs types: Array[NewLines::Written]
    #: (Results::Decisions, Array[NewLines::Written]) -> Results::Decisions
    def self.bodied(decisions, types)
      by_place = types.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }
      decisions.with(
        methods: decisions.methods.map { |row| row.type.nil? && (type = by_place[[row.owner, row.name, row.singleton]]) ? row.with(type: type) : row },
        variables: decisions.variables.map { |row| row.type.nil? && (type = by_place[[row.owner, row.name, false]]) ? row.with(type: type) : row }
      )
    end

    # Where the decisions hold a type that a body gave (Reading).
    # @rbs decisions: Results::Decisions
    # @rbs types: Array[NewLines::Written]
    #: (Results::Decisions, Array[NewLines::Written]) -> Array[[String, String, bool]]
    def self.read_places(decisions, types)
      by_place = types.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }
      held = [*decisions.methods.map { [[_1.owner, _1.name, _1.singleton], _1.type] }, *decisions.variables.map { [[_1.owner, _1.name, false], _1.type] }] #: Array[[[String, String, bool], String?]]
      places = decisions.library.map { [_1.owner, _1.name, _1.singleton] } #: Array[[String, String, bool]]
      places + held.filter_map { |place, type| place if type && by_place[place] == type }
    end

    # The decisions without those types, which a rule after the rounds may
    # have made narrower and then keeps.
    # @rbs decisions: Results::Decisions
    # @rbs types: Array[NewLines::Written]
    #: (Results::Decisions, Array[NewLines::Written]) -> Results::Decisions
    def self.unbodied(decisions, types)
      by_place = types.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }
      decisions.with(
        methods: decisions.methods.map { |row| row.reason && row.type && row.type == by_place[[row.owner, row.name, row.singleton]] ? row.with(type: nil) : row },
        variables: decisions.variables.map { |row| row.reason && row.type && row.type == by_place[[row.owner, row.name, false]] ? row.with(type: nil) : row }
      )
    end

    # The type read from the bodies that the booted app runs (Reading) for
    # each method and variable that nothing but a value with no type keeps
    # untyped. What another rule holds back stays back, and the reading takes
    # no value from there either.
    # @rbs decisions: Results::Decisions
    # @rbs methods: Array[Results::Method]
    # @rbs texts: Hash[String, String]
    # @rbs apart: Hash[String, String] -- the app's other code
    # @rbs writer: Signatures::Writer
    # @rbs project: Project | ScarpProject
    # @rbs facts: Facts
    # @rbs late: Reading::Late
    # @rbs held_unseen: ^(String) -> bool -- whether one that the booted app does not show may hold the module
    #: (Results::Decisions, Array[Results::Method], Hash[String, String], Hash[String, String], Signatures::Writer, Project | ScarpProject, Facts, Reading::Late, ^(String) -> bool) -> Array[NewLines::Written]
    def read_from_bodies(decisions, methods, texts, apart, writer, project, facts, late, held_unseen)
      waiting = ->(reason) { reason.to_s.match?(EXITS_UNTYPED) || reason.to_s.match?(VALUES_UNREAD) } #: ^(String?) -> bool
      # The rounds know more forms of a method that another may answer.
      held = decisions.methods.reject { _1.type || (waiting.(_1.reason) && !_1.reason.to_s.include?(ReplacedCalls::IN_PLACE)) }.to_set { [_1.owner.delete_prefix("::"), _1.singleton, _1.name.to_sym] } #: Set[[String, bool, Symbol]]
      kept = decisions.variables.reject { _1.type || _1.reason.to_s.match?(WRITTEN_UNTYPED) }.to_set { [_1.owner.delete_prefix("::"), _1.name.to_sym] } #: Set[[String, Symbol]]
      # The reader knows the holders that the booted app shows, and a module
      # that another may hold runs on an object that it does not know.
      # Some are in no namespace of the facts, as one that an initializer writes.
      classes = facts.namespaces.reject { _1.kind == "module" }.to_set { _1.name.delete_prefix("::") }
      modules = (decisions.methods + decisions.variables).map { _1.owner.delete_prefix("::") }.uniq.select { !classes.include?(_1) && held_unseen.(_1) }.to_set
      decisions.methods.each { |row| held << [row.owner.delete_prefix("::"), row.singleton, row.name.to_sym] if row.type.nil? && modules.include?(row.owner.delete_prefix("::")) }
      decisions.variables.each { |row| kept << [row.owner.delete_prefix("::"), row.name.to_sym] if row.type.nil? && modules.include?(row.owner.delete_prefix("::")) }
      reader = bodies_reader(decisions, texts.merge(apart), writer, project, facts, held, kept, late) or return []

      alone = methods.select { _1.family.empty? && _1.library.nil? && _1.replaced.nil? && _1.taken.nil? }.to_set { [_1.owner, _1.name, _1.singleton] }
      scopes = facts.templates.to_h { [_1.path, _1.code.to_s] }.merge(texts).transform_values { NewLines.scopes(_1) }
      silent = scopes.values.flatten.select(&:silent).reduce(Set.new) { |all, scope| all | scope.names } #: Set[String]
      left = [] #: Array[NewLines::Written]
      read = lambda do |owner, name, singleton, value|
        type = reader.signed.written(value) unless value.is_a?(Reading::Unknown)
        left << NewLines::Written.new(owner: owner, name: name, singleton: singleton, type: type, values: []) if type
      end #: ^(String, String, bool, Reading::Unknown | Set[Reading::Atom]) -> void
      # A body may call many others, one in the other.
      Thread.new do
        Thread.current.report_on_exception = false
        decisions.methods.each do |row|
          plain = row.owner.delete_prefix("::")
          next if row.type || held.include?([plain, row.singleton, row.name.to_sym]) || silent.include?(row.name)
          next if !alone.include?([row.owner, row.name, row.singleton]) || writer.library_above?(plain, row.singleton, row.name)

          read.(row.owner, row.name, row.singleton, reader.result(plain, row.singleton, row.name.to_sym))
        end
        decisions.variables.each do |row|
          plain = row.owner.delete_prefix("::")
          next if row.type || plain.empty? || kept.include?([plain, row.name.to_sym]) || silent.include?(row.name)

          read.(row.owner, row.name, false, reader.variable(plain, row.name.to_sym))
        end
      end.join
      left
    end

    # The type that its own body gives each method of a library that the texts
    # name and that nothing else types, whatever a call passes. It is read
    # with no type of the rounds and from no text of the app, so it stands on
    # neither, and the rounds start from it.
    # @rbs texts: Hash[String, String]
    # @rbs apart: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs project: Project | ScarpProject
    # @rbs facts: Facts
    # @rbs late: Reading::Late
    #: (Hash[String, String], Hash[String, String], Signatures::Writer, Project | ScarpProject, Facts, Reading::Late) -> Array[Results::Decision]
    def library_types(texts, apart, writer, project, facts, late)
      reader = bodies_reader(Results::NONE, texts.merge(apart), writer, project, facts, Set.new, Set.new, late, libraries: true) or return []
      words = [*texts.values, *facts.templates.map { _1.code.to_s }].reduce(Set.new) { |all, text| all.merge(text.gsub(/\w+[?!]?/)) } #: Set[String]
      found = [] #: Array[Results::Decision]
      Thread.new do
        Thread.current.report_on_exception = false
        writer.untyped_of_libraries(words).each do |owner, method|
          given = lambda do |on|
            value = reader.result(on, method.singleton, method.name.to_sym)
            type = reader.signed.written(value) unless value.is_a?(Reading::Unknown)
            next false unless type

            found << Results::Decision.new(owner: "::#{on}", name: method.name, singleton: method.singleton, type: type, reason: nil, pure: false, steady: false, takes: nil)
          end #: ^(String) -> untyped
          given.(owner) || (writer.numbers(method).each(&given) if owner == Signatures::NUMERIC)
        end
      end.join
      found
    end

    # The rounds change the generated signatures but most library files
    # stay the same. Reuse only their parses, and let RBS choose the files
    # and resolve all names afresh, including names in unchanged files.
    # @rbs module-self RBS::EnvironmentLoader
    module BodySignatures
      # @rbs @parsed: Hash[Pathname, RBS::Source::RBS]

      #: (Hash[Pathname, RBS::Source::RBS]) -> RBS::Environment
      def environment(parsed)
        @parsed = parsed
        RBS::Environment.from_loader(self).resolve_type_names
      end

      #: () { (RBS::EnvironmentLoader::source, Pathname, RBS::Buffer, Array[RBS::AST::Declarations::t], Array[RBS::AST::Directives::t]) -> void } -> void
      def each_signature
        Declarations.each_library_file(self) do |source, path, text|
          file = @parsed[path]
          unless file && file.buffer.content == text
            file = @parsed[path] = HandLines.source(path.to_s, text)
          end
          yield source, path, file.buffer, file.declarations, file.directives
        end
      end
    end

    # @rbs @body_signatures: Hash[Pathname, RBS::Source::RBS]

    # The reader of the bodies with the signatures of the decisions, nil
    # where the booted app gave no answers to read them by.
    # @rbs decisions: Results::Decisions
    # @rbs texts: Hash[String, String]
    # @rbs writer: Signatures::Writer
    # @rbs project: Project | ScarpProject
    # @rbs facts: Facts
    # @rbs held: Set[[String, bool, Symbol]]
    # @rbs kept: Set[[String, Symbol]]
    # @rbs late: Reading::Late
    # @rbs libraries: bool -- whether it leaves the app's own bodies unread
    #: (Results::Decisions, Hash[String, String], Signatures::Writer, Project | ScarpProject, Facts, Set[[String, bool, Symbol]], Set[[String, Symbol]], Reading::Late, ?libraries: bool) -> Reading::Reader?
    def bodies_reader(decisions, texts, writer, project, facts, held, kept, late, libraries: false)
      return nil if texts.empty?

      write_wanted(writer.files_for(decisions, hypotheses: @hypotheses))
      signatures = File.join(@root, "sig")
      loader = project.libraries(texts.keys.first.to_s).first or return nil
      loader.add(path: Pathname(signatures))
      shared = loader.extend(BodySignatures) #: RBS::EnvironmentLoader & BodySignatures
      env = shared.environment(@body_signatures)
      root = File.realpath(@root)
      own = texts.keys.select { File.file?(File.join(root, _1)) }.map { File.join(root, _1) }
      program = @program || Reading.open(File.join(@root, Reading::LOOKUP), own: own, pages: facts.templates.map { _1.code.to_s }, withdrawn: @unread_premises)
      return nil if program.nil?

      @program = program
      # A mailer's action is written to return its mail, and one that calls no
      # `mail` gives an ActionMailer::Base::NullMail, which answers every name
      # with nil. So no body of the mail's class says what a call on it gives.
      mails = facts.namespaces.any? { !_1.mailer_actions.empty? }
      reader = nil #: Reading::Reader?
      reader = program.reader(env, signatures: signatures, held: held, held_variables: kept) do |entry, on|
        classes = reader&.classes
        next :late if classes.nil? || late.answers?(entry, on, classes) || (mails && on.any? { !_1.itself && _1.name == Signatures::MESSAGE })

        :signed if libraries && entry.place.is_a?(Array) && (own.include?(entry.place[0]) || entry.place[0].start_with?("#{root}/"))
      end
    end

    # The decisions with those of the narrower types that bring no new line of
    # a check (NewLines): the block gives what a check says, hints included,
    # with the signatures of the decisions.
    # @rbs decisions: Results::Decisions
    # @rbs left: Array[NewLines::Written]
    # @rbs scopes: Hash[String, Array[NewLines::Scope]]
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    # @rbs libraries: bool -- whether left holds the types of the libraries too
    #: (Results::Decisions, Array[NewLines::Written], Hash[String, Array[NewLines::Scope]], ?libraries: bool) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def without_new_lines(decisions, left, scopes, libraries: false, &check)
      return decisions if left.empty?

      place = ->(line) { [line.path, line.line, line.column, line.id] } #: ^(Diagnostic) -> [String, Integer, Integer, String]
      known = check.call(libraries ? decisions.with(library: []) : decisions).to_set(&place)
      until left.empty?
        types = left.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }
        variables = left.select { _1.name.start_with?("@") }.to_h { [[_1.owner, _1.name], _1.type] }
        tried = decisions.with(methods: decisions.methods.map do |row|
          type = types.fetch([row.owner, row.name, row.singleton], nil)
          type ? row.with(type: type, reason: nil) : row
        end)
        tried = tried.with(library: tried.library.select { |row| types.key?([row.owner, row.name, row.singleton]) }) if libraries
        tried = tried.with(variables: tried.variables.map { |row| variables.key?([row.owner, row.name]) ? row.with(type: variables.fetch([row.owner, row.name]), reason: nil) : row }) unless variables.empty?
        more = check.call(tried).reject { NewLines::UNREACHED.include?(_1.id) || known.include?(place.call(_1)) }
        return tried if more.empty?

        left -= more.flat_map do |line|
          scope = scopes.fetch(line.path, []).select { _1.lines.cover?(line.line) }.min_by { _1.lines.size }
          NewLines.blamed(line.message, line.line, scope, left)
        end
      end
      libraries ? decisions.with(library: []) : decisions
    end

    # The decisions without the types that the rounds gave only since they had
    # those of the bodies, where one brings a new line of a check. Such a line
    # is outside the def that a body's type was held to: a parameter takes
    # what a call passes, and the check then reads the method with it, though
    # the type that the call passed was withdrawn. What a rule gave after the
    # rounds, as void, follows from no body and stays.
    # @rbs decisions: Results::Decisions
    # @rbs before: Results::Decisions -- as the rounds first settled, with none of those types
    # @rbs ruled: Results::Decisions -- as they settled at last, before any other rule
    # @rbs bodied: Array[NewLines::Written]
    # @rbs scopes: Hash[String, Array[NewLines::Scope]]
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Results::Decisions, Results::Decisions, Array[NewLines::Written], Hash[String, Array[NewLines::Scope]]) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def without_followers(decisions, before, ruled, bodied, scopes, &check)
      read = bodied.to_set { [_1.owner, _1.name, _1.singleton] }
      methods = before.methods.reject(&:type).to_h { [[_1.owner, _1.name, _1.singleton], _1] }
      variables = before.variables.reject(&:type).to_h { [[_1.owner, _1.name], _1] }
      parameters = before.parameters.reject(&:type).to_h { [[_1.owner, _1.method, _1.parameter], _1] }
      left = ruled.methods.select { _1.type && methods.key?([_1.owner, _1.name, _1.singleton]) && !read.include?([_1.owner, _1.name, _1.singleton]) }.map { [_1.owner, _1.name, _1.singleton] } +
        ruled.variables.select { _1.type && variables.key?([_1.owner, _1.name]) && !read.include?([_1.owner, _1.name, false]) }.map { [_1.owner, _1.name] } +
        ruled.parameters.select { _1.type && parameters.key?([_1.owner, _1.method, _1.parameter]) }.map { [_1.owner, _1.method, _1.parameter] } #: Array[Array[String | bool]]
      return decisions if left.empty?

      # The three kinds of place never have the same name in full.
      with = lambda do |kept|
        gone = left.to_set - kept
        decisions.with(
          methods: decisions.methods.map { |row| gone.include?(place = [row.owner, row.name, row.singleton]) ? methods.fetch(place) : row },
          variables: decisions.variables.map { |row| gone.include?(place = [row.owner, row.name]) ? variables.fetch(place) : row },
          parameters: decisions.parameters.map { |row| gone.include?(place = [row.owner, row.method, row.parameter]) ? parameters.fetch(place) : row }
        )
      end #: ^(Array[Array[String | bool]]) -> Results::Decisions
      place = ->(line) { [line.path, line.line, line.column, line.id] } #: ^(Diagnostic) -> [String, Integer, Integer, String]
      # The step before ended with these decisions, so their lines are kept
      # still: they are asked for ahead of the ones that are not.
      lines = check.call(decisions)
      known = check.call(with.call([])).to_set(&place)
      kept = left
      until kept.empty?
        tried = with.call(kept)
        more = (tried == decisions ? lines : check.call(tried)).reject { NewLines::UNREACHED.include?(_1.id) || known.include?(place.call(_1)) }
        return tried if more.empty?

        gone = more.flat_map do |line|
          scope = scopes.fetch(line.path, []).select { _1.lines.cover?(line.line) }.min_by { _1.lines.size }
          here = kept.select { |one| scope && (scope.name == one[1].to_s.delete_prefix("self.") || scope.names.include?(one[1].to_s)) }
          here.empty? ? kept : here
        end
        kept -= gone
      end
      with.call([])
    end

    # The classes that a missing method's exception is one of.
    MISSING = %w[NoMethodError NameError StandardError Exception Object BasicObject].freeze #: Array[String]

    # The interface of each parameter that has no type and that every run of
    # the body asks for a method (Interfaces), after the callers were asked:
    # the block gives what a check says with the signatures of the
    # decisions, and what the checker says by itself, which reads none of
    # the notes that sigfactory puts in the code: first without any
    # interface and then with those left, until no line takes one away.
    # @rbs decisions: Results::Decisions
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    # @rbs methods: Array[Results::Method]
    # @rbs texts: Hash[String, String]
    # @rbs pages: Array[Templates::Read] -- the templates that the checker reads
    # @rbs apart: Hash[String, String] -- the app's other code
    # @rbs calls: Array[Parameters::Call]
    # @rbs paged: Array[Parameters::Call] -- those in the pages
    # @rbs doubted: Set[[String, Integer]]
    # @rbs moved: Set[[String, Integer]] -- see Interfaces.targets
    # @rbs replaceable: Hash[[String, Integer], String]
    # @rbs keeping: Keeping?
    # @rbs silent: Set[String] -- the files that no check reads (Project#only_read), where an interface asks nobody for anything
    # @rbs &check: (Results::Decisions) -> [Array[Diagnostic], Array[Diagnostic]]
    #: (Results::Decisions, Signatures::Writer, Facts, Array[Results::Method], Hash[String, String], Array[Templates::Read], Hash[String, String], Array[Parameters::Call], Array[Parameters::Call], Set[[String, Integer]], Set[[String, Integer]], Hash[[String, Integer], String], Keeping?, Set[String]) { (Results::Decisions) -> [Array[Diagnostic], Array[Diagnostic]] } -> Array[Interfaces::Decision]
    def interfaces(decisions, writer, facts, methods, texts, pages, apart, calls, paged, doubted, moved, replaceable, keeping, silent, &check)
      known = writer.asked(methods, decisions)
      methods_of = Needs.new(texts, ->(_, _) { [] }).methods
      methods_of.each do |key, found|
        why = found.filter_map { replaceable[[_1.path, _1.node.location.start_line]] }.first
        known.open[key] ||= why if why
      end
      known.families.reject! { |key, _| (found = methods_of[key]) && found.all? { |each| silent.include?(each.path) } }
      whole = apart.merge(texts)
      definitions = Redefined.definitions(whole)
      known.makes.merge(writer.makers(definitions))
      held = facts.namespaces.flat_map { [*_1.defined_methods, *_1.generated_methods] }.to_set(&:name)
      targets = Interfaces.targets(calls, doubted, moved, known)
      replaced = Interfaces.replaced(definitions, whole, held)
      once = Interfaces.once(calls, whole)
      takes = association_writes(facts, writer, definitions, replaced, whole)
      handed = PassedOn.new(methods_of, targets, -> { overloads(writer.files_for(decisions, hypotheses: @hypotheses)) })
      # The signatures of Ruby and of the gems refuse some values that run,
      # as a number where to_s is all that is called. In an app the callers
      # show it, and a gem has callers that nobody reads.
      marked = plain? ? [] : handed.marked(known) #: Array[Interfaces::Decision]
      handed.hear(check.call(decisions.with(interfaces: marked)).fetch(1)) unless marked.empty?
      gems = Contracts.places(@contracts, facts.bodies).reject { |row| facts.other_holders.include?(row.method) || row.calls.any? { replaced.call(_1.to_sym) } }
      listed = LibraryPlaces.new(LibraryPlaces.standing(facts.core_places, facts.ruby) + gems, routes: writer.plain_routes)
      targets = Interfaces.elements(targets, whole, known.everyone, definitions, facts.namespaces)
      library = ->(key, place, shapes) { listed.at(key, place, shapes) } #: ^(String, Needs::place, Array[String]?) -> LibraryPlaces::Place?
      stored = stored(keeping, methods_of, targets, writer, whole)
      told = Interfaces.narrowed(calls, doubted)
      on_lists = Interfaces.replaced_on_lists(definitions, whole, facts.namespaces)
      outer = facts.outside.to_a.to_h { [_1.namespace.name, _1.namespace.kind] }
      # `is_a?` takes any class or module, and asks the value nothing.
      kinds = ->(name) { name.match?(/\A(?:[A-Z]\w*::)*[A-Z]\w*\z/) && (writer.declared.declared?(name) || outer.key?(name)) } #: ^(String) -> bool
      own = Interfaces.classes(facts.namespaces.select { _1.kind == "class" }.map(&:name), replaced)
      # A missing method raises a NoMethodError, which no rescue of such a class takes.
      valued = LibraryObjects.values(texts.merge(apart))
      apart_from = lambda do |name|
        next false if MISSING.include?(writer.declared.real_name(name)) || valued.nil? || valued.include?(name.split("::").fetch(-1)) || replaced.call(:===)

        own.call(name) || (kinds.call(name) && !writer.declared.module?(name) && outer[name] != "module")
      end #: ^(String) -> bool
      # A loader and instance_variable_set write a variable with no line that names it so.
      hashes = PlainHashes.new(whole, replaced, listed: Interfaces.replaced_on_hashes(definitions, whole, facts.namespaces), held: lambda do
        named, any, inside = Workspace.variable_sets(whole)
        Set.new([*named.keys, *inside.keys.filter_map(&:last)]) unless any || inside.any? { |(_, name), _| name.nil? }
      end)
      looks = ->(call) { hashes.reads?(call) || hashes.keeps?(call) } #: ^(PlainHashes::keyed) -> bool
      needs = Needs.new(texts, targets, once:, replaced:, listed: on_lists, others: apart.values, takes:, library:, told:, stored:, apart: apart_from, looks:, checks: class_checks(facts, writer, replaced, whole, definitions), blank: blank(facts, whole), wants: ->(path, call, spots) { !plain? ? handed.types(path, call, spots) : [] })
      any = AnyValue.new(needs.methods, targets, everyone: known.everyone, equals: Interfaces.equals(calls, facts.models.map { "::#{_1.name}" }, replaced),
                                                 narrowed: told, classes: Interfaces.classes(facts.namespaces.map(&:name), replaced), kinds:, looks:, library:,
                                                 landed: ->(key, call, place) { needs.landed(key, call, place) }, listed: on_lists, uses: ->(definition, place) { needs.uses(definition, place) }, stored:)
      only = lambda do |key, place|
        found = methods_of.fetch(key, [])
        !found.empty? && found.all? { |each| (name = Needs.all_places(each.node)[place]) && handed.only?(each, name) }
      end #: ^(String, Needs::place) -> bool
      rows, refused = Interfaces.candidates(needs, known, any, answers: ->(type, name) { writer.shows?(type, name) }, only:)
      return refused if rows.empty?

      # Read only where a caller is refused, since it reads all of the code.
      loose = nil #: [^(String, Array[String]) -> bool, Array[String], Set[String]]?
      may = lambda do |arm, name|
        next writer.may_fit?(arm, name) if Interfaces.wanted?(name) || Results.arms(name).size > 1
        next writer.may_be?(arm, name) if name.start_with?("::")

        given, queried, blocks = loose ||= [Interfaces.loose(whole), QueryNames.of(whole.values, facts).to_a, writer.taking_blocks(written_blocks)]
        plain? || (blocks.include?(name) && !Interfaces::VALUES.include?(arm)) || given.call(name, writer.lineage_of(arm)) || queried.any? { _1 == name || (_1.include?(QueryNames::ANY) && File.fnmatch?(_1, name)) } || writer.may_answer?(arm, name)
      end #: ^(String, String) -> bool
      # A literal has its own class, even if other classes answer this
      # name with a block. Look for additions both at boot and in the code
      # that can run later, including the test helper.
      changed_examples = nil #: bool?
      literal_may = lambda do |arm, name|
        if changed_examples.nil?
          changed_examples = ClosedWorld.constants_given(whole.values, ["RSpec"]).any? ||
                             ClosedWorld.defined_names(definitions, whole, %w[test it specify describe context]).any?
        end
        next true if changed_examples

        answers = facts.literal_answers&.[](arm)
        next true unless answers && !answers.include?("method_missing") && !answers.include?(name)
        next true if Interfaces.wanted?(name) || name.start_with?("::")

        # The signature lineage can omit a superclass of a core class,
        # for example Numeric above Integer. Its later writes count too.
        patch = facts.patches.find { _1.name == arm.delete_prefix("::") }
        next true unless patch

        given, queried, = loose ||= [Interfaces.loose(whole), QueryNames.of(whole.values, facts).to_a, writer.taking_blocks(written_blocks)]
        given.call(name, writer.lineage_of(arm) | patch.ancestors) || queried.any? { _1 == name || (_1.include?(QueryNames::ANY) && File.fnmatch?(_1, name)) }
      end #: ^(String, String) -> bool
      without = check.call(decisions).map { said(_1) }
      # The checker gives a call of a template by the file it read, and a
      # line of one by the template.
      page_paths = pages.to_h { [_1.checked, _1.path] }
      placed = calls + paged.map { |call| call.with(path: page_paths.fetch(call.path, call.path)) }
      written = texts.merge(pages.to_h { [_1.path, _1.text] })
      until rows.empty?
        with = check.call(decisions.with(interfaces: rows.map(&:decision))).map { said(_1) }
        lines, plain = [0, 1].map do |way|
          now, before = with.fetch(way), without.fetch(way)
          (now.keys - before.keys).map { now.fetch(_1) } + (before.keys - now.keys).map { before.fetch(_1).with(gone: true) }
        end
        # Where sigfactory's check says nothing, it knows more of the code.
        places = lines.to_a.to_set { [_1.path, _1.line, _1.column] }
        lines = lines.to_a + plain.to_a.reject { places.include?([_1.path, _1.line, _1.column]) }.map { _1.with(plain: true) }
        gone, looser = Interfaces.refuted(rows, lines, calls: placed, doubted:, texts: written, makes: known.makes, everyone: known.everyone, may:, literal_may:, own: ->(name) { writer.own?(name) }, held: writer.declared.held_interfaces)
        break if gone.empty? && looser.empty?

        rows, taken = Interfaces.settle(rows, gone, looser)
        refused.concat(taken)
      end
      rows.map(&:decision) + refused
    end

    # Whether an object that runs a method may lack Kernel's raise, so that
    # what stands behind a `raise` may run: one of a class below BasicObject.
    # Where there is such a class, a method of any module may run on one.
    # @rbs facts: Facts
    # @rbs whole: Hash[String, String]
    #: (Facts, Hash[String, String]) -> ^(String) -> bool
    def blank(facts, whole)
      named = facts.other_raises.filter_map { _1.delete_suffix("#raise") if _1.end_with?("#raise") }.to_set
      # A class that no boot made counts by its last name, and so does each
      # class that names one of these as its superclass.
      above = whole.each_value.flat_map { |text| text.scan(/\bclass\s+([\w:]+)\s*<\s*([\w:]+)/) }.uniq.map { |name, over| [name.to_s.split("::").last.to_s, over.to_s.split("::").last.to_s] }
      last = Set["BasicObject", "ProxyObject", *named.map { _1.split("::").last.to_s }]
      loop do
        more = above.select { |name, over| last.include?(over) && !last.include?(name) }
        break if more.empty?

        last.merge(more.map(&:first))
      end
      none = last.size == 2
      modules = facts.namespaces.select { _1.kind == "module" }.to_set(&:name)
      lambda do |key|
        owner = key[/\A(?:::)?(.+)#/, 1] or next false
        !none && (last.include?(owner.split("::").last.to_s) || modules.include?(owner))
      end
    end

    # What a test of a value's class says of it, nil where no app was booted
    # to say how its classes answer one.
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    # @rbs replaced: ^(Symbol) -> bool
    # @rbs whole: Hash[String, String] -- every text of the app
    # @rbs definitions: Array[Redefined::Definition]
    #: (Facts, Signatures::Writer, ^(Symbol) -> bool, Hash[String, String], Array[Redefined::Definition]) -> ClassChecks?
    def class_checks(facts, writer, replaced, whole, definitions)
      held = facts.class_checks or return nil
      # Active Support's own two say of Time and the numbers alone that they are one.
      others = facts.stand_ins - ClassTests::READ
      asked = @asked_classes && !AssociationWrites.stood_in?(whole, others) ? ClassChecks::QUESTIONS.reject { replaced.call(_1) } : [] #: Array[Symbol]
      asked -= [:nil?] if asked.include?(:nil?) && StandIns.named?(whole, held.fetch("nils"))
      outer = facts.outside.to_a.select { %w[class module].include?(_1.namespace.kind) }.to_set { _1.namespace.name }
      known = ->(name) { (writer.declared.declared?(name) && !writer.declared.alias?(name)) || outer.include?(name) } #: ^(String) -> bool
      later = ClosedWorld.mixed_later(whole, ran: ran(facts), held: booted_names(facts), boot: ClosedWorld.boot(whole, hooks(facts), definitions))
      ClassChecks.new(whole, own: facts.namespaces.select { %w[class module].include?(_1.kind) }.to_set(&:name), known:, apart: held.fetch("apart"), shadowed: held.fetch("shadowed"), inside: held.fetch("inside"), later:,
                             parameters: ->(name) { writer.declared.type_params(name).size }, equal: !replaced.call(:===), negation: !replaced.call(:!), asked:)
    end

    # The overloads of each method in signatures, by its name as the checker
    # spells it.
    # @rbs files: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, Array[RBS::MethodType]]
    def overloads(files)
      found = {} #: Hash[String, Array[RBS::MethodType]]
      files.each do |path, text|
        queue = Declarations.kept(path, text).map { ["", _1] } #: Array[[String, untyped]]
        while (entry = queue.pop)
          namespace, member = entry
          case member
          when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
            name = member.name.absolute? ? member.name.to_s : "#{namespace}::#{member.name}"
            queue.concat(member.members.map { [name, _1] })
          when RBS::AST::Members::MethodDefinition
            found["#{namespace}#{member.singleton? ? "." : "#"}#{member.name}"] = member.overloads.map(&:method_type)
          end
        end
      end
      found
    end

    # The class that Active Record takes at each place of a call, nothing
    # where the app does not hold the bodies that raise for another one, or
    # where code of the app may answer the question they ask, `is_a?`, with
    # a method of its own or with a method_missing on an object that has
    # none of Ruby's.
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs replaced: ^(Symbol) -> bool
    # @rbs whole: Hash[String, String] -- every text of the app
    #: (Facts, Signatures::Writer, Array[Redefined::Definition], ^(Symbol) -> bool, Hash[String, String]) -> (^(Prism::CallNode, Array[String]) -> Hash[Needs::place, [String, bool]])
    def association_writes(facts, writer, definitions, replaced, whole)
      if Contracts.unraised(@contracts, facts.bodies, AssociationWrites::RAISES) || replaced.call(:is_a?) || AssociationWrites.stood_in?(whole, facts.stand_ins)
        return ->(_, _) { {} }
      end

      # The facts speak of the models that the boot held. A class below one
      # that only a text shows, as in a test, may declare the name again.
      known = facts.models.to_set(&:name)
      models = facts.models.to_h do |model|
        targets = facts.association_targets[model.name] if writer.below(model.name).all? { known.include?(_1) }
        sure = model.associations.select { |each| each.model && targets && targets[each.name] == each.model && !writer.late(model.name, false, "#{each.name}=") }
        ["::#{model.name}", sure.to_h { |each| [each.name, "::#{each.model}"] }]
      end #: Hash[String, Hash[String, String]]
      columns = facts.models.to_h { |model| ["::#{model.name}", (model.attributes.map(&:name) + model.aliases.keys).to_set] } #: Hash[String, Set[String]]
      modules = facts.namespaces.select { _1.kind == "module" }.to_set(&:name)
      writes = AssociationWrites.new(models, columns, ->(name) { writer.related(name) }, definitions, modules)
      ->(call, reached) { writes.of(call, reached) }
    end

    # The method whose parameters each delegate has (Writer#delegate_takes),
    # where no text of the app may give the delegate, what it calls first, or
    # the method another body than the one the facts show.
    # @rbs delegations: Array[Results::Delegation]
    # @rbs methods: Array[Results::Method]
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    # @rbs whole: Hash[String, String] -- every text of the app
    #: (Array[Results::Delegation], Array[Results::Method], Signatures::Writer, Facts, Hash[String, String]) -> Hash[[String, String], String]
    def delegate_takes(delegations, methods, writer, facts, whole)
      plain = methods.reject { _1.singleton || _1.declared || _1.overloaded || _1.replaced }.to_set { [_1.owner, _1.name] }
      found = {} #: Hash[Results::Delegation, String]
      delegations.each do |each|
        takes = plain.include?([each.owner, each.name]) ? writer.delegate_takes(each) : nil
        found[each] = takes if takes
      end
      return {} if found.empty?

      # A delegate line in the included block of a concern names no owner, and
      # the booted app says which classes ran it.
      placed = whole.values.flat_map { Outline.included_delegations(_1) }.map { _1.fetch(1) }.tally
      loose = ->(each) { each.label == "delegate" && each.owners.nil? && each.names&.all?(String) } #: ^(Redefined::Definition) -> bool
      definitions = Redefined.definitions(whole)
      lines = definitions.select(&loose).flat_map { _1.names.to_a }.tally
      settled = definitions.reject { |each| loose.call(each) && each.names.to_a.all? { lines[_1] == placed[_1.to_s] } }
      writes = Workspace.writes_among(settled, writer, facts)
      objects = Workspace.on_objects(whole)
      found.select do |each, takes|
        owner, side, name = takes.rpartition(/[.#]/)
        next false if objects.intersect?(Set[nil, each.to, each.name, name.to_s])

        own = writer.defines?(owner.delete_prefix("::"), side == ".", name) ? 1 : 0
        writes.givers(each.owner, each.to, false).zero? && writes.givers(each.owner, each.name, false) <= 1 && writes.givers(owner, name, side == ".") <= own
      end.transform_keys { |each| [each.owner, each.name] }
    end

    # The method whose parameters each method that helper_method writes has
    # (Writer#helper_takes), where no text of the app may give the module's
    # method or the controller's another body than the one the facts show.
    # @rbs forwards: Hash[[String, String], [String, String]]
    # @rbs methods: Array[Results::Method]
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    # @rbs whole: Hash[String, String] -- every text of the app
    #: (Hash[[String, String], [String, String]], Array[Results::Method], Signatures::Writer, Facts, Hash[String, String]) -> Hash[[String, String], String]
    def helper_takes(forwards, methods, writer, facts, whole)
      plain = methods.reject { _1.singleton || _1.declared || _1.overloaded || _1.replaced }.to_set { [_1.owner, _1.name] }
      found = {} #: Hash[[String, String], String]
      forwards.each do |key, target|
        takes = plain.include?(key) ? writer.helper_takes(target.fetch(0).delete_prefix("::"), target.fetch(1)) : nil
        found[key] = takes if takes && plain.include?([takes.rpartition("#").fetch(0), target.fetch(1)])
      end
      return {} if found.empty? || Workspace.other_controller?(whole)

      definitions = Redefined.definitions(whole)
      return {} if definitions.any? { |each| each.names&.any? { _1 === "controller" } }

      writes = Workspace.writes_among(definitions, writer, facts)
      objects = Workspace.on_objects(whole)
      found.reject do |(helpers, name), takes|
        controller = forwards.fetch([helpers, name]).fetch(0)
        family = [controller, *writer.below(controller.delete_prefix("::")).map { "::#{_1}" }]
        # The one def may stand in a concern, which code could mix into the
        # views' module too: that body takes the same.
        owner = takes.rpartition("#").fetch(0)
        own = facts.namespace(owner.delete_prefix("::"))&.kind == "module" ? 1 : 0
        objects.intersect?(Set[nil, name]) || writes.givers(helpers, name, false) > own || [owner, *family].any? { writes.givers(_1, name, false) > 1 }
      end
    end

    # Whether a text may give a view another controller than the one that
    # made it, or mix a controller's module of helper methods into another
    # class. A plain word is enough, but for the `data-controller=` of HTML:
    # a text of an app names these for nothing else.
    # @rbs whole: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.other_controller?(whole) = whole.each_value.any? { _1.match?(/\bassign_controller\b|\.controller\s*=(?![=~>])|[:"']controller=(?=["'),\s]|\z)|@_controller\b|\bHelperMethods\b|\b_helpers\b/) }

    # The definitions, asked by the class they may reach.
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs writer: Signatures::Writer
    # @rbs facts: Facts
    #: (Array[Redefined::Definition], Signatures::Writer, Facts) -> AssociationWrites
    def self.writes_among(definitions, writer, facts)
      AssociationWrites.new({}, {}, ->(name) { writer.related(name) }, definitions, facts.namespaces.select { _1.kind == "module" }.to_set(&:name))
    end

    # The names of the methods that code gives one object, which answer ahead
    # of its class's own, and nil where a text does not write such a name.
    # @rbs whole: Hash[String, String]
    #: (Hash[String, String]) -> Set[String?]
    def self.on_objects(whole) = whole.values.flat_map { AssociationWrites.on_objects(_1) }.to_set

    # Why the rests of each delegate that takes no other method's
    # parameters stay untyped, one row for each.
    # @rbs delegations: Array[Results::Delegation]
    # @rbs handing: Hash[[String, String], String]
    # @rbs undelegated: String?
    # @rbs writer: Signatures::Writer
    #: (Array[Results::Delegation], Hash[[String, String], String], String?, Signatures::Writer) -> Array[Parameters::Decision]
    def delegate_rests(delegations, handing, undelegated, writer)
      delegations.uniq { [_1.owner, _1.name] }.reject { handing.key?([_1.owner, _1.name]) }.flat_map do |each|
        unsure = each.allow_nil == false ? "the text does not settle which method that is" : "a nil #{each.to} may give nil whatever they are"
        why = undelegated || "it hands its arguments to #{each.method} on #{each.to}, and #{unsure}"
        writer.rests(each.owner, each.name).map do |parameter|
          Parameters::Decision.new(owner: each.owner, method: each.name, parameter:, type: nil, reason: "#{why}, so sigfactory leaves it untyped")
        end
      end
    end

    # The methods with why the body of each may change the list of values
    # that a rest of it holds, or hand it on whole.
    # @rbs needs: Needs
    # @rbs methods: Array[Parameters::Method]
    #: (Needs, Array[Parameters::Method]) -> Array[Parameters::Method]
    def self.following(needs, methods)
      methods.map do |method|
        kinds = method.parameters.map(&:kind) & Parameters::RESTS
        next method if kinds.empty?

        key = method.name.start_with?("self.") ? "#{method.owner}.#{method.name.delete_prefix("self.")}" : "#{method.owner}##{method.name}"
        method.with(unfollowed: kinds.filter_map do |kind|
          why = needs.unfollowed(key, kind == "rest" ? Rests::LIST : Rests::KEYS) || ("no text shows its def, which may change it" unless needs.methods.key?(key)) and [kind, why]
        end.to_h)
      end
    end

    # What the signatures that sigfactory wrote declare, in the files that
    # may give a method a block it cannot do without.
    #: () -> Declarations
    def written_blocks
      written_signatures.each_with_object(Declarations.new) do |path, read|
        text = held_text(path).to_s
        read.add(Declarations.kept(path, text)) if text.match?(/[^?] \{ /)
      end
    end

    # What a check says, line by line. The checkers number the type
    # variables they could not solve, and the numbers differ between runs, as
    # the order of a union's types may.
    # @rbs diagnostics: Array[Diagnostic]
    #: (Array[Diagnostic]) -> Hash[[String, Integer, Integer, String], Interfaces::Line]
    def said(diagnostics)
      # An interface may expose an empty collection that the checker
      # previously accepted as untyped. Its request for element types
      # says nothing about the methods the collection answers, so it is
      # no evidence against the interface.
      diagnostics.reject do |row|
        row.path.start_with?("test/", "spec/") && row.id == "Ruby::UnannotatedEmptyCollection" && row.severity == "warning"
      end.to_h do |row|
        message = row.message.gsub(/\(\d+\)/, "()")
        [[row.path, row.line, row.column, message.scan(/[\w:]+|[^\w\s]/).sort.join(" ")], Interfaces::Line.new(path: row.path, line: row.line, column: row.column, message:, gone: false, plain: false)]
      end
    end

    # The defs held for a collection that they change whose result no element
    # of it decides (CalledEnds), by path and line.
    # @rbs project: Project | ScarpProject
    # @rbs results: Array[Results::Result]
    # @rbs calls: Array[Parameters::Call]
    # @rbs held: Hash[[String, Integer], Widened::Held]
    # @rbs given: Hash[[String, String], Array[String]]
    #: (Project | ScarpProject, Array[Results::Result], Array[Parameters::Call], Hash[[String, Integer], Widened::Held], Hash[[String, String], Array[String]]) -> Set[[String, Integer]]
    def apart_results(project, results, calls, held, given)
      found = Set.new #: Set[[String, Integer]]
      return found if held.empty?

      rows = results.group_by { [_1.path, _1.line] } #: Hash[[String, Integer], Array[Results::Result]]
      by_path = calls.group_by(&:path)
      declared = project.declared_overloads
      held.each do |place, row|
        said = rows.fetch(place, [])
        next if row.open || said.size != 1

        node = row.entry.node
        types = given.filter_map { |(method, parameter), each| [parameter, each] if method == node.name.to_s }.to_h
        found << place if CalledEnds.stands?(node, said.fetch(0), by_path.fetch(place.first, []), types, declared)
      end
      found
    end

    # The writes of instance variables in such defs whose value no element of
    # a collection decides, by path, line, and name.
    # @rbs project: Project | ScarpProject
    # @rbs assigned: Array[Results::Assignment]
    # @rbs calls: Array[Parameters::Call]
    # @rbs held: Hash[[String, Integer], Widened::Held]
    # @rbs given: Hash[[String, String], Array[String]]
    #: (Project | ScarpProject, Array[Results::Assignment], Array[Parameters::Call], Hash[[String, Integer], Widened::Held], Hash[[String, String], Array[String]]) -> Set[[String, Integer, String]]
    def apart_writes_of(project, assigned, calls, held, given)
      found = Set.new #: Set[[String, Integer, String]]
      rows = assigned.group_by(&:path)
      held = held.reject { |place, row| row.open || !rows.key?(place.first) }
      return found if held.empty?

      by_path = calls.group_by(&:path)
      declared = project.declared_overloads
      held.each do |(path, _line), row|
        node = row.entry.node
        types = given.filter_map { |(method, parameter), each| [parameter, each] if method == node.name.to_s }.to_h
        CalledEnds.writes(node, rows.fetch(path), by_path.fetch(path, []), types, declared).each { |line, name| found << [path, line, name] }
      end
      found
    end

    # The defs that read a local the checker does not follow, as
    # "path:line", and the lines around its reads, by path: each local of
    # Reassigned's, but those whose writes the checker typed at the type of
    # the first one, in a def it reports nothing in. The diagnostics are
    # asked for only in the files that hold such a local. The third value
    # holds those defs whose only such local is a loose one
    # (Reassigned.loose), for their own reason. A def whose text told the
    # checker that each such local is untyped (LocalNotes) is none of them.
    # @rbs project: Project | ScarpProject
    # @rbs reassigned: Hash[String, Reassigned::Found]
    # @rbs typed: Array[String]
    # @rbs literal_exits: Set[String]
    # @rbs local_notes: LocalNotes::Rounds
    #: (Project | ScarpProject, Hash[String, Reassigned::Found], Array[String], Set[String], LocalNotes::Rounds) -> [Array[String], Set[[String, Integer]], Array[String]]
    def unfollowed_locals(project, reassigned, typed, literal_exits, local_notes)
      found = reassigned.select { |path, each| typed.include?(path) && !each.checks.empty? }
      none = {} #: Hash[[Integer, Integer], Reassigned::LocalWrite]
      by_path = {} #: Hash[String, Hash[[Integer, Integer], Reassigned::LocalWrite]]
      project.local_writes(found.keys).each { (by_path[_1.path] ||= {})[[_1.line, _1.column]] = _1 } unless found.empty?
      candidates = found.to_h { |path, each| [path, Reassigned.followed(each.checks, by_path.fetch(path, none), Set.new)] }.reject { _2.empty? }
      reported = {} #: Hash[String, Set[Integer]]
      project.diagnostics(candidates.keys).each { |diagnostic, _| (reported[diagnostic.path] ||= Set.new) << diagnostic.line } unless candidates.empty?
      read = project.locals_read
      kept = candidates.to_h do |path, checks|
        followed = Reassigned.followed(checks, by_path.fetch(path, none), reported.fetch(path, Set.new))
        # A note makes every write of its local print one type, so followed
        # would take the note away and the next round would ask for it again.
        notes = read[path]
        [path, followed.reject { |check| notes&.any? { |line, (name, _)| line.between?(check.line, check.last) && name == check.name.to_s } }.to_set]
      end
      places = {} #: Hash[String, Set[[Integer, Integer]]]
      project.local_writes(typed).each { (places[_1.path] ||= Set.new) << [_1.line, _1.column] if _1.loose }
      open = found.to_h { |path, each| [path, each.checks.reject { kept.fetch(path, Set.new).include?(_1) }] } #: Hash[String, Array[Reassigned::Check]]
      partly = places.to_h { |path, at| [path, Reassigned.loose(code_text(path), at).checks] } #: Hash[String, Array[Reassigned::Check]]
      told = local_notes.take(Workspace.noted_locals(open, partly, by_path), read)
      defs = [] #: Array[String]
      lines = Set.new #: Set[[String, Integer]]
      reassigned.each do |path, each|
        held = each.checks.reject { kept.fetch(path, Set.new).include?(_1) || told.include?([path, _1.line]) }
        defs.concat(held.map { "#{path}:#{_1.line}" }.uniq)
        held.each { |check| check.lines.each { lines << [path, _1] } }
        each.bodies.each { lines << [path, _1] }
      end
      # A local whose write the checker typed while a part of the value is
      # untyped carries the smaller type to every read (Reassigned.loose).
      checked = defs.to_set
      loose = [] #: Array[String]
      partly.each do |path, checks|
        held = checks.reject { told.include?([path, _1.line]) }
        # A proven terminal literal does not take its type from the loose
        # local. Keep every call and ivar hold, and every earlier hold.
        loosened = held.map { "#{path}:#{_1.line}" }.uniq.reject { literal_exits.include?(_1) }
        loose.concat(loosened)
        defs.concat(loosened)
        held.each { |check| check.lines.each { lines << [path, _1] } }
      end
      # A def whose every exit stands apart from the unsettled local keeps
      # the type the checker gave those exits (ClearExits).
      defs = defs.reject { |place| clear_exit?(place, reassigned, kept, places) }
      [defs.uniq, lines, (loose - checked.to_a).uniq & defs]
    end

    # The locals to declare untyped, by path and the first line of the def:
    # the ones with a write the checker does not follow, and the ones it only
    # gives a wrong type.
    # @rbs unfollowed: Hash[String, Array[Reassigned::Check]]
    # @rbs loose: Hash[String, Array[Reassigned::Check]]
    # @rbs writes: Hash[String, Hash[[Integer, Integer], Reassigned::LocalWrite]]
    #: (Hash[String, Array[Reassigned::Check]], Hash[String, Array[Reassigned::Check]], ?Hash[String, Hash[[Integer, Integer], Reassigned::LocalWrite]]) -> Hash[[String, Integer], LocalNotes::Wanted]
    def self.noted_locals(unfollowed, loose, writes = {})
      rows = [unfollowed, loose].flat_map { |found| found.flat_map { |path, checks| checks.map { [[path, _1.line], _1] } } } #: Array[[[String, Integer], Reassigned::Check]]
      rows.group_by(&:first).to_h do |place, each|
        late, other = each.map(&:last).partition(&:late)
        partly = other.to_set { _1.name.to_sym } #: Set[Symbol]
        types = late.filter_map { |check| (type = Reassigned.held(check, writes.fetch(place[0]) { {} })) && [check.name.to_sym, type] }.to_h #: Hash[Symbol, String]
        [place, LocalNotes::Wanted.new(unfollowed: late.to_set { _1.name.to_sym }, loose: partly, types: types.reject { |name, _| partly.include?(name) })]
      end
    end

    # The defs with a local whose type says self, read in a block that runs
    # on another self or written in a block, and the defs that copy a class
    # (CapturedSelf), each with why, and the lines of the calls and writes
    # in them.
    # @rbs project: Project | ScarpProject
    # @rbs capturing: Hash[String, CapturedSelf::Found]
    # @rbs calls: Array[Parameters::Call]
    #: (Project | ScarpProject, Hash[String, CapturedSelf::Found], Array[Parameters::Call]) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def captured_selves(project, capturing, calls)
      defs = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      return [defs, lines] if capturing.empty?

      types = {} #: Hash[String, Hash[[Integer, Integer], String]]
      project.local_writes(capturing.keys).each { (types[_1.path] ||= {})[[_1.line, _1.column]] = _1.type }
      copied = calls.select { CapturedSelf::COPIES.include?(_1.name) }.group_by { [_1.path, _1.line] }.transform_values { |rows| rows.map(&:receiver_type) }
      capturing.each do |path, found|
        known = types.fetch(path) { {} } #: Hash[[Integer, Integer], String]
        found.captures.select { CapturedSelf.held?(_1, known) }.each do |capture|
          defs[[path, capture.line]] = "a block that may run on another self reads or writes a local that may hold this object, and the checker takes one self for the other"
          capture.lines.each { lines << [path, _1] }
        end
        found.copies.select { CapturedSelf.class?(_1, copied.fetch([path, _1.at], [])) }.each do |copy|
          defs[[path, copy.line]] = "it copies a class, and the checker takes the copy for the class"
          copy.lines.each { lines << [path, _1] }
        end
      end
      [defs, lines]
    end

    # The methods whose signature gives their block another self, as a
    # declaration of the app's, sigfactory's, or a library's says it.
    # @rbs project: Project | ScarpProject
    # @rbs writer: Signatures::Writer
    #: (Project | ScarpProject, Signatures::Writer) -> Array[String]
    def signature_texts(project, writer) = [*own_signatures, *writer.files.values, *library_signatures(project).map(&:last)]

    # The methods, as the checkers name them, whose block a signature says
    # something of: one that a person wrote, or one sigfactory writes from a
    # contract. The skeleton of a library's method says only that it takes a
    # block, and not on which object it runs.
    # @rbs writer: Signatures::Writer
    # @rbs declared: Declarations
    #: (Signatures::Writer, Declarations) -> Set[String]
    def typed_blocks(writer, declared)
      found = Set.new #: Set[String]
      marks = { instance: "#", singleton: "." }.freeze #: Hash[Symbol, String]
      declared.entries.each do |name, entry|
        entry[:members].each { |kind, member| found << "::#{name}#{marks.fetch(kind)}#{member}" if marks.key?(kind) }
      end
      written = Declarations.new
      writer.files.each { |path, text| written.add(Declarations.kept(path, text)) if text.match?(/\{ \(/) }
      written.entries.each do |name, entry|
        entry[:members].each { |kind, member| found << "::#{name}#{member}" if kind == :typed_block }
      end
      found
    end

    # The texts of the app's own signature files.
    #: () -> Array[String]
    def own_signatures = Declarations.app_files(@root).map { code_text(_1) }

    # Each file of the library signatures that sigfactory's own are read with,
    # with its text.
    # @rbs project: Project | ScarpProject
    #: (Project | ScarpProject) -> Array[[Pathname, String]]
    def library_signatures(project) = Declarations.library_files(project.libraries(File.join(SIGNATURES, "x.rbs")))

    # Whether every exit of the def at place leaves unread each local this
    # cause would otherwise refuse the def for.
    # @rbs place: String
    # @rbs reassigned: Hash[String, Reassigned::Found]
    # @rbs kept: Hash[String, Set[Reassigned::Check]]
    # @rbs places: Hash[String, Set[[Integer, Integer]]]
    #: (String, Hash[String, Reassigned::Found], Hash[String, Set[Reassigned::Check]], Hash[String, Set[[Integer, Integer]]]) -> bool
    def clear_exit?(place, reassigned, kept, places)
      path, line_text = place.split(":", 2)
      return false unless path && line_text

      line = line_text.to_i
      text = code_text(path)
      names = reassigned.fetch(path) { Reassigned.scan(text) }.checks.reject { kept.fetch(path, Set.new).include?(_1) }.select { _1.line == line }.map { _1.name.to_sym }
      return false if names.include?(Reassigned::ANY)

      loose = places.fetch(path, Set.new)
      unless loose.empty?
        found = Reassigned.loose(text, loose)
        if found.defs.include?(line)
          names.concat(loose_names(text, line, loose))
        end
      end
      ClearExits.clear?(text, line, names.uniq)
    end

    # The loose locals a def at line writes, by the places the checker
    # marked loose.
    # @rbs text: String
    # @rbs line: Integer
    # @rbs places: Set[[Integer, Integer]]
    #: (String, Integer, Set[[Integer, Integer]]) -> Array[Symbol]
    def loose_names(text, line, places)
      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[Symbol]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode) && node.location.start_line == line && node.body

        inner = [node.body] #: Array[Prism::Node]
        while (each = inner.pop)
          next if Reassigned::SCOPES.any? { each.is_a?(_1) }

          case each
          when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode,
               Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
            found << each.name if places.include?([each.location.start_line, each.location.start_character_column])
          end
          inner.concat(each.compact_child_nodes)
        end
      end
      found
    end

    # What the type of a super leaves out (SuperReads). The checker adds a
    # nil at `super&.name` where super gives one never, and every caller
    # would be told of it: such a def of an association or of a column that
    # reads no nil stays untyped. A def that only hands super on is marked as
    # a reader that changes nothing, as the generated one is, so a test of
    # the value holds at the next read.
    # @rbs methods: Array[Results::Decision]
    # @rbs results: Array[Results::Result]
    # @rbs supers: Hash[[String, Integer, String], SuperReads::Found]
    # @rbs facts: Facts
    #: (Array[Results::Decision], Array[Results::Result], Hash[[String, Integer, String], SuperReads::Found], Facts) -> Array[Results::Decision]
    def with_supers(methods, results, supers, facts)
      read = {} #: Hash[[String, String], Array[SuperReads::Found?]]
      results.each { |row| (read[[row.owner.to_s, row.name]] ||= []) << supers.fetch([row.path, row.line, row.name], nil) unless row.singleton }
      methods.map do |row|
        next row unless row.type && !row.singleton

        reads = read.fetch([row.owner, row.name], [])
        found = reads.first
        next row unless found && reads.one?
        model = facts.model(row.owner.delete_prefix("::"))
        next row unless model&.supers&.key?(row.name)

        attribute = model.attributes.find { _1.name == row.name }
        if found.guarded && !(attribute && Signatures.reads_nil?(attribute))
          next row.with(type: nil, reason: "it calls super with `&.`, and the checker adds a nil there that super may never give, so sigfactory leaves its result untyped", pure: false)
        end
        # Another def of the name may answer on a model of the same table.
        shared = methods.any? { |other| other.name == row.name && !other.singleton && other.owner != row.owner && facts.model(other.owner.delete_prefix("::"))&.table == model.table }
        found.steady && !shared ? row.with(pure: true) : row
      end
    end

    # What the places are that render a template, for each that reads one of
    # the variables in the view's class, nil for a template that another place
    # may render, or whose view a helper may write the variable on.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs decided: Array[Results::Variable] -- the variables, as the signatures have them
    #: (Hash[String, String], Facts, Array[Results::Variable]) -> ^(String, String) -> Hash[String, Array[ViewVariables::Page]?]
    def pages(texts, facts, decided)
      views = @page_views ||= view_variables(texts, facts)
      views&.decided(decided)
      # An action by another name renders the page of that name.
      return ->(_, _) { {} } if views.nil? || renames_action(texts.keys)

      others = other_texts(texts.keys).reject { |path, _| path.start_with?("test/", "spec/", "features/") }
      run = texts.reject { |path, _| path.start_with?("test/", "spec/", "features/") }.merge(others)
      dispatches = run.each_value.any? { ViewVariables.dispatches?(_1) }
      # The facts have the templates, each as the Ruby it compiles to.
      templates = facts.templates.to_set(&:path)
      away = others.reject { |path, _| templates.include?(path) || path.start_with?("app/views/") }
      ->(view, name) { views.pages(view, name, dispatches:, away:) }
    end

    # The variables of the view classes: what the controllers that render
    # a template wrote before each render. A controller hands its
    # variables to its view through view_assigns, and the view sets them
    # on itself through assign, so they stand only where the shipped
    # contract that reads those bodies stands in the app, nil elsewhere.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs ahead: WrittenFirst?
    #: (Hash[String, String], Facts, ?WrittenFirst?) -> ViewVariables::Decision?
    def view_variables(texts, facts, ahead = nil)
      return if facts.templates.none?(&:code) || Contracts.unrendered(@contracts, facts.bodies, Templates::RENDER)

      ViewVariables::Decision.new(texts, facts, Templates.viewed(facts, @contracts), replaced: replaced_halts(texts, facts), ahead:)
    end

    # The decisions RESULTS holds for the project's code as it is now, nil
    # when it holds none for it.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> Results::Decisions?
    def kept_decisions(project, facts)
      # Computing the key reads the whole project, even for a one-line preview.
      return unless File.file?(File.join(@root, RESULTS))

      decisions(decisions_key(project, facts))
    end

    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> String
    def decisions_key(project, facts) = results_key(facts, project.checked_files.select { Project.ruby?(_1) } + project.dependency_signatures)

    # The decisions RESULTS holds for the key, nil when it holds none or
    # holds them for other inputs.
    # @rbs key: String
    #: (String) -> Results::Decisions?
    def decisions(key)
      path = File.join(@root, RESULTS)
      return nil unless File.file?(path)

      found = JSON.parse(File.read(path, encoding: "UTF-8"))
      return nil unless found.is_a?(Hash) && found["key"] == key

      @hypotheses = found.fetch("hypotheses", []).map(&:to_s)
      Results::Decisions.new(
        methods: found.fetch("methods").map do
          Results::Decision.new(owner: _1.fetch("owner"), name: _1.fetch("name"), singleton: _1.fetch("singleton"), type: _1["type"], reason: _1["reason"], pure: _1["pure"] == true, steady: _1["steady"] == true, takes: _1["takes"])
        end,
        variables: found.fetch("variables").map { Results::Variable.new(owner: _1.fetch("owner"), name: _1.fetch("name"), type: _1["type"], reason: _1["reason"]) },
        parameters: found.fetch("parameters").map do
          Parameters::Decision.new(owner: _1.fetch("owner"), method: _1.fetch("method"), parameter: _1.fetch("parameter"), type: _1["type"], reason: _1["reason"])
        end,
        interfaces: found.fetch("interfaces", []).map do
          Interfaces::Decision.new(owner: _1.fetch("owner"), method: _1.fetch("method"), parameter: _1.fetch("parameter"), asks: _1.fetch("asks"), passes: _1.fetch("passes"),
                                   body: _1.fetch("body"), given: _1.fetch("given").map { |each| Interfaces::Given.new(flag: each.fetch("flag"), truth: each.fetch("truth"), omitted: each.fetch("omitted"), asks: each.fetch("asks"), passes: each.fetch("passes")) }, block: _1.fetch("block"), kept: _1["kept"] == true, path: _1.fetch("path"), line: _1.fetch("line"), reason: _1["reason"])
        end,
        blocks: found.fetch("blocks", []).map { Results::Block.new(owner: _1.fetch("owner"), name: _1.fetch("name"), singleton: _1.fetch("singleton"), types: _1.fetch("types")) },
        answers: found.fetch("answers", []).map { ArgumentAnswers::Row.new(owner: _1.fetch("owner"), name: _1.fetch("name"), singleton: _1.fetch("singleton"), parameter: _1.fetch("parameter"), chain: _1.fetch("chain")) },
        library: found.fetch("library", []).map { Results::Decision.new(owner: _1.fetch("owner"), name: _1.fetch("name"), singleton: _1.fetch("singleton"), type: _1.fetch("type"), reason: nil, pure: false, steady: false, takes: nil) },
        read: found.fetch("read", []).map { |owner, name, singleton| [owner, name, singleton] },
        untyped_answers: (answers = found.fetch("untyped_answers", nil)).nil? ? {} : (answers.is_a?(Hash) ? answers : raise(TypeError)).to_h { |name, type| [name.is_a?(String) ? name : raise(TypeError), type.is_a?(String) ? type : raise(TypeError)] }
      )
    rescue JSON::ParserError, KeyError, NoMethodError, TypeError
      nil
    end

    # The research switches, each off unless set, that change what the
    # rounds decide. test/workspace_switches_test.rb holds every
    # `ENV["SIGFACTORY_..."]` of lib to this list, so a new switch cannot
    # leave a kept decision of the other setting in place.
    # The name a type that stands on the static hypothesis carries, in the
    # signatures (`%a{hypothesis: H_static}`) and in the kept decisions.
    STATIC_HYPOTHESIS = "H_static" #: String

    # For each def whose body ends with `@x ||= value`, by "path:line" and
    # its name, the variable and the type the checker gave the value written
    # there, or untyped where it reported no such write. A write is known by
    # its line, so every write of the variable on that line counts.
    # @rbs found: Array[[String, MemoEnds::Found]]
    # @rbs assignments: Array[Results::Assignment]
    #: (Array[[String, MemoEnds::Found]], Array[Results::Assignment]) -> Hash[[String, String], [String, String]]
    def self.memos(found, assignments)
      return {} if found.empty?
    
      written = assignments.group_by { [_1.path, _1.line, _1.name] }.transform_values { |rows| rows.map { _1.type || "untyped" } }
      found.to_h do |path, memo|
        types = written.fetch([path, memo.write, memo.name], ["untyped"])
        [["#{path}:#{memo.line}", memo.method], [memo.name, types.include?("untyped") ? "untyped" : Results.union(types)]]
      end
    end

    KEYED_SWITCHES = %w[
      SIGFACTORY_FOREIGN_IVARS
      SIGFACTORY_IVAR_MEMO SIGFACTORY_LEDGER
      SIGFACTORY_STATIC_HYPOTHESIS
      SIGFACTORY_SPELLED_CALLERS
      SIGFACTORY_SCARP_FLAGS
    ].freeze #: Array[String]

    # The switches whose value names a file the rounds read.
    FILE_SWITCHES = %w[SIGFACTORY_FOREIGN_IVARS].freeze #: Array[String]

    # The key of the decisions: what the signatures are written from, the
    # app's own signature files, the Steepfile and the collection's lock,
    # which say what the library signatures declare, every checked file,
    # and sigfactory's own code.
    # The memoized helpers of the checked spec files (Outline.lets), each
    # with its path, where tests are checked: what the method of each
    # returns is what its block gives, where a shipped contract that
    # forwards let stands in the app (rspec-core's bodies are read in the
    # child that requires the test helper), and the reason it stays untyped
    # where not.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Array[[String, String, String, Integer, String?]]
    def memoized(texts, facts)
      return [] unless facts.reads_tests?

      found = texts.sort.flat_map do |path, text|
        Outline.lets(text, path: path, hooks: HOOKS).map { |owner, name, line, refused| [path, owner, name, line, refused] } #: Array[[String, String, String, Integer, String?]]
      end
      return found if found.empty?

      why = Contracts.unforwarded(@contracts, (facts.test_libraries || []).flat_map(&:group_bodies), Specs::LET)
      # A module prepended to every group answers ahead of each group's
      # own lets, wherever the configuration is written.
      prepending = texts.keys.sort.find { Outline.prepends_to_groups?(texts.fetch(_1)) }
      why ||= "#{prepending} may prepend a module to every group" if prepending
      # A file of the tests that adds lets where the text does not settle
      # which group they reach may reach any group.
      why ||= texts.keys.sort.lazy.select { _1.start_with?("spec/", "test/") }
                   .filter_map { Outline.adds_lets(texts.fetch(_1), path: _1) }.first
      lines = found.map { [_1[0], _1[3]] }.tally
      found.map do |path, owner, name, line, refused|
        # Two calls on one line share the place a reason is keyed by.
        refused ||= "another memoized helper is called on line #{line} too" if lines.fetch([path, line]) > 1
        [path, owner, name, line, why || refused] #: [String, String, String, Integer, String?]
      end
    end

    # The checker's value of each memoized helper's block as a result of
    # the method the helper defines, and the reasons, keyed by path and
    # line, of the ones that stay untyped.
    # @rbs project: Project | ScarpProject
    # @rbs lets: Array[[String, String, String, Integer, String?]]
    #: (Project | ScarpProject, Array[[String, String, String, Integer, String?]]) -> [Array[Results::Result], Hash[[String, Integer], String]]
    def let_results(project, lets)
      wanted = lets.reject { _1[4] }.map(&:first).uniq
      none = {} #: Hash[[String, Integer], Array[Results::Result]]
      blocks = wanted.empty? ? none : project.block_results(wanted, Outline::MEMOIZED).group_by { [_1.path, _1.line] }
      refused = {} #: Hash[[String, Integer], String]
      nothing = [] #: Array[String]
      rows = lets.map do |path, owner, name, line, why|
        found = blocks.fetch([path, line], [])
        why ||= "the checker read no block of it at line #{line}" unless found.one?
        refused[[path, line]] = "#{why}, so sigfactory leaves its result untyped" if why
        row = found.first
        if row && !why
          row.with(owner: owner, name: name)
        else
          Results::Result.new(path: path, line: line, owner: owner, name: name, singleton: false, body: "untyped", body_text: nil, returns: nothing, input: nil, built: false)
        end
      end
      [rows, refused]
    end

    # The member a contract types whose standing lets the call shapes of
    # CallShapes give their type: permit's result is what both shapes end in.
    SHAPED_MEMBER = ["ActionController::Parameters", "permit"].freeze #: [String, String]
    # The member of the attachment names contract: the reader whose keys
    # are the app's attachment names.
    ATTACHMENT_MEMBER = ["ActiveRecord::Base", "attachment_reflections"].freeze #: [String, String]

    # The names of the classes and modules of the facts that no model is,
    # inherits from, or mixes in, by inclusion, prepending, or extension:
    # an instance variable of their own objects is no record's.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def unrecorded(facts)
      by_name = facts.namespaces.to_h { [_1.name.delete_prefix("::"), _1] }
      reached = Set.new #: Set[String]
      # A module the app mixes into a library class may reach Active
      # Record's own classes, so it counts as a model's.
      queue = [*facts.models.map(&:name), *(facts.patches || []).flat_map { [*_1.includes, *_1.prepends, *_1.extends] }].map { _1.delete_prefix("::") }
      until queue.empty?
        name = queue.shift or break
        next unless reached.add?(name)

        namespace = by_name[name] or next
        queue.concat([*namespace.includes, *namespace.prepends, *namespace.extends, namespace.superclass].compact.map { _1.delete_prefix("::") })
      end
      by_name.keys.to_set - reached
    end

    # The names of the attachments the booted app declares, where a shipped
    # contract that types attachment_reflections with them stands in the app;
    # none otherwise.
    # @rbs facts: Facts
    #: (Facts) -> Array[String]
    def attachment_names(facts)
      typing = @contracts.select { |contract| contract.typed.any? { [_1.owner, _1.name] == ATTACHMENT_MEMBER } }
      return [] unless Contracts.standing(typing, facts.bodies).any?(&:stands?)

      value = (facts.expansions || {}).fetch("attachment_names", []).first
      value ? value.fetch("names").scan(/"([a-z_]\w*)"/).flatten : []
    end
    SHAPED_TYPE = "::ActionController::Parameters"

    # The defs of the checked files whose one exit is a call shape, keyed by
    # path and line, where the shipped contracts that type permit, and each
    # call after the shape, stand in the app, and no code gives one of them
    # another body after the boot (written, as written_variables keys it).
    # A shape says Parameters since no other value of a request answers
    # permit, so it is none where an object of the app may (answers_permit?).
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs every_text: Hash[String, String]
    # @rbs written: Hash[String, String]
    #: (Hash[String, String], Facts, Hash[String, String], Hash[String, String]) -> Hash[[String, Integer], CallShapes::Found]
    def call_shapes(texts, facts, every_text, written)
      owner, permit = SHAPED_MEMBER
      stands = Hash.new do |known, name|
        typing = @contracts.select { |contract| contract.typed.any? { _1.owner == owner && _1.name == name } }
        known[name] = !written.key?("#{owner}##{name}") && Contracts.standing(typing, facts.bodies).any?(&:stands?)
      end #: Hash[String, bool]
      return {} unless stands[permit]

      found = {} #: Hash[[String, Integer], CallShapes::Found]
      texts.each do |path, text|
        next unless Project.ruby?(path)

        CallShapes.scan(text).each { |each| found[[path, each.line]] = each if each.through.all? { stands[_1] } }
      end
      found.empty? || answers_permit?(every_text) ? {} : found
    end

    # What each line of the checked files hands on from the parameters of a
    # request (RequestValues), why a value there may be of another class, and
    # the conversions of such a value that give what Ruby's own give
    # (RequestConversions); none where the contract on what a request holds
    # does not stand in the app, or the booted app reads a request another way.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs every_text: Hash[String, String]
    # @rbs written: Hash[String, String]
    #: (Hash[String, String], Facts, Hash[String, String], Hash[String, String]) -> [Hash[String, Hash[[Integer, String], RequestValues::Handed]], Hash[String, String], Set[[Symbol, String]]]
    def request_values(texts, facts, every_text, written)
      none = {} #: Hash[String, Hash[[Integer, String], RequestValues::Handed]]
      shut = {} #: Hash[String, String]
      bare = Set.new #: Set[[Symbol, String]]
      return [none, shut, bare] if plain? || Contracts.unforwarded(@contracts, facts.bodies, RequestValues::METHOD) || facts.other_holders.include?("::#{RequestValues::METHOD}")
      return [none, shut, bare] if written.key?(RequestValues::METHOD) || facts.odd_defaults.nil? || facts.library_writes.nil?

      library = RequestWrites.beside(facts.library_writes, every_text)
      return [none, shut, bare] if library.key?(RequestWrites::ANY)

      ruby = texts.select { |path, _| Project.ruby?(path) }
      handed = ruby.transform_values { RequestValues.of(_1) }.reject { |_, rows| rows.empty? }
      conversions = Set.new #: Set[[Symbol, String]]
      ruby.each_value { |text| RequestConversions.of(text).each { conversions << [_1.name, _1.key] } }
      return [none, shut, bare] if handed.empty? && conversions.empty?

      pages = every_text.merge(page_code(texts.keys, facts))
      return [none, shut, bare] if RequestValues.opened(pages)

      keys = handed.each_value.flat_map { |rows| rows.each_value.flat_map(&:values) }.to_set(&:key) | conversions.map { |_, key| key }
      listed = facts.models.any? { _1.primary_key.is_a?(Array) }
      odd = keys.intersection(facts.odd_defaults).to_h { [_1, "a default of a route"] }
      closed = RequestWrites.closed(keys) { |some| RequestWrites.places(pages, some, listed: listed) }
      closed = library.slice(*keys.to_a).merge(odd, RequestValues.routed(every_text, keys), closed)
      own = RequestConversions::GIVES.keys.reject { |name| facts.other_holders.any? { _1.end_with?("##{name}") } || RequestConversions.asked(name).any? { |called, kinds| answered?(pages, facts, called, kinds, false) } }
      conversions.select! { |name, key| own.include?(name) && !closed.key?(key) }
      [handed, closed, conversions]
    end

    # The calls with the type of what they hand on from the parameters of a
    # request, where the checker read `params` there as Parameters.
    # @rbs reached: Array[Parameters::Call]
    # @rbs found: Array[Parameters::Call]
    # @rbs requested: Hash[String, Hash[[Integer, String], RequestValues::Handed]]
    # @rbs closed: Hash[String, String]
    #: (Array[Parameters::Call], Array[Parameters::Call], Hash[String, Hash[[Integer, String], RequestValues::Handed]], Hash[String, String]) -> Array[Parameters::Call]
    def requesting(reached, found, requested, closed)
      read = found.select { _1.name == "[]" && shaped_receiver?(_1.receiver_type) }.to_set { [_1.path, _1.line] }
      reached.map do |call|
        row = requested.fetch(call.path, nil)&.fetch([call.line, call.name], nil)
        row ? RequestValues.typed(call, row) { |value| !closed.key?(value.key) && read.include?([call.path, value.line]) } : call
      end
    end

    # The decisions without the type of a request's value for each of the
    # parameters named.
    # @rbs decisions: Results::Decisions
    # @rbs refused: Set[[String, String, String]]
    #: (Results::Decisions, Set[[String, String, String]]) -> Results::Decisions
    def without_requests(decisions, refused)
      decisions.with(parameters: decisions.parameters.map do |row|
        RequestValues.holds?(row.type) && refused.include?([row.owner, row.method, row.parameter]) ? row.with(type: nil, reason: RequestValues::REFUSED) : row
      end)
    end

    # The decisions without the type of a request's value for the parameters
    # of each method whose body the checker then refuses: a body may take it
    # that a String is all that comes, and what it does for another value is
    # what the parameter has always been, untyped.
    # @rbs decisions: Results::Decisions
    # @rbs texts: Hash[String, String]
    # @rbs &check: (Results::Decisions) -> Array[Diagnostic]
    #: (Results::Decisions, Hash[String, String]) { (Results::Decisions) -> Array[Diagnostic] } -> Results::Decisions
    def fitting_requests(decisions, texts, &check)
      left = decisions.parameters.select { RequestValues.holds?(_1.type) }
      return decisions if left.empty?

      without = lambda do |some|
        named = some.to_set { [_1.owner, _1.method, _1.parameter] } #: Set[[String, String, String]]
        without_requests(decisions, named)
      end #: ^(Array[Parameters::Decision]) -> Results::Decisions
      place = ->(line) { [line.path, line.line, line.column, line.id] } #: ^(Diagnostic) -> [String, Integer, Integer, String]
      known = check.call(without.call(left)).to_set(&place)
      scopes = Hash.new { |all, path| all[path] = NewLines.scopes(texts.fetch(path, "")) } #: Hash[String, Array[NewLines::Scope]]
      lost = [] #: Array[Parameters::Decision]
      until left.empty?
        more = check.call(without.call(lost)).reject { NewLines::UNREACHED.include?(_1.id) || known.include?(place.call(_1)) }
        break if more.empty?

        blamed = more.flat_map do |line|
          inside = scopes[line.path].select { _1.lines.cover?(line.line) }.min_by { _1.lines.count }&.name
          own = left.select { _1.method.delete_prefix("self.") == inside }
          own.empty? ? left : own
        end
        lost |= blamed
        left -= blamed
      end
      without.call(lost)
    end

    # Whether an object of the app may answer permit: a text defines it on
    # whatever object, spells it as a name, which `scope :permit` and other
    # makers of methods take, or has a method_missing. One that
    # delegate_missing_to makes hands the name to an object that needs one of
    # these to answer it.
    # @rbs every_text: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def answers_permit?(every_text)
      permit = SHAPED_MEMBER.last
      naming = every_text.select { |_, text| text.include?(permit) || text.include?("method_missing") }
      return true if naming.each_value.any? { |text| text.include?(permit) && Outline.literals([Trees.of(text).value]).include?(permit) }

      definitions = Redefined.definitions(naming)
      definitions.any? { _1.names&.include?("method_missing") && !_1.label.start_with?("delegate_missing_to") } ||
        !ClosedWorld.defined_names(definitions, naming, [permit]).empty?
    end

    # A body the checker left untyped takes the shape's type where every
    # call the checker saw at the shape's start has a Parameters receiver.
    # @rbs results: Array[Results::Result]
    # @rbs shapes: Hash[[String, Integer], CallShapes::Found]
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Results::Result], Hash[[String, Integer], CallShapes::Found], Array[Parameters::Call]) -> Array[Results::Result]
    def shaped(results, shapes, calls)
      starts = calls.group_by { [_1.path, _1.line, _1.name] }
      results.map do |result|
        found = shapes.fetch([result.path, result.line], nil)
        next result unless found && result.body == "untyped" && result.returns.empty?

        seen = starts.fetch([result.path, found.call, found.name], [])
        next result unless !seen.empty? && seen.all? { shaped_receiver?(_1.receiver_type) }

        result.with(body: SHAPED_TYPE, input: nil)
      end
    end

    # The class of a controller's params that the route parameters contract
    # gives is a subclass of Parameters that Signatures writes in RBS alone,
    # with only [] of its own; at run time params is a Parameters, so a
    # shape that starts on it gives what the shape gives on Parameters.
    ROUTE_PARAMETERS = "::Sigfactory::RouteParameters::"

    # @rbs type: String?
    #: (String?) -> bool
    def shaped_receiver?(type)
      return false unless type

      type == SHAPED_TYPE || (type.start_with?(ROUTE_PARAMETERS) && type.delete_prefix(ROUTE_PARAMETERS).match?(/\A\w+\z/))
    end

    # @rbs facts: Facts
    # @rbs checked: Array[String]
    #: (Facts, Array[String]) -> String
    def results_key(facts, checked)
      digest = Digest::SHA256.new
      # Every research switch the rounds read changes what they decide, so
      # each one keys the decisions with its value, and a file a switch
      # names with what the file holds.
      KEYED_SWITCHES.each do |name|
        value = ENV[name]
        next if value.nil? || value.empty?

        digest << name << "=" << value << "\0"
        digest << File.read(value, mode: "rb") << "\0" if FILE_SWITCHES.include?(name) && File.file?(value)
      end
      digest << JSON.generate(facts.to_h) << "\0"
      # The contracts of the run, which are data beside the Ruby files: one
      # that no longer stands takes its type back from every decision that
      # read it. An app that withdraws one says so in its configuration,
      # an input of the facts.
      digest << Contracts.dump(@contracts) << "\0"
      # The files the check leaves out, which can write what a contract's
      # reader reads (written_variables) and call what the app's code does
      # (Assigned).
      left_out(checked).each { |path, text| digest << path << "\0" << text << "\0" }
      own = Dir.glob("**/*.rb", base: File.dirname(__FILE__)).sort.map { File.join(File.dirname(__FILE__), _1) }
      files = [*Declarations.app_files(@root), Init::STEEPFILE, "rbs_collection.lock.yaml", RSPEC_OPTIONS, *checked].uniq
      files.each { |path| digest << path << "\0" << (File.file?(File.join(@root, path)) ? File.read(File.join(@root, path), mode: "rb") : "") << "\0" }
      own.each { |path| digest << File.read(path, mode: "rb") << "\0" }
      # What the app's own files name of the generated interfaces.
      digest << JSON.generate(Declarations.held_interfaces(@root).sort) << "\0"
      digest.hexdigest
    end

    # Takes away RESULTS, for an app that turned types from bodies off.
    #: () -> void
    def forget_decisions
      path = File.join(@root, RESULTS)
      File.delete(path) if File.file?(path)
    end

    # The file of the route parameters as the last write left it, for the notes
    # that name what it declares.
    #: () -> String?
    def route_parameters_text
      path = File.join(@root, SIGNATURES, Signatures::ROUTE_PARAMETERS_PATH)
      File.read(path) if File.file?(path)
    end

    private

    # What apart_calls gives, under the premises that it sets.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs writer: Signatures::Writer
    # @rbs pages: Array[Templates::Read]
    #: (Hash[String, String], Facts, Signatures::Writer, Array[Templates::Read]) -> Hash[String, untyped]
    def apart_rows(texts, facts, writer, pages)
      others = other_texts(texts.keys)
      # The checker alone runs the Steepfile, and a tool may put the one of the
      # folder in its place. A file that never runs beside the app's code
      # (ToolFiles) counts as read, since the tool asks for every Ruby file.
      files = ([*texts.keys, *others.keys, *tool_files].uniq - ["Steepfile"]).sort.select { File.file?(File.join(@root, _1)) }
      read = files.to_h { [_1, Digest::SHA256.file(File.join(@root, _1)).hexdigest] }
      controller = ->(name) { writer.held_with?(name.delete_prefix("::"), "ActionController::Metal") }
      # A view may hold a module of its controller's too.
      viewed = facts.views.flat_map { |view| view.helpers.map { |name| "::#{name.delete_prefix("::")}" } }
      owners = facts.namespaces.select { |space| space.defined_methods.any? { !_1.singleton } }.map { "::#{_1.name.delete_prefix("::")}" }.select(&controller) - viewed
      return { "read" => read, "rows" => [] } if owners.empty?

      code, words = others.except(*facts.templates.map(&:path)).partition { |path, text| !path.end_with?(".erb", ".haml", ".slim", ".yml", ".yaml") && Trees.parse(text).success? }.map(&:to_h) #: [Hash[String, String], Hash[String, String]]
      ruby = texts.merge(code)
      compiled = facts.templates.filter_map { |page| (text = page.code) && [page.path, text] }.to_h
      unread = others.slice(*facts.templates.map(&:path)).except(*compiled.keys)
      return { "read" => read, "rows" => [] } if ApartCalls.loading(ruby.merge(compiled), words.merge(unread))

      reach = void_reader(texts, writer, facts, {}).reach
      held = ApartCalls.held(owners, reach.leaks, meeting(writer))
      names = facts.namespaces.select { held.include?("::#{_1.name.delete_prefix("::")}") }.flat_map { |space| space.defined_methods.reject(&:singleton).map(&:name) }.to_set
      calls = Hash.new { |hash, key| hash[key] = {} } #: Hash[String, Hash[String, Array[[Integer, Integer]]]]
      ruby.each do |path, text|
        # A text with other names in it (by_own_names) has other columns.
        next unless File.read(File.join(@root, path), encoding: "UTF-8") == text

        ApartCalls.in_text(text, names) { reach.apart?(path, _1) }.each { |name, places| calls[name][path] = places }
      end
      pages.each do |page|
        text = compiled[page.path] or next
        front = page.text.index(text) or next
        ApartCalls.in_text(text, names) { reach.apart?(page.path, _1) }.each do |name, places|
          calls[name][page.checked] = places.map { |line, column| [line, line == 1 ? column + front : column] }
        end
      end
      { "read" => read, "rows" => held.empty? || calls.empty? ? [] : [{ "owners" => held.sort, "assumes" => [ControllerReach::PREMISE, (ClosedWorld::OUTSIDE if @outside_code), (GivenNames::PREMISE if @library_names)].compact.join("; "), "calls" => calls.sort.to_h }] }
    end

    # @rbs key: String
    # @rbs decisions: Results::Decisions
    #: (String, Results::Decisions) -> void
    def write_decisions(key, decisions)
      path = File.join(@root, RESULTS)
      FileUtils.mkdir_p(File.dirname(path))
      names = Interfaces.names(decisions.interfaces, Declarations.held_interfaces(@root))
      needed = decisions.interfaces.select { Interfaces.at_every_call?(_1) }.filter_map { |each| (type = Interfaces.type(each, names)) && [[each.owner, each.method, each.parameter], type] }.to_h #: Hash[[String, String, String], String?]
      free = decisions.interfaces.select { Interfaces.any?(_1) }.to_set { [_1.owner, _1.method, _1.parameter] } #: Set[[String, String, String]]
      # What is written for a parameter that takes any value.
      takes = ->(each) { (type = Interfaces.top?(each) && Interfaces.type(each, names)) ? { takes: type } : {} } #: ^(Interfaces::Decision) -> Hash[Symbol, String]
      wide = decisions.interfaces.to_h { |each| [[each.owner, each.method, each.parameter], takes.call(each)] } #: Hash[[String, String, String], Hash[Symbol, String]]
      handed = decisions.interfaces.select { Interfaces.handed_on?(_1) }.to_set { [_1.owner, _1.method, _1.parameter] } #: Set[[String, String, String]]
      kept = decisions.interfaces.select(&:kept).to_set { [_1.owner, _1.method, _1.parameter] } #: Set[[String, String, String]]
      # A row that the calls gave no type keeps its reason beside the
      # interface, or beside the mark that it takes any value: no call
      # decided it.
      parameters = decisions.parameters.map do |each|
        spot = [each.owner, each.method, each.parameter] #: [String, String, String]
        type = needed[spot]
        if type then each.to_h.merge(interface: type, **(handed.include?(spot) ? { handed_on: true } : {}), **(kept.include?(spot) ? { kept: true } : {}))
        elsif each.type.nil? && free.include?(spot) then each.to_h.merge(any: true, **wide.fetch(spot))
        else each.to_h
        end
      end
      written = { key: key, methods: decisions.methods.map { |decision| decision.to_h.reject { |field, value| (value == false && %i[pure steady].include?(field)) || (field == :takes && value.nil?) } }, variables: decisions.variables.map(&:to_h),
                  parameters: parameters, hypotheses: @hypotheses } #: Hash[Symbol, untyped]
      written[:blocks] = decisions.blocks.map(&:to_h) unless decisions.blocks.empty?
      written[:answers] = decisions.answers.map(&:to_h) unless decisions.answers.empty?
      written[:library] = decisions.library.map { _1.to_h.slice(:owner, :name, :singleton, :type) } unless decisions.library.empty?
      written[:read] = decisions.read unless decisions.read.empty?
      written[:untyped_answers] = decisions.untyped_answers unless decisions.untyped_answers.empty?
      written[:interfaces] = decisions.interfaces.map { |each| (each.kept ? each.to_h : each.to_h.except(:kept)).merge(given: each.given.map(&:to_h), **(Interfaces.any?(each) ? { any: true } : {}), **takes.call(each)) } unless decisions.interfaces.empty?
      text = JSON.pretty_generate(written)
      File.write(path, "#{text}\n")
    end

    # The ledger of the settled decisions, from what the last round saw.
    # The hypotheses of a library's method are the shipped contract that
    # types it and the sentences that contract assumes, as `sigfactory
    # assumed` prints them and `Sigfactory.does_not_hold` withdraws them.
    # The switch is keyed, so a kept result is read back only where a run
    # with it on wrote the ledger beside it.
    # @rbs decisions: Results::Decisions
    # @rbs seen: [Array[Results::Result], Array[Parameters::Call], Array[Results::Assignment], Array[Parameters::Call]]
    # @rbs texts: Hash[String, String]
    # @rbs readers: Hash[[String, String], String]
    # @rbs delegations: Array[Results::Delegation]
    # @rbs aliases: Hash[[String, String, bool], String]
    # @rbs methods: Array[Results::Method]
    # @rbs hypotheses: Hash[String, Array[String]]
    #: (Results::Decisions, [Array[Results::Result], Array[Parameters::Call], Array[Results::Assignment], Array[Parameters::Call]], Hash[String, String], Hash[[String, String], String], Array[Results::Delegation], Hash[[String, String, bool], String], Array[Results::Method], Hash[String, Array[String]]) -> void
    def write_ledger(decisions, seen, texts, readers, delegations, aliases, methods, hypotheses)
      results, calls, assignments = seen
      rows = Ledger.rows(decisions:, results:, calls:, assignments:, texts:, readers:, delegations:, aliases:, asked: methods, hypotheses:)
      File.write(File.join(@root, LEDGER), Ledger.tsv(rows))
      File.write(File.join(@root, LEDGER_ROOTS), Ledger.roots_tsv(Ledger.roots(rows)))
    end

    # The reason of a row whose type kept changing.
    MOVING = "its type still changed after rounds of writing and checking, so sigfactory leaves it untyped" #: String

    # The rows that differ between two rounds, each by its kind and names.
    # @rbs before: Results::Decisions
    # @rbs after: Results::Decisions
    #: (Results::Decisions, Results::Decisions) -> Set[Array[String | bool]]
    def self.moving(before, after)
      old = moving_rows(before)
      moving_rows(after).reject { |key, row| old.fetch(key, nil) == row }.keys.to_set
    end

    # The decisions with the rows untyped, for the reason above.
    # @rbs found: Results::Decisions
    # @rbs rows: Set[Array[String | bool]]
    #: (Results::Decisions, Set[Array[String | bool]]) -> Results::Decisions
    def self.without_moving(found, rows)
      found.with(
        methods: found.methods.map { rows.include?([_1.owner, _1.name, _1.singleton]) ? _1.with(type: nil, reason: MOVING, pure: false) : _1 },
        variables: found.variables.map { rows.include?([_1.owner, _1.name]) ? _1.with(type: nil, reason: MOVING) : _1 },
        parameters: found.parameters.map { rows.include?([_1.owner, _1.method, _1.parameter]) ? _1.with(type: nil, reason: MOVING) : _1 }
      )
    end

    # @rbs path: String
    #: (String) -> String?
    def held_text(path)
      full = File.join(@root, path)
      Inputs.text(full) if File.file?(full)
    end

    # The text a file under sig/sigfactory/ holds, once it is clear that
    # sigfactory wrote it: it is the text wanted there, it starts as every
    # generated file does, or it is empty, as a write that was cut off
    # leaves it. Any other file is a person's, who can lose it without a
    # word, since check writes the signatures too.
    # @rbs path: String
    # @rbs held: String
    # @rbs text: String?
    #: (String, String, ?String?) -> String
    def ours!(path, held, text = nil)
      return held if held == text || held.empty? || held.b.start_with?(Signatures::MARK)

      raise NotOurs, "#{path} was not written by sigfactory, which replaces and removes files in #{SIGNATURES}; " \
                     "move it to another folder under sig/, where sigfactory only reads it"
    end

    #: () -> Array[String]
    def written_signatures
      Dir.glob("**/*", base: File.join(@root, SIGNATURES)).map { File.join(SIGNATURES, _1) }.select { File.file?(File.join(@root, _1)) }
    end

    #: () -> void
    def remove_empty_directories
      Dir.glob("**/", base: File.join(@root, SIGNATURES)).sort_by { -_1.size }.each do |directory|
        full = File.join(@root, SIGNATURES, directory)
        Dir.rmdir(full) if Dir.empty?(full)
      end
    end

    #: (Results::Decisions) -> Hash[Array[String | bool], Results::Decision | Results::Variable | Parameters::Decision]
    def self.moving_rows(found)
      rows = {} #: Hash[Array[String | bool], Results::Decision | Results::Variable | Parameters::Decision]
      found.methods.each { rows[[_1.owner, _1.name, _1.singleton]] = _1 }
      found.variables.each { rows[[_1.owner, _1.name]] = _1 }
      found.parameters.each { rows[[_1.owner, _1.method, _1.parameter]] = _1 }
      rows
    end
    private_class_method :moving_rows

    # The app boots with its own bundle, not with the one sigfactory runs in:
    # the environment from before Bundler, less the Gemfile it may name,
    # since the app's bin/rails names its own. The rest of what the person
    # set stays, such as BUNDLE_PATH, where the app's gems are.
    # @rbs [T] &block: () -> T
    #: [T] () { () -> T } -> T
    def unbundled(&block)
      return block.call unless defined?(Bundler)

      Bundler.with_original_env do
        ENV.delete("BUNDLE_GEMFILE")
        ENV.delete("BUNDLE_LOCKFILE")
        block.call
      end
    end

    # The options that load BOOT in every start of the process, ahead of
    # the person's own. Ruby splits them at each space and reads no quotes,
    # so a path with one is left to -r alone. BOOT_OF_SIGFACTORY is what
    # BOOT keeps the process id in, and no run around this one has a say.
    #: () -> Hash[String, String?]
    def boot_options
      options = { "BOOT_OF_SIGFACTORY" => nil } #: Hash[String, String?]
      options["RUBYOPT"] = ["-r#{BOOT}", ENV["RUBYOPT"]].compact.join(" ") unless BOOT.match?(/\s/)
      options
    end
  end
end
