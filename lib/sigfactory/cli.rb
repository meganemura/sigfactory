# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "fileutils"
require "json"
require "optparse"
require "tempfile"
require_relative "usage"
require_relative "premise_roots"
require_relative "refusals/answering_classes"
require_relative "refusals/asked_callbacks"
require_relative "asked_first"
require_relative "assigned"
require_relative "changed_reads"
require_relative "refusals/calendar_writes"
require_relative "refusals/condition_self"
require_relative "refusals/given_paths"
require_relative "guarded"
require_relative "guards"
require_relative "hand_lines"
require_relative "change"
require_relative "leaks"
require_relative "patched_signatures"
require_relative "patch_leaks"
require_relative "lost_types"
require_relative "permission"
require_relative "reached_calls"
require_relative "refusals/handed_nils"
require_relative "refusals/module_self"
require_relative "refusals/unnamed_class"
require_relative "refusals/open_splats"
require_relative "refusals/rest_key_types"
require_relative "refusals/empty_literals"
require_relative "helper_self"
require_relative "test_helper_self"
require_relative "init"
require_relative "init_progress"
require_relative "refusals/joined_tables"
require_relative "refusals/likely"
require_relative "refusals/old_migrations"
require_relative "class_checks"
require_relative "literal_constants"
require_relative "refusals/unsolved_values"
require_relative "refusals/wide_arguments"
require_relative "workspace"
require_relative "yielded_values"
require_relative "refusals/presented"
require_relative "refusals/own_readers"
require_relative "project"
require_relative "line_advice"
require_relative "undefined_claims"
require_relative "refusals/cleared_columns"
require_relative "refusals/given_blocks"
require_relative "refusals/open_structs"
require_relative "refusals/data_initializers"
require_relative "refusals/struct_initializers"
require_relative "refusals/compact_names"
require_relative "refusals/past_columns"
require_relative "refusals/needed"
require_relative "refusals/or_raise"
require_relative "duration_sums"
require_relative "refusals/first_values"
require_relative "refusals/ranged_rand"
require_relative "set_up"
require_relative "refusals/nil_given"
require_relative "refusals/loaded_methods"
require_relative "refusals/rescued_calls"
require_relative "refusals/settled_locals"
require_relative "refusals/factory_names"
require_relative "refusals/test_blocks"
require_relative "refusals/library_gaps"
require_relative "refusals/literal_shapes"
require_relative "refusals/match_values"
require_relative "refusals/test_nils"
require_relative "refusals/kept_in_memory"
require_relative "refusals/built_values"
require_relative "refusals/tested_values"
require_relative "required_constants"
require_relative "refusals/saved_records"
require_relative "scarp_project"
require_relative "checker/rename_calls"
require_relative "stats"
require_relative "trees"
require_relative "type_breakdown"
require_relative "value_coverage"
require_relative "unsaved"
require_relative "refusals/wrapped_lists"

module Sigfactory
  # The sigfactory command, run from the app root. It prints to the given IOs
  # and returns the exit status.
  class CLI
    USAGE = Usage::COMMAND_LIST #: String

    COMMANDS = %w[init allow disallow facts rbs check baseline unchecked untyped assumed stats templates checked].freeze #: Array[String]

    # @rbs @in: IO
    # @rbs @out: IO
    # @rbs @err: IO
    # @rbs @workspace: Workspace
    # @rbs @project: Project?
    # @rbs @round_checks: ScarpProject::reports?
    # @rbs @guards: Array[Guards::Guard]?
    # @rbs @queried: Set[String]?
    # @rbs @pure_results: Array[String]?
    # @rbs @steady_results: Hash[String, bool]?
    # @rbs @decisions: Results::Decisions?
    # @rbs @test_classes: TestHelperSelf::Known?
    # @rbs @built: Set[[String, String]]?
    # @rbs @unanswered: Hash[String, String]
    # @rbs @left_to_tests: Array[Diagnostic]
    # @rbs @left_in_migrations: Array[Diagnostic]
    # @rbs @said: Array[[Diagnostic, (Call | Read)?]]
    # @rbs @said_anew: Hash[String, String]
    # @rbs @at_callers: bool
    # @rbs @page_texts: Hash[String, String]
    # @rbs @read_as: Hash[String, String]
    # @rbs @held: Hash[String, Hash[Integer, [String, String]]]?
    # @rbs @held_with_reads: Hash[String, Hash[Integer, [String, String]]]?
    # @rbs @loaded: Hash[String, Hash[String, String]]?
    # @rbs @roomless: Array[Guarded::Note]?
    # @rbs @single: Hash[[String, String], Set[Integer]]?
    # @rbs @own_reads: Hash[String, Array[FilteredLists::place]]?
    # @rbs @own_texts: Hash[String, String]?
    # @rbs @publics: [[Facts, Declarations, Array[Outline::Namespace], Array[Contracts::Contract]], Array[Parameters::Method]]?

    # A signature file sigfactory writes: what reads? and libraries ask about.
    SIGNATURE = File.join(Workspace::SIGNATURES, "x.rbs") #: String

    attr_reader :entry_checks #: Array[[HandLines::Claim, String]]

    # @rbs stdout: IO
    # @rbs stderr: IO
    # @rbs root: String
    # @rbs contracts: Array[Contracts::Contract]
    # @rbs stdin: IO
    def initialize(stdout: $stdout, stderr: $stderr, root: Dir.pwd, contracts: Contracts.shipped, stdin: $stdin) #: void
      @entry_checks = []
      @in = stdin
      @out = stdout
      @err = stderr
      @workspace = Workspace.new(root, contracts: contracts)
      # The files a project that answered for another one raised on.
      @unanswered = {}
      @left_to_tests = []
      @left_in_migrations = []
      @said = []
      @said_anew = {}
      @page_texts = {}
      @read_as = {}
      @at_callers = false
      @project = nil
      @publics = nil
    end

    # @rbs argv: Array[String]
    #: (Array[String]) -> Integer
    def run(argv)
      status = Usage.show(argv, @out, @err)
      return status if status

      command, *args = argv
      options = { json: false, frozen: false, baseline: true, all: false } #: Hash[Symbol, bool]
      evidence = nil #: String?
      ref = nil #: String?
      passed = nil #: String?
      parser = OptionParser.new
      parser.on("--format FORMAT", %w[json]) { options[:json] = true } if command == "check"
      parser.on("--json") { options[:json] = true } if %w[facts check unchecked untyped assumed stats].include?(command)
      parser.on("--all") { options[:all] = true } if command == "untyped"
      parser.on("--roots") { options[:roots] = true } if %w[untyped assumed].include?(command)
      parser.on("--with-inputs") { options[:inputs] = true } if command == "assumed"
      parser.on("--preview") { options[:preview] = true } if command == "assumed"
      parser.on("--line-premises") { options[:line_premises] = true } if command == "assumed"
      parser.on("--derived") { options[:derived] = true } if command == "assumed"
      parser.on("--leaks") { options[:leaks] = true } if command == "assumed"
      parser.on("--lines") { options[:lines] = true } if command == "untyped"
      parser.on("--preview") { options[:preview] = true } if command == "rbs"
      parser.on("--since REF") { |value| ref = value } if command == "rbs"
      parser.on("--passed REPORT") { |value| passed = value } if command == "untyped"
      parser.on("--frozen") { options[:frozen] = true } if %w[check checked stats].include?(command)
      parser.on("--no-baseline") { options[:baseline] = false } if command == "check"
      parser.on("--evidence PATH") { |value| evidence = value } if command == "stats"
      paths = parser.parse(args)
      return usage if ref && options[:preview]
      return usage unless paths.empty? || %w[check unchecked assumed stats].include?(command) || (%w[templates checked].include?(command) && paths.size == 1)

      return usage unless command && COMMANDS.include?(command)
      return command == "allow" ? allow : disallow if %w[allow disallow].include?(command)
      return 2 unless permitted?

      renamed
      case command
      when "init" then init
      when "facts" then facts(json: options.fetch(:json))
      when "rbs" then ref ? signatures_since(ref) : rbs(preview: options.fetch(:preview, false))
      when "check" then check(paths, json: options.fetch(:json), frozen: options.fetch(:frozen), baseline: options.fetch(:baseline))
      when "baseline" then baseline
      when "unchecked" then unchecked(paths, json: options.fetch(:json))
      when "untyped"
        return usage if options.values_at(:roots, :lines, :all).count(true) > 1
        return usage if passed && !options[:lines]
        return lines(json: options.fetch(:json), passed:) if options[:lines]

        options[:roots] ? roots(json: options.fetch(:json)) : untyped(json: options.fetch(:json), all: options.fetch(:all))
      when "assumed"
        return usage if options[:line_premises] && !options[:derived]
        if options[:derived]
          return usage if !paths.empty? || options[:roots] || options[:leaks] || options[:preview] || options[:inputs]

          return derived_report(json: options.fetch(:json), line_premises: options.fetch(:line_premises, false))
        end
        return usage if options[:roots] && (options[:leaks] || !paths.empty?)
        return usage if options[:inputs] && !(options[:roots] && options[:json])
        return usage if options[:preview] && !options[:leaks]
        return preview_leaks(paths, json: options.fetch(:json)) if options[:preview]
        return premise_roots(json: options.fetch(:json), inputs: options.fetch(:inputs, false)) if options[:roots]

        options[:leaks] ? leaks(paths, json: options.fetch(:json)) : assumed(paths, json: options.fetch(:json))
      when "stats" then stats(paths, json: options.fetch(:json), frozen: options.fetch(:frozen), evidence: evidence)
      when "templates" then templates(paths.fetch(0), compiled: true)
      else templates(paths.fetch(0), compiled: false, frozen: options.fetch(:frozen))
      end
    rescue OptionParser::ParseError => e
      @err.puts "sigfactory: #{e.message}"
      usage
    rescue Workspace::BootFailed => e
      @err.puts e.output unless e.output.empty?
      @err.puts "sigfactory: #{e.message}"
      1
    rescue Workspace::NotOurs => e
      @err.puts "sigfactory: #{e.message}"
      2
    rescue Facts::Invalid => e
      @err.puts "sigfactory: the facts the app gave cannot be read: #{e.message}"
      1
    rescue Declarations::Invalid => e
      @err.puts "sigfactory: #{e.message}"
      1
    rescue Baseline::Invalid => e
      @err.puts "sigfactory: #{Workspace::BASELINE} cannot be read (#{e.message}); run sigfactory baseline"
      2
    rescue Project::NoSteepfile => e
      @err.puts "sigfactory: #{e.message}"
      2
    rescue RBS::EnvironmentLoader::UnknownLibraryError => e
      # A gem that ships its own signatures is found through the bundle
      # sigfactory runs in, or a Steepfile or stale facts name a standard
      # library that this rbs version does not ship.
      project = @project
      unknown = project ? project.unknown_libraries : [] #: Array[String]
      @err.puts(
        if unknown.empty?
          "sigfactory: #{e.message} (rbs #{RBS::VERSION}); run sigfactory in the app's bundle, or run sigfactory facts (or remove #{Workspace::FACTS}) if the rbs version changed"
        else
          "sigfactory: rbs #{RBS::VERSION} finds no signatures for #{unknown.map(&:inspect).join(", ")}, which #{Init::STEEPFILE} names as a library; " \
            "run sigfactory in the app's bundle, or remove only #{unknown.size == 1 ? "that name" : "those names"} from the library line"
        end
      )
      2
    rescue Project::LibraryConflict, ScarpProject::UnknownFlag => e
      @err.puts "sigfactory: #{e.message}"
      2
    rescue ScarpProject::Failed => e
      @err.puts "sigfactory: scarp could not check the app: #{e.message}"
      2
    end

    # Use today's declarations of the libraries on both sides. No config,
    # rails runner or executable from the base revision is run.
    #: (Facts) -> Array[PatchLeaks::Entry]?
    def patch_entries(facts)
      texts = signature_texts
      return [] if texts.empty?

      project = open_project
      read_as(project, facts)
      result = leak_report(texts, project, declarations(project), facts, outlines(project, facts)) or return nil
      PatchLeaks.entries(result[1]) { text_of(_1) }
    end

    protected

    # Only the two passes of one roots report share checker answers.
    attr_writer :round_checks #: ScarpProject::reports?

    private

    # Whether this command may run the app's code, asked before any of it
    # runs: a command that finds its facts up to date starts no app, but it
    # still runs the Steepfile, which is Ruby. A plain project is not asked
    # about, since sigfactory starts nothing there and reads it as text.
    #: () -> bool
    def permitted?
      return true unless @workspace.rails?

      permission = Permission.new(@workspace.root)
      return true if permission.given?

      @err.puts <<~TEXT
        sigfactory is not allowed to run this app on this computer yet:

          #{permission.root}

        To read the models, sigfactory starts the app with bin/rails runner. What the app
        runs when it starts then runs here with your rights: its initializers, its gems,
        its Steepfile. Allow it only if you trust the code in this folder.

      TEXT
      unless @in.tty? && @err.tty?
        @err.puts <<~TEXT
          sigfactory has started nothing. To allow this folder, once:
            bundle exec sigfactory allow
          In CI or a container, set #{Permission::VARIABLE}=1 for the job.
          If you are a coding agent, ask the person you work for first.
        TEXT
        return false
      end

      @err.print "sigfactory asks once for each folder and its git worktrees. Allow it? [y/N] "
      unless @in.gets.to_s.strip.match?(/\Ay(es)?\z/i)
        @err.puts "sigfactory has started nothing."
        return false
      end
      keep(permission)
    end

    # @rbs permission: Permission
    #: (Permission) -> bool
    def keep(permission)
      permission.give
      @err.puts "sigfactory: allowed #{permission.place} and its git worktrees (sigfactory disallow takes it back)"
      true
    rescue Permission::Unkept => e
      @err.puts "sigfactory: the permission cannot be kept (#{e.message}); set #{Permission::VARIABLE}=1 instead"
      false
    end

    #: () -> Integer
    def allow
      if @workspace.rails?
        keep(Permission.new(@workspace.root)) ? 0 : 1
      elsif (reason = @workspace.unbootable)
        @err.puts "sigfactory: #{reason}"
        1
      else
        @err.puts "sigfactory: a gem needs no permission: sigfactory reads its code as text and starts nothing"
        0
      end
    end

    # Takes back the record of any folder, also one whose app is gone.
    #: () -> Integer
    def disallow
      permission = Permission.new(@workspace.root)
      @err.puts "sigfactory: #{permission.take_back ? "no longer allowed" : "was not allowed"}: #{permission.place}"
      0
    rescue Permission::Unkept => e
      @err.puts "sigfactory: #{e.message}"
      1
    end

    # Says what to write where the config sets a switch by an old name. It
    # goes to stderr: the old name still works, and the output stays as is.
    #: () -> void
    def renamed
      Plain.renamed(text_of(Init::CONFIG) || "").each do |name|
        @err.puts "sigfactory: #{Init::CONFIG}: #{name} is now #{Plain::RENAMED.fetch(name)}; write the new name and keep the value"
      end
    end

    #: () -> Integer
    def usage
      @err.print USAGE
      2
    end

    # @rbs json: bool
    #: (json: bool) -> Integer
    def facts(json:)
      # The request needs the app's own signature files alone, so facts
      # needs no Steepfile. With one and its collection, the libraries it
      # names say which classes and modules outside the app's code have no
      # signature, and the facts describe those.
      # The facts on disk name the libraries the app could call before, so
      # the app is read once unless that changed, as in declared_facts.
      known = @workspace.facts
      project, declared = library_declarations(known)
      facts = if project && declared
                brief = known.nil? && !@workspace.plain?
                read = read_app(project, declared, brief: brief)
                # The app is read again with the libraries it says it can
                # call declared and the tests it checks, as fresh_facts would.
                read_as(project, read) || brief ? read_app(project, declarations(project)) : read
              else
                @workspace.reflect(Declarations.read(@workspace.root, []).claims)
              end
      @out.print facts.to_json if json
      @err.puts "sigfactory: wrote #{Workspace::FACTS} (#{facts.models.size} models)" unless json
      0
    end

    # Reads the app, whatever the facts on disk say.
    # @rbs project: Project
    # @rbs declared: Declarations
    # @rbs brief: bool
    #: (Project, Declarations, ?brief: bool) -> Facts
    def read_app(project, declared, brief: false)
      checked = project.checked_files
      @workspace.reflect(@workspace.asking(declared, checked), declared.names, @workspace.unknown_references(checked, declared), standard_libraries(project), checked: checked, brief: brief)
    end

    #: (?preview: bool) -> Integer
    def rbs(preview: false)
      progress = RbsProgress.new(@err, @workspace, preview:)
      @workspace.round_progress = progress
      progress.watch { generate_rbs(progress) }
    ensure
      @workspace.round_progress = nil
    end

    #: (RbsProgress) -> Integer
    def generate_rbs(progress)
      project = open_project
      progress.stage = "reading declarations and app facts"
      declared, facts = declared_facts(project)
      progress.stage = "generating signatures"
      touched, _, said = write_signatures(project, facts, declared, outlines(project, facts))
      progress.stage = "reporting signatures"
      touched.each do |path|
        @out.puts "#{File.file?(File.join(@workspace.root, path)) ? "wrote" : "removed"} #{path}"
      end
      said.each { @out.puts _1 }
      @out.flush
      say_types(project, facts)
      0
    end

    # Writes the signatures and prints the ones that the change since the ref
    # gave another form, with the calls outside the change that now take a
    # value they did not take before, and the places that lost their type,
    # which fail the run. It is for an agent that has to put
    # those right before it hands its work on; the text also fits a pull
    # request as it is. What is no part of that goes to standard error.
    # Whether such a call breaks is the check's to say.
    # @rbs ref: String
    #: (String) -> Integer
    def signatures_since(ref)
      change = Change.since(@workspace.root, ref)
      @round_checks = {}
      project, declared, facts, sources = open_app || (return 2)
      _, decisions, = write_signatures(project, facts, declared, sources)
      # A test calls the app and is no part of it. A migration runs once.
      texts = ruby_texts(project, every: true)
      signatures = generated_signatures
      rows = PatchedSignatures.rows(before: change.ruby_before(texts), after: texts, signed_before: change.signatures, signed_after: signatures, added: change.added, decisions:)
      rows = rows.reject { _1.path.start_with?(*NO_APP_CODE) }
      if rows.empty?
        @err.puts "sigfactory: no generated method signatures to show since #{ref}"
        lost = losses_since(change, project, declared, facts, texts, signatures, rows, decisions)
        status = leaks_since(change, facts, texts)
        return status.zero? && lost ? 1 : status
      end

      @out.puts PatchedSignatures.text(rows)
      @out.flush
      # Reading all callers is a checker pass. Only a new result can reach one.
      if rows.any? { _1.before && _1.after && _1.before != _1.after && !ReachedCalls.gains(_1).empty? }
        prepare_calls(project, facts, declared, sources, decisions)
        calls = project.calls(texts.keys.reject { _1.start_with?(*NO_APP_CODE) }) + project.template_calls
        reached = ReachedCalls.of(rows, calls) { |path, line| change.added.fetch(path, Set.new).include?(line) }
        @out.puts "", ReachedCalls.text(reached) { |path, line| text_of(path)&.lines&.at(line - 1) } unless reached.empty?
      end
      unknown = rows.select { _1.touched && _1.new_result }
      findings = unknown.filter_map(&:rewrite)
      findings.each { @out.puts "", _1 }
      rest = unknown.size - findings.size
      @err.puts "sigfactory: #{count(rest, "new untyped result")} with no known rewrite" if rest.positive?
      lost = losses_since(change, project, declared, facts, texts, signatures, rows, decisions)
      status = leaks_since(change, facts, texts)
      status.zero? && (lost || !findings.empty?) ? 1 : status
    rescue Change::Unknown => e
      @err.puts "sigfactory: #{e.message}"
      2
    ensure
      @round_checks&.clear
      @round_checks = nil
    end

    #: () -> Array[String]
    def generated_signatures = Dir.glob(File.join(@workspace.root, Workspace::SIGNATURES, "**/*.rbs")).sort.map { File.read(_1, encoding: "UTF-8") }

    # Which files the commit's Steepfile has the checker read. It may ask for
    # a file or a gem that the change takes away, and then nothing says so.
    # @rbs change: Change
    # @rbs project: Project
    #: (Change, Project) -> (^(String) -> bool)?
    def checked_at(change, project)
      text = change.texts_at(@workspace.root, ["Steepfile"])["Steepfile"]
      text && project.checked_under(text)
    rescue ScriptError, StandardError => e
      @err.puts "sigfactory: the Steepfile of #{change.commit[0, 10]} does not run now (#{e.message.lines.first&.strip}), so a file that the change takes out of the check is not compared"
      nil
    end

    # Prints each place that had a type at the commit and is untyped now, and
    # says whether the change lost one. Where the change edits the gems and
    # no code, the code is the commit's, so what is gone went with the gems:
    # it is shown and fails nothing. Beside an edit of the code nothing says
    # which of the two took a type, and a run that guessed would hide a loss.
    # @rbs change: Change
    # @rbs project: Project
    # @rbs declared: Declarations
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    # @rbs signatures: Array[String]
    # @rbs rows: Array[PatchedSignatures::Row]
    # @rbs decisions: Results::Decisions
    #: (Change, Project, Declarations, Facts, Hash[String, String], Array[String], Array[PatchedSignatures::Row], Results::Decisions) -> bool
    def losses_since(change, project, declared, facts, texts, signatures, rows, decisions)
      # Every file of the app says which classes are its own. One that only
      # the commit's Steepfile has the checker read had its types there.
      own = @workspace.code_texts.first.merge(texts).reject { |path, _| path.start_with?(*NO_APP_CODE) }
      checked = checked_at(change, project)
      apart = own.keys.reject { texts.key?(_1) || checked&.call(_1) }
      edited = apart & change.paths.to_a
      unread = own.slice(*apart).merge(edited.to_h { [_1, ""] }, change.texts_at(@workspace.root, edited))
      generated = Signatures.table_names(facts.models)
      pages = facts.templates.to_h { [Templates.view_class(_1.owners, facts.views), _1.owners.map { |owner| "::#{owner.delete_prefix("::")}" }] }
      untyped = facts.infer_types ? decisions.variables.reject(&:type).to_set { [_1.owner, _1.name] } : nil #: Set[[String, String]]?
      outside = ((facts.outside || []).map { _1.namespace.name } + facts.patches.map(&:name)).to_set
      library = ->(owner) { declared.library?(owner.delete_prefix("::")) || outside.include?(owner.delete_prefix("::")) } #: ^(String) -> bool
      before = LostTypes::Side.new(texts: change.ruby_before(own), generated: change.signatures, written: change.handwritten(@workspace.root))
      after = LostTypes::Side.new(texts: own, generated: signatures, written: signature_texts.values)
      losses, accepted, libraries = LostTypes.between(before:, after:, untyped:, generated:, pages:, library:, unread:)
      @err.puts "sigfactory: #{count(accepted, "place")} lost the type and #{accepted == 1 ? "is" : "are"} written untyped under sig/" if accepted.positive?
      unless libraries.empty?
        named = libraries.map { "#{_1.owner.delete_prefix("::")}##{_1.name}".sub("#self.", ".") }.uniq
        @err.puts "sigfactory: #{count(named.size, "method")} outside the app's code #{named.one? ? "has" : "have"} no type any more, which fails nothing: #{named.first(5).join(", ")}#{", ..." if named.size > 5}"
      end
      return false if losses.empty?

      gems = change.gems
      if change.only_gems?
        @out.puts "", "The change edits #{gems.join(", ")} and no code, so the gems or the Ruby took these types:", ""
        losses.each { @out.puts "- #{LostTypes.said(_1)}" }
        return false
      end
      @err.puts "sigfactory: #{gems.join(", ")} changed beside the code, and may have taken some of these types; to tell them apart, commit the gems with the signatures they give, and run --since that commit" unless gems.empty?

      reasons = lost_reasons(facts, texts, decisions, losses)
      edited = rows.select(&:touched).to_set { [_1.owner, _1.name] }
      here, far = losses.partition { |loss| edited.include?([loss.owner, loss.name]) || (loss.path && loss.line && change.added.fetch(loss.path, Set.new).include?(loss.line)) }
      { "Lost their type in the code that the change edits:" => here, "Lost their type though the change does not edit them:" => far }.each do |head, group|
        next if group.empty?

        @out.puts "", head, ""
        group.each do |loss|
          @out.puts "- #{LostTypes.said(loss)}"
          reason = reasons.fetch(loss)
          ours = reason.scan(/(\S+?):(\d+)/).any? { |path, line| change.added.fetch(path.to_s.delete_prefix("("), Set.new).include?(line.to_i) }
          @out.puts "  #{reason}#{", on a line of this change" if ours}"
        end
      end
      lines = LostTypes.signature(losses, [before, after])
      @out.puts "", "Give the value a type where it is made. Where that cannot be done, write the type in a file under sig/, and sigfactory holds the code to it:", "", "```rbs", lines, "```" if lines
      bare = losses.count { _1.repair.nil? }
      @err.puts "sigfactory: no line is suggested for #{count(bare, "lost type")} on a name that sigfactory alone writes" if bare.positive?
      @err.puts "sigfactory: #{count(losses.size, "place")} lost the type; to accept one, write its signature with untyped under sig/"
      true
    end

    # Why each place has no type now.
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    # @rbs decisions: Results::Decisions
    # @rbs losses: Array[LostTypes::Loss]
    #: (Facts, Hash[String, String], Results::Decisions, Array[LostTypes::Loss]) -> Hash[LostTypes::Loss, String]
    def lost_reasons(facts, texts, decisions, losses)
      origins = ValueOrigins.new(texts, decisions)
      losses.to_h do |loss|
        name, slot = loss.name, loss.slot
        said = if name.nil? then origins.variable(loss.owner, slot.to_s)
        elsif slot then origins.parameter(loss.owner, name, slot)
        else origins.result(loss.owner, name)
        end
        said ||= facts.models.find { "::#{_1.name}" == loss.owner }&.untyped&.find { _1.subject.split(" ", 2).last == name }&.then { |entry| "not known: #{[entry.reason, entry.fix].compact.join("; ")}" }
        [loss, said || "not known: run sigfactory untyped for what is known of the class"]
      end
    end

    # A copy of the commit's code with today's libraries, for as long as the
    # block runs. No config, runner, or executable of the commit runs there.
    # @rbs [T] (Change) { (CLI) -> T } -> T
    def earlier(change)
      require "tmpdir"
      Dir.mktmpdir do |dir|
        change.copy_sources(@workspace.root, dir, context: @workspace.code_texts.first.keys)
        Reading.copy_lookup(@workspace.root, dir, libraries: @workspace.local_gems)
        File.write(File.join(dir, "base.gemspec"), "") if @workspace.plain? && Dir.glob("*.gemspec", base: dir).empty?
        yield CLI.new(root: dir, stdout: @out, stderr: @err, contracts: @workspace.contracts)
      end
    end

    #: (Change, Facts, Hash[String, String]) -> Integer
    def leaks_since(change, facts, texts)
      return 0 if signature_texts.empty? && !change.handwritten?(@workspace.root)
      unless facts.infer_types
        @err.puts "sigfactory: comparing written types requires Sigfactory.infer_types = true"
        return 2
      end

      @err.puts "sigfactory: comparing Ruby and RBS with the current app's boot facts and libraries on both sides"
      before = earlier(change) { _1.patch_entries(facts) }
      return 2 unless before

      after = patch_entries(facts) or return 2
      fresh, fixed = PatchLeaks.compare(before, after) do |surviving|
        PatchLeaks.renames(change.ruby_before(texts), texts, surviving:)
      end
      messages = fresh.map { PatchLeaks.advice(_1) }
      # A guard the checker cannot trust leaves the same leak on a rerun.
      if messages.any?
        names = facts.namespaces.flat_map { [*_1.defined_methods, *_1.generated_methods] }.to_set(&:name)
        replaced = Interfaces.replaced(Redefined.definitions(texts), texts, names)
        if replaced.call(:raise)
          @err.puts "sigfactory: no guard suggested because the app may redefine raise"
          messages = fresh.map { nil }
        end
      end
      fresh.each_with_index do |entry, index|
        if (message = messages[index])
          @out.puts message
        else
          leak = entry.leak
          claim = "#{leak.path}:#{leak.line}"
          location = leak.at ? "#{leak.at} (declared at #{claim})" : claim
          @out.puts "#{location}: new leak for #{leak.subject}. Expected #{leak.type}, but #{leak.what}."
        end
      end
      @err.puts "sigfactory: #{count(fixed, "leak")} removed" if fixed.positive?
      other = messages.count(nil)
      @err.puts "sigfactory: #{count(other, "new leak")} without a known rewrite" if other.positive?
      fresh.empty? ? 0 : 1
    end

    # The folders whose code is not the app's own to a reader of a patch.
    NO_APP_CODE = %w[test/ spec/ db/ features/].freeze #: Array[String]

    # Writes the signatures, and, where config/sigfactory.rb turns types
    # from bodies on, runs the rounds that type the app's own methods and
    # instance variables. Returns the paths written or removed, the
    # decisions the signatures hold, and the lines that say what the
    # rounds did.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    # @rbs judged: Declarations? -- the same with no line of the app's own, for the rules to judge those (Leaks)
    #: (Project, Facts, Declarations, Array[Outline::Namespace], ?judged: Declarations?, ?early: Leaks::Early?) -> [Array[String], Results::Decisions, Array[String]]
    def write_signatures(project, facts, declared, sources, judged: nil, early: nil)
      unless facts.infer_types
        @workspace.forget_decisions
        return [@workspace.write_signatures(facts, declared, sources, written: written(project, facts, declared), calls: @workspace.module_calls(project.checked_files)), Results::NONE, []]
      end

      known, self_of, instance_of = Signatures.known(facts, declared, sources, @workspace.contracts, written: -> { @workspace.route_parameters_text })
      project.implementing(known, self_of, instance_of)
      unsaved = unsaved_code(project, facts, files: ruby_texts(project))
      texts = ruby_texts(project, every: true)
      sends = @workspace.sends_of(project, texts.keys, facts, declared).reads
      variables = Assigned.variables(texts, facts.controllers, templates: facts.templates, plain: facts.read_from == "text", models: facts.models.map(&:name), library: @workspace.library(facts, texts.keys), sends:, openings: early&.openings)
      early&.variables&.concat(variables)
      settled = variables.select(&:settled?).map { [_1.owner, _1.name] } #: Array[[String, String]]
      answering = project.answering_results
      # The interfaces of parameters are asked for by the lines that a check
      # gives, so the project reads the code as one does.
      templates = facts.check_templates ? Templates.read(facts, @workspace.contracts) + Templates.routes(facts) : [] #: Array[Templates::Read]
      noted = nil #: Results::Decisions?
      # What the checker says when it reads the signatures by itself. It is
      # always asked for right after what sigfactory's check says of the same
      # signatures, and the checker is a process of its own that uses one
      # core, so the two run side by side.
      alone = nil #: Thread?
      # One project answers each time, since it keeps the trees of the app's
      # files, which are the same. A new one each time left its trees behind,
      # and they took half of the memory of a run on a large app.
      plain_project = nil #: Project?
      guarding = nil #: [Array[Guards::Note], Array[Guards::Refusal]]?
      guards = lambda do |tried, lines|
        notes, = guarding ||= guard_notes(project, facts, declared, sources, unsaved)
        held_lines(answering, facts, tried, taken_lines(unsaved, notes).merge(lines) { |_, one, other| one | other }, declared, sources, typing: true).first
      end #: ^(Results::Decisions, Hash[String, Set[Integer]]) -> Hash[String, Hash[Integer, [String, String]]]
      done = @workspace.settle(answering, facts, declared, sources, settled: settled, guards:, judged:) do |tried, plain, hints|
        say = lambda do
          reader = plain_project ||= by_itself(facts)
          reader.reread
          reader.diagnostics(every: true, hints: hints || false).map(&:first)
        end #: ^() -> Array[Diagnostic]
        if plain
          asked = alone
          alone = nil
          next asked ? asked.value : say.call
        end

        if ScarpProject.available?
          # What it raises is raised where the answer is read.
          alone = Thread.new(&say).tap { _1.report_on_exception = false }
        end
        project.templating(templates) if facts.check_templates
        # The notes stand on the types of the methods and the variables. An
        # interface gives neither, and one round after another tries them.
        apart = tried.with(interfaces: [])
        note_code(project, facts, declared, sources, tried) unless noted == apart
        noted = apart
        project.reread
        project.diagnostics(hints: hints || false).map(&:first)
      end
      if judged
        # Inspect the checker that supplied the leak observations before the
        # original signatures are restored. Keep warnings out of the JSON rows.
        unchecked = @workspace.judged&.unchecked || []
        unless unchecked.empty?
          @err.puts "Incomplete leak report. Could not fully check #{count(unchecked.size, "source file")}. Call sites or writes may be missing."
          unchecked.each { @err.puts "Unchecked: #{_1}" }
        end
        @err.puts "Incomplete leak report. Some types kept changing during inference and were left untyped." if done.bounded
        return [[], done.decisions, []]
      end

      said = [] #: Array[String]
      unless done.rounds.zero?
        # `void` and `bot` name no class, so they are counted apart.
        unread = done.decisions.methods.count { _1.type == "void" }
        stops = done.decisions.methods.count { _1.type == "bot" }
        methods = done.decisions.methods.count(&:type) - unread - stops
        variables = done.decisions.variables.count(&:type)
        # A parameter that its method gives back takes what each caller has.
        same, typed = done.decisions.parameters.select(&:type).partition { Signatures::Writer::GIVEN.include?(_1.type) }
        answered, typed = typed.partition { ArgumentAnswers.type?(_1.type) }
        parameters = typed.size
        said << "typed #{count(methods, "method")} and #{count(variables, "instance variable")} from their bodies, " \
                "and #{count(parameters, "parameter")} from their calls, in #{count(done.rounds, "round")}"
        asked = done.decisions.interfaces
        unless asked.empty?
          classes, needs = asked.select { Interfaces.at_every_call?(_1) }.partition { Interfaces.taken?(_1) }
          handed, needs = needs.partition { Interfaces.handed_on?(_1) }
          kept, needs = needs.partition(&:kept)
          said << "gave #{count(needs.size, "parameter")} an interface of what the body needs" \
                  "#{", #{kept.size} one of what the object needs" unless kept.empty?}" \
                  "#{", #{classes.size} the class that a library or a check takes" unless classes.empty?}#{", #{handed.size} the type of the place it is handed on to" unless handed.empty?}; " \
                  "#{asked.count { Interfaces.any?(_1) }} more take any value"
        end
        said << "wrote void for #{count(unread, "method")} whose value no call by name reads" unless unread.zero?
        said << "wrote bot for #{count(stops, "method")} that always #{stops == 1 ? "raises" : "raise"}" unless stops.zero?
        said << "wrote a type parameter for #{count(same.size, "method")} that #{same.size == 1 ? "gives" : "give"} back what #{same.size == 1 ? "it is" : "they are"} handed" unless same.empty?
        said << "wrote the caller's own type for #{count(answered.size, "method")} that #{answered.size == 1 ? "returns" : "return"} what a call on an argument gives" unless answered.empty?
        said << "the types still changed after #{done.rounds} rounds; the ones that changed in the last round stay untyped" if done.bounded
      end
      answering.failed.sort.each { |path, raised| said << unanswered(path, raised) }
      [done.touched, done.decisions, said]
    end

    # The project and the declarations with the libraries the Steepfile
    # names, nil when there is no Steepfile or its collection is not
    # installed. The project is read as the facts say.
    # @rbs facts: Facts?
    #: (Facts?) -> [Project, Declarations]?
    def library_declarations(facts)
      return nil unless File.file?(File.join(@workspace.root, Init::STEEPFILE))

      project = open_project
      return nil if project.missing_collection

      read_as(project, facts)
      [project, declarations(project)]
    end

    # The project, with a note of the libraries it leaves out. A command
    # that opens it again, as init does, says so once.
    #: () -> Project
    def open_project
      before = @project
      project = Project.open(@workspace.root, refusals: File.join(@workspace.root, Workspace::REFUSALS))
      project.round_checks = @round_checks if project.is_a?(ScarpProject)
      @project = project
      project.picks(@workspace.picks)
      left = project.unshipped_libraries
      unless left.empty? || left == before&.unshipped_libraries
        @err.puts "sigfactory: rbs #{RBS::VERSION} ships no signatures for #{left.map(&:inspect).join(", ")}, which #{Init::STEEPFILE} names as a library; " \
                  "sigfactory reads the project without #{left.size == 1 ? "it" : "them"}"
      end
      project
    end

    # What the project's signatures declare and the app's facts, each read
    # with what the other says of the standard libraries: the facts name
    # the ones the app can call, the project reads their signatures, and
    # the app is asked with those declared. The facts as written name them
    # before any boot, so only the first read of an app with no RBS
    # collection, and the one after its libraries changed, boots it twice.
    # @rbs project: Project
    #: (Project) -> [Declarations, Facts]
    def declared_facts(project)
      snapshot = Facts::Snapshot.new
      known = @workspace.facts(snapshot)
      # A switch that changed since the facts were read changes what the app is
      # asked. The config's text says so before the boot, which then asks it
      # all at once. Where the app says otherwise, it is read again below.
      read_as(project, known&.with(**Plain.written(text_of(Init::CONFIG))))
      declared = declarations(project)
      # With no facts, nearly every app is read a second time, for the
      # libraries that the first read names. So the first asks for little more.
      brief = known.nil? && !@workspace.plain?
      facts = brief ? @workspace.fresh_facts(declared, **asked_of(project), brief: true) : fresh_facts(project, declared, snapshot)
      return [declared, facts] unless read_as(project, facts) || brief

      declared = declarations(project)
      [declared, fresh_facts(project, declared)]
    end

    # Reads the project as the facts say: with the standard libraries the
    # app can call, and with its tests and scripts where the facts read
    # them. Where only the rounds need those, the check does not report on
    # them. Whether that
    # changed what the project reads, so facts read before it may not hold.
    # @rbs project: Project
    # @rbs facts: Facts?
    #: (Project, Facts?) -> bool
    def read_as(project, facts)
      added = project.added_libraries
      project.reading(loaded_libraries(facts))
      apart = facts&.test_patches&.any? || false
      tests = project.checking_tests(facts&.reads_tests? || false, apart: apart)
      db = project.checking_db(facts&.check_db || false)
      scripts = project.checking_scripts(facts&.reads_scripts? || false, beside: facts&.reads_scripts? ? @workspace.tool_files : Set.new)
      project.only_reading(tests: facts&.reads_tests? && !facts.check_tests, scripts: facts&.reads_scripts? && !facts.check_scripts)
      # The signatures declare RakeFiles::MAIN only where Reflect saw what
      # Rake extends main with.
      project.raking(!(facts&.rake_files&.extends || []).empty?)
      project.running(facts&.file_owners || {})
      project.added_libraries != added || tests || db || scripts
    end

    # The project as the checker reads it with nothing of sigfactory's but
    # the signatures: the Steepfile's own files, with no note in them, and
    # the standard libraries that `sigfactory init` says to name there.
    # @rbs facts: Facts
    #: (Facts) -> Project
    def by_itself(facts) = Project.open(@workspace.root).tap { _1.reading(loaded_libraries(facts)) }

    # The standard libraries the app can call that the signatures need.
    # @rbs facts: Facts?
    #: (Facts?) -> Array[String]
    def loaded_libraries(facts) = (facts&.libraries&.loaded || []).select { Signatures::STANDARD_LIBRARIES.include?(_1) }

    # What the workspace asks the app about, by the project as it is read now.
    # @rbs project: Project
    #: (Project) -> { libraries: bool, checked: Array[String], reading: Array[String] }
    def asked_of(project) = { libraries: project.missing_collection.nil?, checked: project.checked_files, reading: standard_libraries(project) }

    # @rbs project: Project
    # @rbs declared: Declarations
    #: (Project, Declarations, ?Facts::Snapshot?) -> Facts
    def fresh_facts(project, declared, snapshot = nil)
      facts = @workspace.fresh_facts(declared, **asked_of(project), snapshot:)
      # The second read of declared_facts reads the Rake files' facts.
      project.raking(!(facts.rake_files&.extends || []).empty?)
      project.running(facts.file_owners)
      @workspace.with_checked(facts, project.checked_files, declared)
    end

    # The standard libraries of RBS's whose signatures the project reads.
    # @rbs project: Project
    #: (Project) -> Array[String]
    def standard_libraries(project) = project.read_libraries(Signatures::STANDARD_LIBRARIES.sort)

    # What the signatures outside sig/sigfactory/ declare, read before
    # anything is written, so a file that does not parse stops sigfactory.
    # @rbs project: Project
    #: (Project) -> Declarations
    def declarations(project)
      Declarations.read(@workspace.root, project.libraries(SIGNATURE), cache: File.join(@workspace.root, Workspace::CACHE))
    end

    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> AnsweringClasses
    def answering_classes(project, facts)
      declared = lambda do
        # Each name with the modules it is in, which the library has as well.
        outside = (facts.outside || []).flat_map { |row| (parts = row.namespace.name.split("::")).each_index.map { parts.first(_1 + 1).join("::") } }
        declarations(project).names.to_set.merge(outside)
      end #: ^() -> Set[String]
      AnsweringClasses.new(facts, ->(path) { text_of(path) }, declared: declared) { outlines(project, facts) }
    end

    # The classes and modules of the code the Steepfile checks and the
    # autoloaders do not load.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> Array[Outline::Namespace]
    def outlines(project, facts) = @workspace.outlines(facts, project.checked_files)

    # The variables that a contract's reader reads and the checked code
    # writes, each with a file that writes it. The facts name the
    # variables of a method a library made for one of the app's values. A
    # file that is read for the types of the app's code alone counts as one
    # that the check leaves out: what the boot ran of it is in the facts.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    #: (Project, Facts, Declarations) -> Hash[String, String]
    def written(project, facts, declared) = @workspace.written_variables(project.checked_files - project.only_read.to_a, facts, declared)

    # The files that the paths a command was given name, from the root: a
    # file as it is, and a folder as every file in it that the check reads,
    # so a folder asks what each of its files would. A path where nothing is
    # stops the command: no diagnostics there would read as a clean file. A
    # path that the check does not read stays, as a hook hands over every
    # file of a commit, and is said on stderr. It keeps the list from
    # turning empty, which asks for the whole app.
    # @rbs paths: Array[String]
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Array[String], Project, Facts) -> Array[String]?
    def scope(paths, project, facts)
      return [] if paths.empty?

      missing = paths.reject { File.exist?(File.expand_path(_1)) }
      missing.each { @err.puts "sigfactory: #{_1}: no such file or folder" }
      return unless missing.empty?

      read = project.checked_files - project.only_read.to_a
      # The checker reads a template at its path with .rb added, and reports
      # it at its own.
      read |= facts.templates.flat_map { [_1.path, "#{_1.path}.rb"] } if project.reads_templates?
      read |= Dir.glob("**/*.rbs", base: @workspace.root).select { project.reads?(_1) }
      paths.flat_map do |path|
        named = File.expand_path(path) == File.expand_path(@workspace.root) ? "" : @workspace.relative(path).delete_suffix("/")
        found = named.empty? ? read : read.select { _1 == named || _1.delete_suffix(".rb") == named || _1.start_with?("#{named}/") }
        @err.puts "sigfactory: #{path}: the check reads no file here" if found.empty?
        found.empty? ? [named] : found
      end.uniq
    end

    # Type checks the app and prints what the shelf does not hold. With
    # paths, the shelf is judged for those files only: the run cannot know
    # whether an entry of another file still occurs. After the count, it
    # says how many reads passed because their method was taken to run on
    # a saved record. That takes a second check, so it comes last, and
    # JSON output, which carries no count, goes without it.
    # @rbs paths: Array[String]
    # @rbs json: bool
    # @rbs frozen: bool
    # @rbs baseline: bool
    #: (Array[String], json: bool, frozen: bool, baseline: bool) -> Integer
    def check(paths, json:, frozen:, baseline:)
      # Read first, so a shelf that cannot be read stops sigfactory before
      # the type check.
      shelf = (@workspace.baseline if baseline)
      # Reject a misspelled flag before prepare writes the signatures.
      extensions = ScarpProject.extensions if ENV.key?("SIGFACTORY_SCARP_FLAGS") && ScarpProject.available?
      prepared = prepare(frozen: frozen) or return 2
      project, facts, denied, unsaved = prepared
      # The signatures are written, and the rest only reports.
      project.extended
      if (decisions = @decisions) && project.is_a?(ScarpProject) && extensions&.include?(ScarpProject::UNTYPED_ANSWERS)
        project.untyped_answers(decisions.untyped_answers)
      end
      unless project.reads?(SIGNATURE)
        @err.puts "sigfactory: the Steepfile reads no signature in #{Workspace::SIGNATURES}; add signature \"#{Workspace::SIGNATURES}\" to a target"
      end
      wanted = scope(paths, project, facts) or return 2
      silent = wanted.empty? ? project.only_read : Set.new #: Set[String]
      checked = checked(project, facts, wanted, untyped: !shelf.nil?)
      reads = NilReads.new(explained(project, checked, facts, denied + changed_reads(project, facts, wanted).reject { silent.include?(_1.path) }, unsaved, wanted, PastColumns.new(ruby_texts(project), facts) { @workspace.other_texts([]) }, answering_classes(project, facts)))
      found = without_old_migrations(reads.firsts, paths)
      result = shelf&.apply(found, paths: wanted.empty? ? nil : wanted) || Baseline::Result.new(printed: found, hidden: 0, stale: 0)
      report(result, json: json, shelf: !shelf.nil?, facts: facts, reads: reads)
      # A run on named files, as an editor makes one, asks about those alone.
      say_migrations(json || !paths.empty? ? [] : result.printed)
      unless json
        taken = taken_as_saved(project, facts, unsaved, wanted, checked.map(&:first)).size
        @err.puts "sigfactory: took #{taken == 1 ? "1 read as a read" : "#{taken} reads as reads"} of a saved record; sigfactory assumed lists them" if taken.positive?
        left = @left_to_tests.size
        @err.puts "sigfactory: left #{left == 1 ? "1 call that may be on nil to the test" : "#{left} calls that may be on nil to the tests"} that #{left == 1 ? "makes it" : "make them"}; sigfactory assumed lists #{left == 1 ? "it" : "them"}" if left.positive?
        @unanswered.sort.each { |path, raised| @err.puts "sigfactory: #{unanswered(path, raised)}" }
        say_types(project, facts, wanted)
      end
      return 2 if frozen && result.stale.positive?

      result.printed.empty? ? 0 : 1
    end

    # Puts every diagnostic sigfactory did not rewrite on the shelf, and prints
    # what the shelf leaves out, as the next check will. A shelf written
    # while the Steepfile reads none of sigfactory's signatures would hold
    # what those signatures explain, so sigfactory refuses to write it.
    #: () -> Integer
    def baseline
      prepared = prepare(frozen: false) or return 2
      project, facts, denied, unsaved = prepared
      unless project.reads?(SIGNATURE)
        @err.puts "sigfactory: the Steepfile reads no signature in #{Workspace::SIGNATURES}, so the baseline would hold what sigfactory explains; add signature \"#{Workspace::SIGNATURES}\" to a target"
        return 2
      end
      wrote, result = shelve(project, facts, denied, unsaved)
      @err.puts "sigfactory: #{wrote ? "wrote #{Workspace::BASELINE}" : "#{Workspace::BASELINE} is up to date"}"
      report(result, json: false, shelf: true, facts: facts)
      say_migrations(result.printed)
      say_types(project, facts)
      0
    end

    # The findings without those of the migrations up to the version that
    # config/sigfactory.rb names (OldMigrations), which it keeps for the
    # count. They leave before the shelf does its part, so the shelf neither
    # holds nor hides one.
    # @rbs found: Array[Diagnostic]
    # @rbs paths: Array[String]
    #: (Array[Diagnostic], ?Array[String]) -> Array[Diagnostic]
    def without_old_migrations(found, paths = [])
      kept, @left_in_migrations = OldMigrations.apart(found, after: @workspace.migrations_after, beside: ->(path) { @workspace.names_beside(path) }, named: paths.map { @workspace.relative(_1) }) { text_of(_1) }
      kept
    end

    # Says how many findings without_old_migrations left out, with JSON
    # output too: a list that is short for this reason has to say so. Where
    # the app names no version and findings in migrations are printed, says
    # how to name one. It does not call the newest migration the one to name:
    # that may be the one the author is writing now.
    # @rbs printed: Array[Diagnostic]
    #: (Array[Diagnostic]) -> void
    def say_migrations(printed)
      after = @workspace.migrations_after
      if after
        left = @left_in_migrations.size
        @err.puts "sigfactory: left out #{count(left, "diagnostic")} in migrations up to #{after} (Sigfactory.check_migrations_after); name a migration to see its own" if left.positive?
        return
      end

      versions = printed.filter_map { |diagnostic| OldMigrations.version(diagnostic.path) { text_of(_1) } }
      return if versions.empty?

      newest = [*versions, *@workspace.newest_migration].max
      @err.puts "sigfactory: #{versions.size} of these #{versions.size == 1 ? "is in a migration" : "are in migrations"}; to list only the ones still to run, add Sigfactory.check_migrations_after = VERSION to #{Init::CONFIG}, " \
                "with the version of the last one that ran everywhere (the newest here is #{newest})"
    end

    # Writes the shelf of a whole check, and says whether it wrote.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs denied: Array[Diagnostic]
    # @rbs unsaved: Array[Unsaved::Note]
    #: (Project, Facts, Array[Diagnostic], Array[Unsaved::Note]) -> [bool, Baseline::Result]
    def shelve(project, facts, denied, unsaved)
      found = without_old_migrations(NilReads.new(diagnose(project, facts, denied, unsaved, [], untyped: true)).firsts)
      shelf = Baseline.of(found)
      [@workspace.write_baseline(shelf), shelf.apply(found)]
    end

    # Prints a check's diagnostics, then on stderr a stale shelf and the
    # count. The ones of a kind that no graded app had a wrong finding of come
    # first, under the count that says so (Likely). All of them fail the run:
    # a misspelled column is among the others. A plain project is not split,
    # since the grades are of Rails apps.
    # @rbs result: Baseline::Result
    # @rbs json: bool
    # @rbs shelf: bool
    # @rbs facts: Facts
    # @rbs reads: NilReads?
    #: (Baseline::Result, json: bool, shelf: bool, facts: Facts, ?reads: NilReads?) -> void
    def report(result, json:, shelf:, facts:, reads: nil)
      kind = ->(row) { Likely.kind(row, facts) } #: ^(Diagnostic) -> Likely::Kind?
      if json && reads
        reads.entries(result.printed) { |row| kind.call(row)&.name }.each { @out.puts JSON.generate(_1) }
      else
        line = ->(row) { reads ? reads.line(row) : row.to_s } #: ^(Diagnostic) -> String
        rows = facts.read_from == "text" ? result.printed.map(&line) : Likely.lines(result.printed, kind, &line)
        rows.each { @out.puts _1 }
      end
      # Written out first, so where both go to one place the count follows
      # the diagnostics it counts.
      @out.flush
      if result.stale.positive?
        @err.puts "sigfactory: #{Workspace::BASELINE} holds #{count(result.stale, "diagnostic")} that no longer #{result.stale == 1 ? "occurs" : "occur"}; run sigfactory baseline"
      end
      @err.puts summary(result, shelf: shelf) unless json
    end

    # Takes an app from nothing to its first check. Each step looks at what
    # is there and does only what is missing, so a second run writes
    # nothing and says so. A file sigfactory does not own is never changed.
    # It writes no rbs_collection.yaml and installs no collection: the
    # signatures of the gems come from the booted app. An app that has a
    # collection keeps it, and installing it stays the app's to do, since
    # that reaches the network and init does not.
    #: () -> Integer
    def init
      # Asked first, so a run in the wrong directory writes nothing there.
      if (reason = @workspace.unbootable)
        @err.puts "sigfactory: #{reason}"
        return 1
      end

      progress = InitProgress.new(@err, @workspace)
      progress.watch { prepare_project(progress) }
    end

    #: (InitProgress) -> Integer
    def prepare_project(progress)
      root = @workspace.root
      checked = Init::CHECKED.select { File.directory?(File.join(root, _1)) }
      wrote_steepfile = write_once(Init::STEEPFILE) { Init.steepfile(checked) }
      # A Steepfile whose text is still the one init writes before it adds
      # the libraries is one an init wrote and did not finish, as when the
      # app failed to boot: init finishes it. Any other one is the app's.
      unfinished = wrote_steepfile || File.read(File.join(root, Init::STEEPFILE)) == Init.steepfile(checked)
      project = open_project
      reads = project.reads?(SIGNATURE)
      @out.puts(
        if wrote_steepfile then "wrote #{Init::STEEPFILE}"
        elsif reads then "#{Init::STEEPFILE} is already there"
        else %(#{Init::STEEPFILE} reads no signature in #{Workspace::SIGNATURES}; add this line to a target: signature "#{Workspace::SIGNATURES}")
        end
      )
      # Only an app that has a collection of its own can miss it.
      missing = project.missing_collection
      @err.puts "sigfactory: #{missing}; run bundle exec rbs collection install, then sigfactory baseline" if missing

      @out.flush
      progress.stage = "reading declarations"
      before = @workspace.facts
      read_as(project, before)
      declared = declarations(project)
      @out.flush
      progress.stage = "reading app facts"
      facts = fresh_facts(project, declared)
      # The config is an input of the facts, and so are the standard
      # libraries they were read with. The facts are read again below, once
      # both are settled, so a first init boots the app twice and no more.
      @out.puts(write_once(Init::CONFIG) { Init.config(facts.unknown_attribute_types, plain: facts.read_from == "text", migration: @workspace.newest_migration&.then { _1 if _1 >= OldMigrations::TIME }) } ? "wrote #{Init::CONFIG}" : "#{Init::CONFIG} is already there")
      # Which standard libraries the app can call, and which it leans on
      # beyond what its collection locks, is known once the app is read. A
      # Steepfile sigfactory wrote just now is sigfactory's to finish, so
      # plain Steep reads what sigfactory reads. One the app had stays as it
      # is: sigfactory reads the libraries the app can call all the same,
      # and sigfactory untyped names the ones a collection leaves out.
      @out.flush
      progress.stage = "checking libraries"
      read_as(project, facts)
      libraries = missing.nil? ? (project.added_libraries | Signatures.standard_libraries(facts, declared)).sort : [] #: Array[String]
      # So are the directories it autoloads from beside app/ and lib/. One
      # that holds no Ruby file yet has nothing to check.
      autoloaded = Init.autoloaded(facts.inputs.patterns).select { |directory| Dir.glob("#{directory}/**/*.rb", base: root).any? }
      if unfinished && !(libraries.empty? && autoloaded.empty?)
        File.write(File.join(root, Init::STEEPFILE), Init.steepfile(checked + autoloaded, libraries))
        @out.puts "added library #{libraries.map(&:inspect).join(", ")} to #{Init::STEEPFILE}" unless libraries.empty?
        @out.puts "added check #{autoloaded.map(&:inspect).join(", ")} to #{Init::STEEPFILE}, since the app autoloads from there" unless autoloaded.empty?
        project = open_project
      elsif !project.added_libraries.empty?
        @out.puts "#{Init::STEEPFILE} does not name every standard library the app can call; sigfactory reads them all the same. " \
                  "For plain Steep, add this line to a target: library #{project.added_libraries.map(&:inspect).join(", ")}"
      end
      unread = autoloaded.reject { |directory| Dir.glob("#{directory}/**/*.rb", base: root).any? { project.reads?(_1) } }
      unless unread.empty?
        @out.puts "the app autoloads from #{unread.join(", ")}, which #{Init::STEEPFILE} does not check, so the methods there stay untyped. " \
                  "To read them, add this line to the target that checks app/: check #{unread.map(&:inspect).join(", ")}"
      end
      @out.flush
      progress.stage = "refreshing declarations and app facts"
      declared, facts = declared_facts(project)
      @out.puts(@workspace.facts == before ? "#{Workspace::FACTS} is up to date" : "wrote #{Workspace::FACTS} (#{count(facts.models.size, "model")})")
      @out.flush
      progress.stage = "generating signatures"
      sources = outlines(project, facts)
      touched, _, said = write_signatures(project, facts, declared, sources)
      said.each { @out.puts _1 }
      known, self_of, instance_of = Signatures.known(facts, declared, sources, @workspace.contracts, checking: true, written: -> { @workspace.route_parameters_text })
      project.implementing(known, self_of, instance_of)
      # The baseline holds what the next check finds, in the templates too.
      read_templates(project, facts)
      unsaved = unsaved_code(project, facts, files: ruby_texts(project))
      denied = denied_claims(declared, facts, sources)
      written = touched.count { File.file?(File.join(root, _1)) }
      removed = touched.size - written
      @out.puts(
        if touched.empty? then "#{Workspace::SIGNATURES} is up to date"
        else "wrote #{count(written, "file")} in #{Workspace::SIGNATURES}#{removed.positive? ? ", removed #{removed}" : ""}"
        end
      )

      @out.flush
      progress.stage = "checking the baseline"
      blocked = missing || (reads ? nil : "the Steepfile reads no signature in #{Workspace::SIGNATURES}")
      if blocked
        @out.puts "skipped #{Workspace::BASELINE}: #{blocked}; once that is fixed, run sigfactory baseline"
      elsif (shelf = @workspace.baseline)
        @out.puts "#{Workspace::BASELINE} is already there"
        result = shelf.apply(without_old_migrations(NilReads.new(diagnose(project, facts, denied, unsaved, [], untyped: true)).firsts))
        report(result, json: false, shelf: true, facts: facts)
        say_migrations(result.printed)
        say_types(project, facts)
      else
        _, result = shelve(project, facts, denied, unsaved)
        @out.puts "wrote #{Workspace::BASELINE}"
        report(result, json: false, shelf: true, facts: facts)
        say_migrations(result.printed)
        say_types(project, facts)
      end

      commit = [Init::STEEPFILE, Init::CONFIG, ".sigfactory/", "#{Workspace::SIGNATURES}/"]
      @out.puts
      @out.puts "Commit #{listed(commit.select { File.exist?(File.join(root, _1)) })}."
      @out.puts "From here, sigfactory check prints what is new since the baseline, and sigfactory unchecked lists the query calls sigfactory could not check."
      blocked ? 1 : 0
    end

    # What the text of a plain project does not settle, by the class or
    # module it is written in, or by its file at the top: no booted app
    # says what such code defines, as it does for an app's own code.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> Array[[String, Facts::Untyped]]
    def unsettled(project, facts)
      return [] unless facts.read_from == "text"

      project.checked_files.select { Project.ruby?(_1) }.sort.flat_map do |path|
        Outline.unsettled(text_of(path) || "", hooks: Workspace::HOOKS).map do |line, owner, subject, reason|
          [owner || path, Facts::Untyped.new(subject: "#{subject} (#{path}:#{line})", reason: reason, fix: nil, library: nil)]
        end
      end
    end

    # Writes a file of the app's when there is none, and says whether it
    # wrote.
    # @rbs path: String
    # @rbs &text: () -> String
    #: (String) { () -> String } -> bool
    def write_once(path, &text)
      full = File.join(@workspace.root, path)
      return false if File.exist?(full)

      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, text.call)
      true
    end

    # The text of a file of the app's, nil when there is none, or the one the
    # checker reads in its place (in_other_forms), so what is asked of the text
    # and what the checker says of it speak of one text.
    # @rbs path: String
    #: (String) -> String?
    def text_of(path)
      anew = @said_anew[path]
      return anew if anew

      page = @page_texts[path]
      return page if page

      full = File.join(@workspace.root, path)
      File.file?(full) ? Inputs.text(full) : nil
    end

    # @rbs items: Array[String]
    #: (Array[String]) -> String
    def listed(items)
      return items.join(" and ") if items.size < 3

      "#{items[0...-1].to_a.join(", ")}, and #{items.last}"
    end

    # The query calls sigfactory could not check and why, and how many of all
    # of them it checks.
    # @rbs paths: Array[String]
    # @rbs json: bool
    #: (Array[String], json: bool) -> Integer
    def unchecked(paths, json:)
      prepared = prepare(frozen: false) or return 2
      project, facts, = prepared
      wanted = scope(paths, project, facts) or return 2
      report = Unchecked.of(project.queries(wanted), facts)
      report.entries.each { @out.puts(json ? JSON.generate(_1.to_h) : _1.to_s) }
      @err.puts report.summary
      0
    end

    # Compare fresh decisions while keeping the signatures on disk intact.
    #: (json: bool, line_premises: bool) -> Integer
    def derived_report(json:, line_premises:)
      project, declared, facts, sources = open_app || (return 2)
      unless facts.infer_types
        @err.puts "sigfactory: assumed --derived needs Sigfactory.infer_types = true"
        return 2
      end
      write = -> { @workspace.holding_signatures { write_signatures(project, facts, declared, sources) } }
      if line_premises
        conditional = @workspace.with_line_premises { write.call }
      else
        write.call
      end
      rows = @workspace.core_observations
      unless rows
        @err.puts "sigfactory: no Core Ruby comparison was recorded"
        return 2
      end

      print_derived(rows, json:)
      print_derived(conditional, json:, conditional: true) if conditional
      0
    end

    #: (Array[CoreObservations::Row], json: bool, ?conditional: bool) -> void
    def print_derived(rows, json:, conditional: false)
      %w[ivar result].each do |rule|
        items = rows.select { _1.rule == rule }
        counts = items.map(&:reason).tally
        same = counts.fetch("same", 0)
        if json
          if conditional
            hypotheses = items.flat_map(&:hypotheses).uniq.sort
            decisions = items.map { _1.to_h.except(:hypotheses) }
            @out.puts JSON.generate(rule:, conditional: true, same:, total: items.size, counts:, hypotheses:, decisions:)
          else
            @out.puts JSON.generate(rule:, same:, total: items.size, counts:, decisions: items.map(&:to_h))
          end
          next
        end

        if conditional
          @out.puts "Conditional comparison assuming each listed line preserves types"
          items.flat_map(&:hypotheses).uniq.sort.each { |name| @out.puts "  #{name.dump}" }
        end
        @out.puts "#{rule}: #{same}/#{items.size} match under the Core Ruby translation and reach assumptions"
        counts.sort.each { |reason, size| @out.puts "  #{reason}: #{size}" }
        items.each do |row|
          if conditional
            @out.puts "  #{row.owner} #{row.name}: #{row.reason} (conditional)"
            next
          end
          given = row.hypotheses + row.sites
          premise = given.empty? ? "no named hypotheses" : given.join(", ")
          @out.puts "  #{row.owner} #{row.name}: #{row.reason} (#{premise})"
        end
      end
    end

    # What a check let pass on something it took for granted and cannot
    # show. First what the contracts sigfactory ships take for granted,
    # each with a method whose type the app gets from one, such as that a
    # controller runs inside a request. Then each read in a method of a
    # model that the check took to run on a saved record, as the check
    # would print it without that. Nothing fails on these: any method can be called on a record
    # from `new`, and most never are. Last, each call in a test on a value
    # that may be nil: the test raises there when it runs (TestNils).
    # @rbs paths: Array[String]
    # @rbs json: bool
    # Before those stand the types written by hand that meet a value with no
    # type (HandLines): there the writer alone says what it is.
    #: (Array[String], json: bool) -> Integer
    def assumed(paths, json:)
      prepared = prepare(frozen: false) or return 2
      project, facts, _, unsaved, declared, sources, decisions = prepared
      wanted = scope(paths, project, facts) or return 2
      written = written(project, facts, declared)
      contracts = Signatures.assumed(facts, declared, sources, @workspace.contracts, written:)
      contracts.each { |method, sentence| @out.puts(json ? JSON.generate({ method: method, assumed: sentence }) : "#{method}: #{sentence}") }
      columns = facts.models.sum { _1.attributes.size }
      unless columns.zero?
        method = "#{count(columns, "column")} of the app's tables"
        @out.puts(json ? JSON.generate({ method:, assumed: Signatures::COLUMNS_PREMISE }) : "#{method}: #{Signatures::COLUMNS_PREMISE}")
      end
      from_bodies = facts.infer_types ? [*decisions.methods, *decisions.variables, *decisions.parameters].count(&:type) : 0
      unless from_bodies.zero?
        method = "#{count(from_bodies, "type")} from the code of methods"
        @out.puts(json ? JSON.generate({ method:, assumed: ClosedWorld::OUTSIDE }) : "#{method}: #{ClosedWorld::OUTSIDE}")
        # Where the project may run code of its own that no text shows.
        @workspace.computed_files(project, facts).each { |path, line| @out.puts(json ? JSON.generate({ path:, line:, assumed: ClosedWorld::OUTSIDE }) : "#{path}:#{line}: #{ClosedWorld::OUTSIDE}") }
      end
      loose = facts.models.flat_map { |model| Signatures.loose_attributes(model).map { "#{model.name}##{_1.name}" } }
      (Signatures.memory_associations(written) | loose).sort.each { |method| @out.puts(json ? JSON.generate({ method:, assumed: KeptInMemory::PREMISE }) : "#{method}: #{KeptInMemory::PREMISE}") }
      named_sends(project, facts, declared, decisions, json:) if facts.infer_types
      read_from_bodies(project, decisions, json:) if facts.infer_types && !decisions.read.empty?
      callers = @workspace.typed_by_callers(facts, decisions)
      unless callers.empty?
        method = "#{count(callers.size, "parameter")} of public methods"
        @out.puts(json ? JSON.generate({ method:, assumed: Parameters::CLOSED_WORLD }) : "#{method}: #{Parameters::CLOSED_WORLD}")
      end
      unless facts.held_constants.empty?
        method = "#{count(facts.held_constants.size, "constant")} written with a literal"
        @out.puts(json ? JSON.generate({ method:, assumed: LiteralConstants::PREMISE }) : "#{method}: #{LiteralConstants::PREMISE}")
      end
      classed = decisions.interfaces.select { |each| each.asks.any? { _1.start_with?("::") } }
      asked = ClassChecks::Asked.new(classed.empty? ? {} : project.checked_files.select { Project.ruby?(_1) }.to_h { [_1, text_of(_1).to_s] })
      leaning = classed.select { asked.leans?(_1.path, _1.line, _1.parameter, _1.asks) }
      unless leaning.empty?
        method = "#{count(leaning.size, "parameter")} whose class a check with is_a? or nil? settles"
        @out.puts(json ? JSON.generate({ method:, assumed: ClassChecks::PREMISE }) : "#{method}: #{ClassChecks::PREMISE}")
      end
      locals = PartialLocals.types(decisions.parameters).each_value.sum(&:size)
      unless locals.zero?
        method = "#{count(locals, "local")} of partials"
        @out.puts(json ? JSON.generate({ method:, assumed: PartialLocals::PREMISE }) : "#{method}: #{PartialLocals::PREMISE}")
      end
      if facts.infer_types && decisions.methods.any? { _1.type == "void" }
        method = "a method written -> void"
        @out.puts(json ? JSON.generate({ method:, assumed: ControllerReach::PREMISE }) : "#{method}: #{ControllerReach::PREMISE}")
      end
      checked(project, facts, wanted, untyped: false)
      taken = taken_as_saved(project, facts, unsaved, wanted, project.diagnostics(wanted).map(&:first))
      hand = hand_lines(project, wanted)
      hand.select(&:alone?).each { @out.puts(json ? JSON.generate({ path: _1.path, line: _1.line, column: _1.column, type: _1.type, of: _1.subject, agree: _1.agree, open: _1.open, message: _1.message }) : "#{_1.path}:#{_1.line}:#{_1.column}: #{_1.message}") }
      (taken + @left_to_tests).each { @out.puts(json ? JSON.generate(_1.to_h) : "#{_1.path}:#{_1.line}:#{_1.column}: #{_1.message}") }
      @err.puts "#{count(contracts.size, "assumption")} of the types sigfactory ships" unless contracts.empty?
      @err.puts "#{count(hand.size, "type")} written by hand; #{hand.count(&:alone?)} of them stand on the writer alone at some place" unless hand.empty?
      @err.puts "#{count(taken.size, "read")} taken as #{taken.size == 1 ? "a read" : "reads"} of a saved record"
      @err.puts "#{count(@left_to_tests.size, "call")} that may be on nil left to the tests" unless @left_to_tests.empty?
      0
    end

    # @rbs json: bool
    # @rbs inputs: bool
    #: (json: bool, inputs: bool) -> Integer
    def premise_roots(json:, inputs:)
      report = PremiseRoots.new(@workspace.root)
      HandLines.claims(signature_texts).each { report.declare(_1) }
      # Keep the raw rows only on request. Re-running the two commands
      # separately can repeat a full round of leak analysis.
      assumed = [] #: Array[untyped]
      leaks = [] #: Array[untyped]
      checks = {} #: ScarpProject::reports
      commands = [%w[assumed --json]]
      commands << %w[assumed --leaks --json] unless signature_texts.empty?
      # Let the leak pass see the signatures prepared by assumed, then
      # restore the caller's files even if either pass fails.
      @workspace.holding_signatures do
        commands.each do |args|
          Tempfile.create("sigfactory-assumed") do |file|
            reader = CLI.new(stdout: file, stderr: @err, root: @workspace.root, contracts: @workspace.contracts)
            reader.round_checks = checks
            status = reader.run(args)
            reader.entry_checks.each { |claim, _| report.checked(claim) }
            return status unless status.zero?

            file.rewind
            file.each_line do |line|
              row = JSON.parse(line)
              report.add(row)
              (args.include?("--leaks") ? leaks : assumed) << row if inputs
            end
          end
        end
      end
      lines = report.lines(json:)
      if inputs
        @out.puts JSON.generate(assumed:, leaks:, roots: lines.map { JSON.parse(_1) })
      else
        lines.each { |line| @out.puts line }
      end
      0
    rescue PremiseRoots::Invalid => e
      @err.puts "sigfactory: #{e.message}"
      2
    end

    # The places where a type written by hand may be broken though all the
    # others hold, each at its line (Leaks). paths are signature files, and
    # choose what is printed: the rules still read the whole project.
    # @rbs paths: Array[String]
    # @rbs json: bool
    #: (Array[String], json: bool) -> Integer
    def leaks(paths, json:)
      # Reuse only raw checker responses under ScarpProject's existing
      # input key and byte limit. The rules still judge every written line.
      @round_checks ||= {} #: ScarpProject::reports
      texts = signature_texts
      return 0 if texts.empty?

      # What a check needs besides, the signatures and the interfaces, takes
      # most of its time and says nothing of a written line.
      project, declared, facts, sources = open_app || (return 2)
      unless facts.infer_types
        @err.puts "sigfactory: a leak is what the rules say of a written type, so it needs Sigfactory.infer_types = true in #{Init::CONFIG}"
        return 2
      end

      result = watched_leak_report(texts, project, declared, facts, sources, paths) or return 2
      claims, found, rounds, entries, checks = result
      unless paths.empty?
        claims = claims.select { paths.include?(_1.path) }
        found = found.select { paths.include?(_1.path) }
      end
      @entry_checks = entries.select { |claim, _| paths.empty? || paths.include?(claim.path) }
      callers = checks.count { |claim, _| paths.empty? || paths.include?(claim.path) }
      unless @entry_checks.empty? && callers.zero?
        @entry_checks.each { |claim, at| @err.puts "#{claim.subject} checked at entry (raises at runtime) at #{at}" }
        @err.puts "#{count(@entry_checks.size, "parameter")} checked at entry, #{count(callers, "argument")} checked at call sites"
      end
      if json
        found.each { @out.puts JSON.generate(_1.to_h) }
      else
        places = Leaks.places(found)
        places.each { |lines| @out.puts Leaks.describe_place(found, lines) }
        @err.puts "one line for each place, the place that most written types depend on first" unless places.empty?
      end
      open = found.map { [_1.path, _1.line, _1.subject] }.uniq.size
      @err.puts "#{count(claims.size, "type")} written by hand; #{open} with a leak, #{count(found.size, "leak")} at #{count(found.filter_map(&:at).uniq.size, "place")}; #{count(rounds, "round")}"
      0
    ensure
      @round_checks = nil
    end

    # A report takes as long as rbs does, and longer with many written
    # types, so it says where it is. It also says what happens to the
    # generated files meanwhile: a diff taken while it runs would show them
    # as changed.
    # @rbs paths: Array[String]
    #: (Hash[String, String], Project, Declarations, Facts, Array[Outline::Namespace], Array[String]) -> [Array[HandLines::Claim], Array[Leaks::Leak], Integer, Array[[HandLines::Claim, String]], Set[[HandLines::Claim, String]]]?
    def watched_leak_report(texts, project, declared, facts, sources, paths)
      progress = RbsProgress.new(@err, @workspace, command: "assumed --leaks")
      progress.notice("#{Workspace::SIGNATURES}/ changes while this runs and is put back at the end")
      @workspace.round_progress = progress
      result = nil #: [Array[HandLines::Claim], Array[Leaks::Leak], Integer, Array[[HandLines::Claim, String]], Set[[HandLines::Claim, String]]]?
      progress.watch do
        result = leak_report(texts, project, declared, facts, sources, wanted: paths, progress:)
        0
      end
      result
    ensure
      @workspace.round_progress = nil
    end

    # Both commands must judge the same written types with the same rules.
    #: (Hash[String, String], Project, Declarations, Facts, Array[Outline::Namespace], ?wanted: Array[String], ?progress: RbsProgress?) -> [Array[HandLines::Claim], Array[Leaks::Leak], Integer, Array[[HandLines::Claim, String]], Set[[HandLines::Claim, String]]]?
    def leak_report(texts, project, declared, facts, sources, wanted: [], progress: nil)
      judged = Declarations.read(@workspace.root, project.libraries(SIGNATURE), cache: File.join(@workspace.root, Workspace::CACHE), own: false)
      early = Leaks::Early.new(variables: [], openings: {})
      # A round can remove the last file under a namespace. Restore the
      # whole tree even when a later round fails.
      @workspace.holding_signatures { write_signatures(project, facts, declared, sources, judged:, early:) }
      answer = @workspace.judged or return nil
      progress&.stage = "judging the written types"
      claims, found, entries, checks = Leaks.of(texts, answer, early, files: -> { project.checked_files.select { Project.ruby?(_1) } }, wanted:) { text_of(_1) }
      [claims, found, answer.rounds, entries, checks]
    end

    # Use the generated signatures already on disk, without rerunning inference.
    # The checker sees the written types too. Even agreement may be circular,
    # so retain every selected claim, including those with no observed value.
    #: (Array[String], json: bool) -> Integer
    def preview_leaks(paths, json:)
      note = "Incomplete preview using existing signatures. No new inference or signature freshness check. Run assumed --leaks for the full report."
      @err.puts note
      texts = signature_texts
      selected = {} #: Hash[String, Set[Integer?]]
      paths.each do |path|
        file = texts.key?(path) ? path : path.sub(/:\d+\z/, "")
        return usage unless texts.key?(file)

        (selected[file] ||= Set.new) << (file == path ? nil : path.delete_prefix("#{file}:").to_i)
      end
      texts = texts.slice(*selected.keys) unless selected.empty?
      parsed = HandLines.sources(texts)
      claims = HandLines.claims(parsed, true)
      # Only an explicit line needs validation. A file can also be requested
      # in full, but that must not hide a bad line in the same request.
      starts = nil #: Set[[String, Integer]]?
      selected.each do |file, numbers|
        numbers.each do |number|
          next unless number
          positions = starts ||= claims.to_set { [_1.path, _1.line] } #: Set[[String, Integer]]
          next if positions.include?([file, number])

          @err.puts "No written type starts at #{file}:#{number}"
          return 2
        end
      end
      claims.select! do |claim|
        numbers = selected[claim.path]
        !numbers || numbers.include?(nil) || numbers.include?(claim.line)
      end
      lines = [] #: Array[HandLines::Line]
      unchecked = nil #: Array[String]?
      writers = {} #: Hash[[String, String], Array[String]]
      possible = {} #: Hash[String, Array[String]]
      unless claims.empty?
        project, declared, facts, sources = open_app || (return 2)
        saved = @workspace.kept_decisions(project, facts) if facts.infer_types
        # Never settle on a cache miss. The caller has explicitly asked for a
        # partial reading, and the missing decisions leave claims unverified.
        prepare_calls(project, facts, declared, sources, saved || Results::NONE)
        files = project.checked_files.select { Project.ruby?(_1) }
        possible = Leaks.possible_writers(claims, -> { files }) { text_of(_1) }
        if claims.any? { _1.kind == "store" && !_1.singleton }
          files.each do |file|
            source = text_of(file)
            next unless source && source.match?(/\battr_(?:writer|accessor)\b/)

            tree = Trees.of(source)
            next unless tree.success?

            reader = Outline::Reader.new(Workspace::HOOKS)
            reader.read(tree.value)
            reader.writer_sites.each { |owner, name, at| (writers[[owner, name]] ||= []) << "#{file}:#{at}" }
          end
        end
        project.exact_joins(true)
        # Check every file for coverage. Parameters and writers need
        # the arguments at call sites, including calls in other files.
        results = project.results(files)
        assignments = project.assignments(files)
        calls = claims.any? { _1.kind == "argument" || _1.kind == "writer" } ? project.calls(files) : [] #: Array[Parameters::Call]
        evidence = HandLines::Seen.new(results, assignments, calls) { text_of(_1) }
        lines = HandLines.observations(parsed, evidence)
        claims.map! do |claim|
          next claim unless claim.kind == "reader" || claim.kind == "writer"

          named = claim.with(subject: "#{claim.kind} #{claim.owner}#{claim.singleton ? "." : "#"}#{claim.name}")
          observation = HandLines.accessor_line(named, evidence)
          lines << observation if observation
          named
        end
        unchecked = project.unchecked_sources(files)
        unless unchecked.empty?
          warning = "Preview could not fully check #{count(unchecked.size, "Ruby file")}. Observations may be missing."
          @err.puts warning
          note = "#{note} #{warning}"
        end
      end
      seen = lines.to_h { [[_1.path, _1.line, _1.column, _1.type, _1.subject], _1] }
      rows = claims.map do |claim|
        observation = seen[[claim.path, claim.line, claim.column, claim.type, claim.subject]]
        sites = writers[["::#{claim.owner}", claim.name]] if claim.kind == "store" && !claim.singleton
        targets = possible[claim.name] if claim.kind == "writer" || (claim.kind == "argument" && claim.number == 0)
        { path: claim.path, line: claim.line, column: claim.column, subject: claim.subject, type: claim.type,
          status: "unverified", open: observation&.open, typed_places: observation&.agree, writer_sites: sites&.uniq, possible_calls: targets }
      end
      if json
        @out.puts JSON.generate(complete: false, notice: note, unchecked_files: unchecked, claims: rows)
      else
        @out.puts note
        unchecked&.each { |path| @out.puts "Unchecked: #{path}" }
        rows.each do |row|
          sites = row[:open]
          detail = Array === sites && !sites.empty? ? " (untyped at #{sites.join(", ")})" : ""
          writers_at = row[:writer_sites]
          detail += " (check writer at #{writers_at.join(", ")})" if Array === writers_at
          targets = row[:possible_calls]
          detail += " (possible writer calls at #{targets.join(", ")})" if Array === targets
          @out.puts "#{row[:path]}:#{row[:line]}:#{row[:column]}: unverified #{row[:subject]} (`#{row[:type]}`)#{detail}"
        end
      end
      0
    end

    # A written type belongs to no checked file, so only a run over the whole
    # project lists it.
    # @rbs project: Project
    # @rbs wanted: Array[String]
    #: (Project, Array[String]) -> Array[HandLines::Line]
    def hand_lines(project, wanted)
      texts = signature_texts
      return [] if texts.empty? || !wanted.empty?

      files = project.checked_files.select { Project.ruby?(_1) }
      project.exact_joins(true)
      HandLines.of(texts, project.results(files), project.assignments(files), project.calls(files)) { text_of(_1) }
    ensure
      project.exact_joins(false)
    end

    # What the types read from the bodies of methods take for granted
    # (Reading::Premises), with how many types and how many typed calls may
    # stand on each. As JSON a row names the types; which of them stand on one
    # premise shows once it is withdrawn.
    # @rbs project: Project
    # @rbs decisions: Results::Decisions
    # @rbs json: bool
    #: (Project, Results::Decisions, json: bool) -> void
    def read_from_bodies(project, decisions, json:)
      types = decisions.read.map { |owner, name, singleton| "#{owner}#{singleton ? "." : "#"}#{name}" }.sort
      calls = project.calls(project.checked_files.select { Project.ruby?(_1) }).count { |call| call.reached.any? { types.include?(_1) } }
      method = "#{count(types.size, "type")} read from the bodies of methods, which #{count(calls, "call")} #{calls == 1 ? "gets" : "get"}"
      @workspace.reading_premises.each do |premise|
        @out.puts(json ? JSON.generate({ method:, assumed: premise, types: }) : "#{method}: #{premise}")
      end
    end

    # Each send that counts for the names of the app's own callers. One that
    # may run any name could define any method, so each type from the code of
    # methods may stand on it: how many do shows once the premise is
    # withdrawn.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs decisions: Results::Decisions
    # @rbs json: bool
    #: (Project, Facts, Declarations, Results::Decisions, json: bool) -> void
    def named_sends(project, facts, declared, decisions, json:)
      places = @workspace.named_sends(project, project.checked_files, facts, declared)
      return if places.empty?

      places.each { |path, line| @out.puts(json ? JSON.generate({ path:, line:, assumed: GivenNames::PREMISE }) : "#{path}:#{line}: #{GivenNames::PREMISE}") }
      typed = [*decisions.methods, *decisions.variables, *decisions.parameters].count(&:type)
      @err.puts "#{count(places.size, "send")} read for the names that the app's callers pass; up to #{count(typed, "type")} from the code of methods may stand on #{places.size == 1 ? "it" : "them"}"
    end

    # How many places of the app's code have which kind of type, in the
    # signatures as they are on disk. With no files given it counts the
    # folders that the public page counts, so the two cannot say different
    # numbers of one app; what a setting has the check read beside them, such
    # as db/, is left out there. A file that is no whole Ruby is left out,
    # since the check names it.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs files: Array[String]
    #: (Project, Facts, Array[String]) -> Hash[Symbol, untyped]
    def types(project, facts, files)
      counted = own_files(project, facts, files)
      read = ->(path) { Inputs.text(File.join(@workspace.root, path)) } #: ^(String) -> String
      texts = counted.to_h { [_1, read.call(_1)] }.select { |_, text| Trees.of(text).success? }
      TypeBreakdown.new(texts).measure(Dir.glob("sig/**/*.rbs", base: @workspace.root).sort.map { read.call(_1) })
    end

    # The files those counts are over.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs files: Array[String]
    #: (Project, Facts, Array[String]) -> Array[String]
    def own_files(project, facts, files)
      folders = TypeBreakdown.folders(facts.inputs.patterns).map { "#{_1}/" }
      project.checked_files.select { |path| files.empty? ? path.end_with?(".rb") && path.start_with?(*folders) : files.include?(path) && Project.ruby?(path) }
    end

    # Ends a run with what is known of the app's values, since a count of
    # diagnostics alone says nothing of the places nobody checks. It goes to
    # stderr, as the count does.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs files: Array[String]
    #: (Project, Facts, ?Array[String]) -> void
    def say_types(project, facts, files = [])
      line = TypeBreakdown.line(types(project, facts, files)) or return
      @err.puts "sigfactory: #{line}"
    end

    # Type, call, and verification coverage over the checked files.
    # @rbs paths: Array[String]
    # @rbs json: bool
    # @rbs frozen: bool
    # @rbs evidence: String?
    #: (Array[String], json: bool, frozen: bool, evidence: String?) -> Integer
    def stats(paths, json:, frozen:, evidence:)
      prepared = prepare(frozen: frozen) or return 2
      project, facts, = prepared
      files = scope(paths, project, facts) or return 2
      wanted = paths.map { @workspace.relative(_1) }
      checked = project.checked_files.select { Project.ruby?(_1) }
      checked &= files unless files.empty?
      ruby_files = checked.to_h { [_1, text_of(_1) || ""] }
      rbs_texts = Dir.glob("sig/**/*.rbs", base: @workspace.root).sort.filter_map { text_of(_1) }
      type_cov = Stats.type_coverage(ruby_files, rbs_texts, hooks: Workspace::HOOKS)
      call_cov = Stats.call_coverage(project.call_files(checked))
      evidence_path = evidence ? File.expand_path(evidence, @workspace.root) : File.join(@workspace.root, Stats::EVIDENCE_PATH)
      app_name = File.basename(File.expand_path(@workspace.root))
      verified_cov = Stats.verified_coverage(
        evidence_path,
        app_name: app_name,
        app_revision: git(@workspace.root, "rev-parse", "HEAD"),
        app_root: git(@workspace.root, "rev-parse", "--show-prefix"),
        sigfactory_revision: own_revision(File.expand_path("../..", __dir__ || "."))
      )
      report = Stats::Report.new(type_coverage: type_cov, call_coverage: call_cov, verified_coverage: verified_cov, scope: wanted)
      types = types(project, facts, files)
      templates = facts.templates.count { files.empty? || files.include?(_1.path) }
      values = ValueCoverage.measure(project.values(own_files(project, facts, files)), templates: templates)
      if json
        @out.puts JSON.pretty_generate({ "scope" => wanted, "value_coverage" => values, "types" => TypeBreakdown.to_h(types) }.merge(Stats.to_h(report)))
      else
        @out.print ValueCoverage.table(values), TypeBreakdown.table(types), Stats.format_text(report)
      end
      0
    end

    # The commit of a sigfactory checkout, or nil for an installed gem. One
    # that sits inside another repository, as in an app's vendor/, would give
    # that repository's commit, which says nothing of the gem.
    # @rbs dir: String
    #: (String) -> String?
    def own_revision(dir)
      git(dir, "rev-parse", "HEAD") if git(dir, "rev-parse", "--show-prefix") == ""
    end

    # What a git command prints in a directory, or nil when it fails, as it
    # does outside a git checkout.
    # @rbs dir: String
    # @rbs *command: String
    #: (String, *String) -> String?
    def git(dir, *command)
      out, _err, status = Open3.capture3("git", "-C", dir, *command)
      status.success? ? out.chomp : nil
    rescue Errno::ENOENT
      nil
    end

    # Writes the texts the checker reads in place of the app's files into
    # the folder, as a rename tool reads them: templates.json lists each
    # template with the compiled Ruby file the handler made of it, whose
    # line N is the template's line N, or with the reason it has none, and
    # forwards the methods a view declares in place of its owner's
    # (helper_method), so a call that reaches one reaches those; it lists
    # under `noted` each Ruby file of the app that the checker reads with
    # notes (Implements and the notes of the check), with a digest of the
    # file and of the text, which keeps every line and column of the file
    # and adds comments, and an `end` to a def with `=` that takes one;
    # calls.json is the checker's calls over those
    # texts, read with the signatures check reads; and under `apart` the
    # calls that reach no controller, whatever they stand on
    # (Workspace#apart_calls), and the ones that stand on a record
    # (Workspace#record_calls). A tool that runs the
    # checker on the plain files reads none of the notes, so without the
    # noted texts it cannot see the calls only they resolve.
    # The templates command writes the compiled templates whatever
    # config/sigfactory.rb says; the checked command writes them only where
    # it turns them on, as check reads them. It reads the app again first,
    # so after a rename writes a file it is the command the tool runs to
    # write the texts again. It writes the folder whole, and refuses a
    # folder that holds something else.
    # @rbs dir: String
    # @rbs compiled: bool
    # @rbs frozen: bool
    #: (String, compiled: bool, ?frozen: bool) -> Integer
    def templates(dir, compiled:, frozen: false)
      folder = File.expand_path(dir, @workspace.root)
      root = File.expand_path(@workspace.root)
      if root == folder || root.start_with?("#{folder}/")
        @err.puts "sigfactory: #{dir} holds the app; name a folder of its own"
        return 2
      end
      if File.exist?(folder) && !(File.directory?(folder) && (Dir.empty?(folder) || File.file?(File.join(folder, Workspace::COMPILED))))
        @err.puts "sigfactory: #{dir} holds files that are not compiled templates; name an empty folder or one this command wrote"
        return 2
      end

      @workspace.replacing(folder)
      prepared = prepare(frozen:) or return 1
      project, facts, _, _, declared, sources = prepared
      reads = compiled || facts.check_templates ? Templates.read(facts, @workspace.contracts) : [] #: Array[Templates::Read]
      routes = compiled || facts.check_templates ? Templates.routes(facts) : [] #: Array[Templates::Read]
      listed_routes = compiled || facts.check_templates ? facts.routes : [] #: Array[Facts::Route]
      unseen = listed_routes.filter_map do |route|
        reason = route.reason or next
        { "path" => route.path, "line" => route.line, "controllers" => [route.controller], "reason" => reason }.compact
      end
      route_entries = routes.map { { "path" => _1.path, "compiled" => "#{_1.path}.rb" } }
      all = reads + routes
      project.templating(all)
      project = project.answering_results
      project.exact_joins(false)
      project.reread
      noted = noted_texts(project)
      checked = project.checked_files.select { Project.ruby?(_1) }
      as_written = {} #: Hash[String, String]
      raising, told = raising_on_nil(project, facts, declared, all.map(&:checked) + checked)
      (told & checked).each { |path| noted[path] ||= [project.source(path), project.source(path)] }
      paths = all.map(&:checked).sort + noted.keys.sort
      past_nil = raising.empty? ? [] : calls_for_renames(project, paths) #: Array[Hash[String, untyped]]
      project.signing(as_written)
      files = calls_for_renames(project, paths)
      files = files.each_with_index.map { |file, i| RenameCalls.past_nil(file, past_nil.fetch(i), raising) } unless past_nil.empty?
      within = @workspace.record_calls(ruby_texts(project), facts, Signatures::Writer.new(facts, declared, sources, @workspace.contracts, written: written(project, facts, declared))) do |names|
        # The reading with exact joins is the last one, and types less.
        rest = (checked - paths).select { project.source(_1).match?(names) }
        kept = all.to_h { [_1.checked, project.template_text(_1.checked)] } #: Hash[String, String]
        [files + project.call_files(rest), (noted.keys + rest).to_h { [_1, project.source(_1)] }.merge(kept)]
      end
      files.each { |file| file["path"] = File.join(NOTED, file.fetch("path")) if noted.key?(file.fetch("path")) }
      files.each { |file| file["path"] = file.fetch("path").delete_prefix(Templates::ROUTES) }
      files.sort_by! { _1.fetch("path") }
      listed = compiled || facts.check_templates ? Templates.viewed(facts, @workspace.contracts) : [] #: Array[Facts::Template]
      entries = listed.sort_by(&:path).map do |template|
        entry = { "path" => template.path, "handler" => template.handler, "default_render" => template.default_render } #: Hash[String, untyped]
        template.code ? entry.merge("compiled" => "#{template.path}.rb") : entry.merge("reason" => template.unread || "the handler gave no Ruby")
      end
      FileUtils.rm_rf(folder)
      FileUtils.mkdir_p(folder)
      # A tool running the checker on the plain files needs the same
      # libraries and test folders, even where the app never wrote them,
      # and every other Ruby file of the app, so that it sees every call.
      File.write(File.join(folder, "Steepfile"), project.steepfile_for_renames) unless compiled
      all.each do |read|
        path = File.join(folder, read.checked.delete_prefix(Templates::ROUTES))
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, project.template_text(read.checked))
      end
      noted_entries = noted.map do |path, (original, text)|
        written = File.join(folder, NOTED, path)
        FileUtils.mkdir_p(File.dirname(written))
        File.write(written, text)
        { "path" => path, "text" => File.join(NOTED, path), "original" => Digest::SHA256.hexdigest(original), "digest" => Digest::SHA256.hexdigest(text) }
      end
      writer = Signatures::Writer.new(facts, declared, sources, @workspace.contracts)
      forwards = writer.view_forwards
      apart = @workspace.apart_calls(ruby_texts(project), facts, writer, reads).merge("within" => within)
      manifest = { "version" => 1, "templates" => entries, "routes" => route_entries, "unsettled_routes" => unseen, "forwards" => forwards, "noted" => noted_entries, "apart" => apart }
      File.write(File.join(folder, Workspace::COMPILED), "#{JSON.pretty_generate(manifest)}\n")
      File.write(File.join(folder, Workspace::CALLS), "#{JSON.generate({ "version" => 1, "files" => files })}\n")
      @out.puts "wrote #{reads.size} compiled templates, #{entries.size - reads.size} unread, and #{count(noted.size, "noted file")} to #{dir}"
      0
    end

    # The calls of the files that a rename tool may take, as the two ways to
    # join types agree on them.
    # @rbs project: Project | ScarpProject
    # @rbs paths: Array[String]
    #: (Project | ScarpProject, Array[String]) -> Array[Hash[String, untyped]]
    def calls_for_renames(project, paths)
      project.exact_joins(false)
      usual = project.call_files(paths)
      project.exact_joins(true)
      exact = project.call_files(paths)
      usual.each_with_index.map { |file, i| RenameCalls.agreed(file, exact.fetch(i)) }
    end

    # Has the checker read that each call that raises on nil gives nothing
    # there, so a call on `Order | nil` has the type it has for the order. A
    # check has to report such a call, and a rename tool has to follow it.
    # Gives those names, and the paths with such a call. What is read behind
    # one may be another, so it asks again until nothing is new. Where that
    # takes too long, the checker reads the files as a check does. It also
    # has the checker read what the rounds held for `Current.user`.
    # @rbs project: Project | ScarpProject
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs paths: Array[String]
    #: (Project | ScarpProject, Facts, Declarations, Array[String]) -> [Set[String], Array[String]]
    def raising_on_nil(project, facts, declared, paths)
      names = Set.new #: Set[String]
      told = Set.new #: Set[String]
      home = Dir.glob("#{Workspace::SIGNATURES}/*.rbs", base: @workspace.root).min or return [names, []]
      raises = @workspace.nil_calls_for_renames(facts, declared, ruby_texts(project), project) or return [names, []]
      current = @workspace.current_signatures(project, facts)
      project.signing(current)
      text = current.fetch(home) { File.read(File.join(@workspace.root, home), encoding: "UTF-8") }
      # A name that a reading found on nil alone stays out, or it would come
      # back with the next one.
      taken = Set.new #: Set[String]
      NIL_READINGS.times do
        calls = project.calls(paths)
        taken.merge(raises.taken(calls))
        refused = calls.select { |call| NilCalls.refused([call]).any? { raises.raises?(_1) } }
        told.merge(refused.map(&:path))
        kept = (names | refused.map(&:name)) - taken
        return [names, told.to_a.sort] if kept == names

        names = kept
        signed = current.dup
        signed[home] = "#{text}\n#{NilCalls.signature(names)}" unless names.empty?
        project.signing(signed)
      end
      read_as_written = {} #: Hash[String, String]
      project.signing(read_as_written)
      [Set.new, []]
    end

    # How many readings at the most find the calls that raise on nil: each
    # one reads one call further along a chain of them.
    NIL_READINGS = 6 #: Integer

    # The folder of the noted texts, in the folder the templates command
    # writes.
    NOTED = "noted" #: String

    # Each checked Ruby file whose text the checker reads with notes, with
    # the file as it is and that text.
    # @rbs project: Project
    #: (Project) -> Hash[String, [String, String]]
    def noted_texts(project)
      noted = {} #: Hash[String, [String, String]]
      project.checked_files.select { Project.ruby?(_1) }.each do |path|
        original = File.read(File.join(@workspace.root, path), encoding: "UTF-8")
        text = project.source(path)
        noted[path] = [original, text] unless text == original
      end
      noted

    end

    # Hands the checker the app's templates and routes, each compiled to
    # Ruby, unless config/sigfactory.rb turns them off.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> void
    def read_templates(project, facts)
      project.templating(Templates.read(facts, @workspace.contracts) + Templates.routes(facts)) if facts.check_templates
    end

    # The project with what the app and its own signature files say, or nil,
    # with the reason printed, where the checker cannot read it.
    #: () -> [Project, Declarations, Facts, Array[Outline::Namespace]]?
    def open_app
      project = open_project
      # Without the collection no Rails signature loads, and the checker
      # stops on every file without saying why.
      if (missing = project.missing_collection)
        @err.puts "sigfactory: #{missing}; run bundle exec rbs collection install"
        return nil
      end
      declared, facts = declared_facts(project)
      [project, declared, facts, outlines(project, facts)]
    end

    # The project, the facts its signatures were written from, and what
    # the app's own signature files claim that the app denies, and the
    # lines of the code that runs before a model's row is written, which
    # the project then reads as such, with what the rounds decided. The
    # facts are a cache: the ones on disk where they are fresh, and
    # otherwise the app's, read again. The signatures are brought up to
    # date, or, when frozen, only held to what the run would write. nil when
    # frozen and they differ.
    # @rbs frozen: bool
    #: (frozen: bool) -> [Project, Facts, Array[Diagnostic], Array[Unsaved::Note], Declarations, Array[Outline::Namespace], Results::Decisions]?
    def prepare(frozen:)
      project, declared, facts, sources = open_app || (return nil)
      if frozen
        decisions, stale = held_signatures(project, facts, declared, sources)
        if stale
          # The app may answer otherwise on another Ruby or in another
          # environment, and then a run of rbs elsewhere changes nothing.
          place = "Ruby #{Inputs::RUBY}#{", RAILS_ENV #{@workspace.environment}" unless @workspace.plain?}"
          @err.puts "sigfactory: #{stale} is not what sigfactory rbs writes here (#{place}); run sigfactory rbs and commit #{Workspace::SIGNATURES}/"
          return nil
        end
      else
        _, decisions, = write_signatures(project, facts, declared, sources)
      end
      unsaved = prepare_calls(project, facts, declared, sources, decisions)
      [project, facts, denied_claims(declared, facts, sources), unsaved, declared, sources, decisions]
    end

    # A signature diff needs this checker pass only if callers can see a new result.
    #: (Project, Facts, Declarations, Array[Outline::Namespace], Results::Decisions) -> Array[Unsaved::Note]
    def prepare_calls(project, facts, declared, sources, decisions)
      # A method the rounds decide pure, such as a delegate to a reader,
      # is written pure, and changes nothing. One that is pure by its body
      # is not among the readers whose changes ChangedReads names.
      @decisions = decisions
      project.lending(decisions.parameters)
      steady, others = decisions.methods.reject(&:singleton).partition(&:steady)
      @pure_results = others.select { _1.pure && _1.type }.map { "#{_1.owner}##{_1.name}" }
      @steady_results = steady.to_h { ["#{_1.owner}##{_1.name}", _1.pure] }
      known, self_of, instance_of = Signatures.known(facts, declared, sources, @workspace.contracts, checking: true, written: -> { @workspace.route_parameters_text })
      project.implementing(known, self_of, instance_of)
      read_templates(project, facts)
      note_code(project, facts, declared, sources, decisions)
    end

    # Gives the project what sigfactory writes into the code for the
    # checker, and returns the lines of the code that runs before a row is
    # written.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    # @rbs decisions: Results::Decisions
    #: (Project, Facts, Declarations, Array[Outline::Namespace], Results::Decisions) -> Array[Unsaved::Note]
    def note_code(project, facts, declared, sources, decisions)
      # All notes describe the same texts. Read them again for the next pass.
      files = ruby_texts(project)
      unsaved = unsaved_code(project, facts, files:)
      guarded, = guarded_code(project, facts, declared, sources, unsaved, files:)
      mixed_code(project, facts, declared, sources, checked: files)
      held_code(project, facts, decisions, unsaved, guarded, declared, sources, files:)
      project.view_locals(ViewVariables.nilable(decisions.variables), @held || {}, @loaded || {}, passed: PartialLocals.types(decisions.parameters))
      unsaved
    end

    # Give the checker a narrower type only where it holds for every
    # read in the def. Other annotations keep their lines.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs decisions: Results::Decisions
    # @rbs unsaved: Array[Unsaved::Note]
    # @rbs guarded: Array[Guards::Note]
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    #: (Project, Facts, Results::Decisions, Array[Unsaved::Note], Array[Guards::Note], Declarations, Array[Outline::Namespace], files: Hash[String, String]) -> void
    def held_code(project, facts, decisions, unsaved, guarded, declared, sources, files:)
      held, made, noted = held_lines(project, facts, decisions, taken_lines(unsaved, guarded), declared, sources, files:)
      return if noted.nil?

      variables = typed_variables(decisions)
      others = @workspace.other_texts(files.keys + facts.templates.map(&:path))
      @held = held
      @built = made
      roomless = @roomless || []
      single = @single || {}
      project.held_at(held)
      @own_reads = reads = OwnReaders.edits(files, others, variables.filter_map { |owner, name, type| [owner, name] if Results.arms(type).include?("nil") || type.end_with?("?") })
      lines = held.flat_map { |path, rows| rows.map { |line, note| [path, note.first, line] } }.group_by { [_1[0], _1[1]] }.transform_values { |rows| rows.map { _1[2] } } #: Hash[[String, String], Array[Integer]]
      BuiltValues.edits(files, variables.select { |owner, name,| made.include?([owner, name]) }, lines).each { |path, places| reads[path] = (reads.fetch(path, []) + places).uniq }
      single.each { |(path, name), offsets| reads[path] = (reads.fetch(path, []) + BuiltValues.at(files.fetch(path), name, offsets)).uniq if offsets.any? }
      roomless.group_by(&:path).each { |path, rows| reads[path] = (reads.fetch(path, []) + BuiltValues.guarded(files.fetch(path), rows)).uniq }
      return if reads.empty?

      @own_texts = files.slice(*reads.keys)
      @held_with_reads = noted.call(files.merge(reads.to_h { |path, places| [path, LiteralShapes.new(files.fetch(path), [], FilteredReaders::NO_QUERIES, Set.new, places).written || files.fetch(path)] }))
    end

    # The lines that hold another note.
    # @rbs unsaved: Array[Unsaved::Note]
    # @rbs guarded: Array[Guards::Note]
    #: (Array[Unsaved::Note], Array[Guards::Note]) -> Hash[String, Set[Integer]]
    def taken_lines(unsaved, guarded)
      places = unsaved.map { [_1.path, _1.line] } + guarded.map { [_1.path, _1.line] } #: Array[[String, Integer]]
      places.group_by(&:first).transform_values { |rows| rows.to_set(&:last) }
    end

    # @rbs decisions: Results::Decisions
    #: (Results::Decisions) -> Array[[String, String, String]]
    def typed_variables(decisions)
      decisions.variables.filter_map { |variable| (type = variable.type) && [variable.owner, variable.name, type] }
    end

    # The notes of Guarded under the types of the decisions, by path and
    # line, the variables whose nil no `new` leaves, and what gives the notes
    # of other texts. The project has the signatures of the decisions.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs decisions: Results::Decisions
    # @rbs taken: Hash[String, Set[Integer]]
    # @rbs typing: bool -- whether types will stand on the notes
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    #: (Project, Facts, Results::Decisions, Hash[String, Set[Integer]], Declarations, Array[Outline::Namespace], ?typing: bool, ?files: Hash[String, String]?) -> [Hash[String, Hash[Integer, [String, String]]], Set[[String, String]], (^(Hash[String, String]) -> Hash[String, Hash[Integer, [String, String]]])?]
    def held_lines(project, facts, decisions, taken, declared, sources, typing: false, files: nil)
      variables = typed_variables(decisions)
      variables += declared.optional_variables unless typing
      return [{}, Set.new, nil] if variables.empty?

      files ||= ruby_texts(project)
      seen, written, writes, truths = guard_starts(project, facts, declared, sources, files)
      made = built(facts, files, variables, written)
      others = @workspace.other_texts(files.keys + facts.templates.map(&:path))
      others = others.merge(facts.templates.filter_map { |one| (code = one.code) && [one.path, code] }.to_h) if typing
      replaced = @workspace.replaced_halts(files, facts)
      writer = Signatures.reading(facts, declared, sources, @workspace.contracts)
      # A def at the top of a script, as `def announcing` in bin/release, is a
      # method of Object that no library knows of.
      object = facts.namespace("Object")&.defined_methods.to_a.to_set(&:name)
      above = lambda do |controller, name|
        owner = controller.delete_prefix("::")
        # Rails and Ruby ask an object whether it has one of ForeignDefs::ASKED,
        # though no library defines it on a controller.
        object.include?(name) || ForeignDefs::ASKED.include?(name) || declared.answers?("Object", :instance, name) || writer.library_above?(owner, false, name, but: ["Object"]) || writer.replaces?(owner, false, name, but: ["Object"])
      end #: ^(String, String) -> bool
      noted = lambda do |texts|
        notes = Guarded.notes(texts, facts.controllers, variables, taken:, seen:, written:, writes:, truths:, built: made, others:, replaced:, typing:, replaceable: @workspace.replaceable, made: @workspace.made_elsewhere(files, facts), published: facts.read_from == "text", ways_known: (->(owner, name, variable) { @workspace.ways_known?(owner, name, variable) } if typing), pages: @workspace.pages(files, facts, decisions.variables), above:, raising: @workspace.raising(facts, declared, files, others, project), sets: @workspace.named_sets(files, facts, typing:), hosts: ForeignDefs.hosts(facts.controllers.map(&:name)) { |name| facts.namespace(name)&.superclass },
                                             framed: -> { @workspace.frame_writer(texts, facts) }, roomless: (@roomless = [] unless typing), single: (@single = {} unless typing), loaded: (@loaded = {} unless typing))
        notes.group_by(&:path).transform_values { |rows| rows.to_h { [_1.line, [_1.name, _1.type]] } }
      end #: ^(Hash[String, String]) -> Hash[String, Hash[Integer, [String, String]]]
      held = noted.call(files)
      return [held, made, noted] if typing

      # A write may hold a value only where an earlier note stands, as
      # `User.find(@user.id)` gives a user once @user is known to hold one.
      # Each pass stands on the notes of the pass before it alone.
      nilable = variables.filter_map { |_, name, type| name if Results.arms(type).include?("nil") || type.end_with?("?") }.to_set
      NOTE_PASSES.times do
        asked = writes.select { nilable.include?(_1.name) && held.key?(_1.path) && _1.type != "nil" && !written.include?([_1.path, _1.line, _1.name]) }.map(&:path).uniq
        break if asked.empty?

        project.held_at(held)
        again = project.answering_results.assignments(asked)
        project.reread
        more = written | valued(again)
        break if more == written

        written = more
        writes = writes.reject { asked.include?(_1.path) } + again
        made = built(facts, files, variables, written)
        held = noted.call(files)
      end
      [held, made, noted]
    end

    # How often the writes that stand under a note are asked for again.
    NOTE_PASSES = 2 #: Integer

    # The writes whose every value the checker typed as one that is there.
    # @rbs assignments: Array[Results::Assignment]
    #: (Array[Results::Assignment]) -> Set[[String, Integer, String]]
    def valued(assignments)
      places = assignments.group_by { [_1.path, _1.line, _1.name] }.select { |_, rows| rows.all? { holds_value?(_1.type) } }.keys.to_set #: Set[[String, Integer, String]]
      places
    end

    # The variables whose type holds a nil only for an object that no `new`
    # made: initialize writes each before any read, and the checker typed
    # every value written to it without nil.
    # @rbs facts: Facts
    # @rbs files: Hash[String, String]
    # @rbs variables: Array[[String, String, String]]
    # @rbs written: Set[[String, Integer, String]]
    #: (Facts, Hash[String, String], Array[[String, String, String]], Set[[String, Integer, String]]) -> Set[[String, String]]
    def built(facts, files, variables, written)
      # A false is a value that the read would leave out with the nil.
      maybe = variables.filter_map { |owner, name, type| [owner, name] if (arms = Results.arms(type)).include?("nil") && !arms.intersect?(%w[bool false untyped]) } #: Array[[String, String]]
      return Set.new if maybe.empty?

      writers = files.each_value.flat_map { Outline.attribute_writers(_1, hooks: Workspace::HOOKS) }
      places = Assigned.built(files, writers:, models: facts.models.map(&:name), templates: facts.templates, library: @workspace.library(facts, files.keys))
      maybe.select do |owner, name|
        at = places[[owner, name]] or next false
        at.all? { |path, line| written.include?([path, line, name]) }
      end.to_set
    end

    # What lets a def start guarded beside what the text says: the public
    # methods that only calls on self the checker resolved can reach, and
    # the writes of an instance variable whose value the checker typed
    # without nil. Both come from one more read of the checked files; the
    # project reads them again before the check.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    # @rbs files: Hash[String, String]
    #: (Project, Facts, Declarations, Array[Outline::Namespace], Hash[String, String]) -> [Set[[String, Symbol]], Set[[String, Integer, String]], Array[Results::Assignment], Set[[String, Integer, Integer, String]]]
    def guard_starts(project, facts, declared, sources, files)
      paths = files.keys
      answering = project.answering_results
      assignments = answering.assignments(paths)
      calls = project.calls(paths)
      # Only a file with an `and` or an `or` reads what a condition makes of
      # a call's value.
      truths = project.true_calls(files.select { |_, text| text.match?(/\b(?:and|or)\b|&&|\|\|/) }.keys)
      # The calls of a file the checker gave no answer for are not among
      # the calls, so the file counts as one the check does not read.
      failed = answering.failed.merge(project.failed).select { |path, _| files.key?(path) }
      @unanswered.merge!(answering.failed.select { |path, _| files.key?(path) }) unless answering.equal?(project)
      project.reread
      written = valued(assignments)
      # The name that a test gives `expects`, or `only:` gives a callback,
      # runs nothing, as the rounds read it (DataNames).
      names = files.flat_map { |path, text| Parameters.names_in(path, text, data: true) }
      names = DataNames.settled(names, DataNames.lost(names, @workspace.other_texts(files.keys + facts.templates.map(&:path)).merge(files)))
      [Parameters.seen(own_publics(facts, declared, sources), calls, names, unread_names(files.keys.to_set - failed.keys)), written, assignments, truths]
    end

    # The public methods of the app's own that guard_starts asks about. A
    # run asks for them at each check of the interfaces with the same
    # facts, and a writer reads all of these to say it.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    #: (Facts, Declarations, Array[Outline::Namespace]) -> Array[Parameters::Method]
    def own_publics(facts, declared, sources)
      from = [facts, declared, sources, @workspace.contracts] #: [Facts, Declarations, Array[Outline::Namespace], Array[Contracts::Contract]]
      held = @publics
      return held.last if held && held.first.zip(from).all? { |one, other| one.equal?(other) }

      Signatures.own_publics(facts, declared, sources, @workspace.contracts).tap { @publics = [from, _1] }
    end

    # What sigfactory could not take from a file Steep raised on.
    # @rbs path: String
    # @rbs raised: String
    #: (String, String) -> String
    def unanswered(path, raised)
      "#{raised} on #{path}, so sigfactory took no type, write, or call from it"
    end

    # The types of a written value that may hold no value, or say nothing
    # of it.
    HOLLOW = %w[nil untyped top void bot].freeze #: Array[String]

    # The names in the app's files that may call one of its methods and that
    # the check does not read: templates, tests, scripts, and tasks. Each
    # with the first file that holds it.
    # @rbs checked: Set[String]
    #: (Set[String]) -> Hash[String, String]
    def unread_names(checked)
      found = {} #: Hash[String, String]
      others = @workspace.other_texts(checked.to_a)
      DataNames.blanked(others, @workspace.other_texts([])).each { |path, text| text.scan(/[a-z_][a-zA-Z0-9_]*[?!]?/) { |word| found[word.to_s] ||= path } }
      found
    end

    # The defs of the app's controllers that every way in reaches only
    # after a library's guard that stands in the app, as Devise's
    # `authenticate_user!` with `current_user`. The project gets a note
    # there: self is the controller and the guard's interface, so the
    # reader has no nil in that def. Also why a callback of the app's own
    # that a controller runs does not guard.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    # @rbs unsaved: Array[Unsaved::Note]
    #: (Project, Facts, Declarations, Array[Outline::Namespace], Array[Unsaved::Note], ?reads: Array[Guards::Refusal], ?files: Hash[String, String]?) -> [Array[Guards::Note], Array[Guards::Refusal]]
    def guarded_code(project, facts, declared, sources, unsaved, reads: [], files: nil)
      notes, refusals = guard_notes(project, facts, declared, sources, unsaved, reads:, files:)
      project.guarded_at(notes.group_by(&:path).transform_values { |rows| rows.to_h { [_1.line, _1.type] } })
      [notes, refusals]
    end

    # The notes of the library's guards and what does not guard, with nothing
    # told to the project.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    # @rbs unsaved: Array[Unsaved::Note]
    #: (Project, Facts, Declarations, Array[Outline::Namespace], Array[Unsaved::Note], ?reads: Array[Guards::Refusal], ?files: Hash[String, String]?) -> [Array[Guards::Note], Array[Guards::Refusal]]
    def guard_notes(project, facts, declared, sources, unsaved, reads: [], files: nil)
      guards = Signatures.guards(facts, declared, sources, @workspace.contracts, written: written(project, facts, declared))
      @guards = guards
      return [[], []] if guards.empty?

      taken = unsaved.group_by(&:path).transform_values { |rows| rows.to_set(&:line) } #: Hash[String, Set[Integer]]
      files ||= ruby_texts(project)
      Guards.notes(files, facts.controllers, guards, taken:, reads:, others: @workspace.other_texts(files.keys + facts.templates.map(&:path)),
                                                                     replaced: @workspace.replaced_halts(files, facts))
    end

    # The defs of a view helper that a class includes too, as a controller
    # that includes ApplicationHelper. The project gets a note there: self
    # is the view where only views reach the def, else a union of the view
    # and those classes.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    #: (Project, Facts, Declarations, Array[Outline::Namespace], checked: Hash[String, String]) -> Array[HelperSelf::Note]
    def mixed_code(project, facts, declared, sources, checked:)
      # A group of a spec that only the rounds read holds the helper it tests,
      # and no signature that a check reads names that class.
      silent = project.only_read
      sources = @workspace.outlines(facts, project.checked_files.reject { silent.include?(_1) }) unless silent.empty?
      types = Signatures.module_selves(facts, declared, sources, @workspace.contracts)
      mixed = checked.each_value.flat_map { Outline.mixed_at_top(_1, %w[include extend prepend]) }
      types = Signatures.mixed_selves(facts, declared, sources, @workspace.contracts, mixed).merge(types)
      project.modules_at(checked.transform_values { ModuleSelf.notes(_1, types) }.reject { |_, notes| notes.empty? })
      modules, known = Signatures.mixed_helpers(facts, declared, sources, @workspace.contracts)
      tests = checked.select { |path, _| TestHelperSelf.test?(path) }
      if modules.empty?
        project.mixed_at(by_line(test_helper_code(facts, declared, sources, tests, checked)))
        return []
      end

      read, unread = facts.templates.partition(&:code)
      texts = HelperSelf::Texts.new(
        checked:, others: @workspace.other_texts(checked.keys + facts.templates.map(&:path)),
        views: read.to_h { [_1.path, _1.code.to_s] }, unread: unread.filter_map { text_of(_1.path) }
      )
      views = facts.namespaces.select { _1.kind == "module" && _1.self_type == Signatures::VIEW }.to_set(&:name)
      notes = HelperSelf.notes(modules, texts, facts.routes, views, known)
      project.mixed_at(by_line(notes + test_helper_code(facts, declared, sources, tests, checked)))
      notes
    end

    # The defs of a module that the tests define and mix into their classes,
    # each with what the classes of its callers have in common.
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    # @rbs tests: Hash[String, String]
    # @rbs checked: Hash[String, String]
    #: (Facts, Declarations, Array[Outline::Namespace], Hash[String, String], Hash[String, String]) -> Array[TestHelperSelf::Note]
    def test_helper_code(facts, declared, sources, tests, checked)
      return [] if tests.empty?

      others = checked.except(*tests.keys).values + @workspace.other_texts(checked.keys).values
      @test_classes = known = Signatures.test_helpers(facts, declared, sources, @workspace.contracts)
      TestHelperSelf.notes(tests, others, known)
    end

    # The types of self that the notes give, by path and line.
    # @rbs notes: Array[HelperSelf::Note | TestHelperSelf::Note]
    #: (Array[HelperSelf::Note | TestHelperSelf::Note]) -> Hash[String, Hash[Integer, String]]
    def by_line(notes) = notes.group_by(&:path).transform_values { |rows| rows.to_h { [_1.line, _1.type] } }

    # The defs and blocks of the checked code that run before a model's row
    # is written, each where its opening line can take a note. The project
    # gets those lines, so the checker reads self there as a record that
    # may not be saved. Code that can take no note stays a saved record's,
    # as all of it was before, and is not among the answer.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts, files: Hash[String, String]) -> Array[Unsaved::Note]
    def unsaved_code(project, facts, files:)
      notes, = Unsaved.notes(files, Unsaved.reached(files, facts.models))
      project.unsaved_at(noted(notes))
      notes
    end

    # The diagnostics that a check gives only when every method of a model
    # that can take a note is read as code before the write, and not just
    # the ones that Rails runs there: what the check let pass by taking
    # those methods to run on a saved record. checked is what the check
    # gave for the same paths. A diagnostic counts when it sits in such a
    # method at a place where the check had none of its kind, so one that
    # only names the type of self in other words does not.
    #
    # The project reads the code as the check did again once this is done.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs unsaved: Array[Unsaved::Note]
    # @rbs paths: Array[String]
    # @rbs checked: Array[Diagnostic]
    #: (Project, Facts, Array[Unsaved::Note], Array[String], Array[Diagnostic]) -> Array[Diagnostic]
    def taken_as_saved(project, facts, unsaved, paths, checked)
      files = ruby_texts(project)
      notes, = Unsaved.notes(files, Unsaved.taken(files, facts.models, unsaved.map(&:reached)))
      return [] if notes.empty?

      methods = notes.map(&:reached)
      seen = checked.to_set { [_1.path, _1.line, _1.column, _1.id] }
      project.unsaved_at(noted(unsaved + notes))
      found = project.diagnostics(paths).filter_map do |diagnostic, call|
        next if seen.include?([diagnostic.path, diagnostic.line, diagnostic.column, diagnostic.id])

        method = Unsaved.around(diagnostic.path, diagnostic.line, methods) or next
        read = call ? Diagnosis.rewrite(diagnostic, call, facts, method) : diagnostic
        read.with(message: Diagnosis.saved(read.message))
      end
      project.unsaved_at(noted(unsaved))
      return found if found.empty?

      # One that the checker gives with none of these notes too went for
      # another reason, as a condition of the callback that rules its nil out.
      plain = project.diagnostics(paths).to_set { |one, _| [one.path, one.line, one.column, one.id] }
      found.reject { plain.include?([_1.path, _1.line, _1.column, _1.id]) }
    end

    # The app's checked Ruby files by path, each with its text. A file that
    # only the rounds read, such as a test, is no part of what a check says
    # of the app's code: what it defines, it defines in no app. every takes
    # those in too.
    # @rbs project: Project
    # @rbs every: bool
    #: (Project, ?every: bool) -> Hash[String, String]
    def ruby_texts(project, every: false)
      silent = every ? Set.new : project.only_read #: Set[String]
      @workspace.by_own_names((project.checked_files.select { Project.ruby?(_1) && !silent.include?(_1) } + @page_texts.keys).to_h { [_1, text_of(_1) || ""] }, lists: false)
    end

    # What the project takes of the notes: by path, each line with the type
    # of its model's record when that may not be saved.
    # @rbs notes: Array[Unsaved::Note]
    #: (Array[Unsaved::Note]) -> Hash[String, Hash[Integer, String]]
    def noted(notes)
      notes.group_by(&:path).transform_values { |rows| rows.to_h { [_1.line, Signatures.unsaved(_1.owner.delete_prefix("::"))] } }
    end

    # What the app's own signature files claim that the booted app denies,
    # as diagnostics with no kind, so the shelf can hold them. A name the
    # signatures write resolves as Steep resolves it, through sigfactory's
    # signatures too: those declare the facts' classes and modules and the
    # outlines'.
    # @rbs declared: Declarations
    # @rbs facts: Facts
    # @rbs sources: Array[Outline::Namespace]
    #: (Declarations, Facts, Array[Outline::Namespace]) -> Array[Diagnostic]
    def denied_claims(declared, facts, sources)
      known = Set.new([*facts.namespaces.map(&:name), *facts.models.map(&:name), *sources.map(&:name)])
      claims = declared.claims(->(name) { known.include?(name) })
      found = facts.read_from == "text" ? undefined_claims(declared, claims) : FalseSignatures.of(claims, facts.answers, sources.map(&:name))
      found.map do |finding|
        at = finding.at
        Diagnostic.new(path: at.path, line: at.line, column: at.column, severity: "error", id: FalseSignatures::ID,
                       message: finding.message, model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
      end
    end

    # The claims of a gem's own signature files that nothing in the gem
    # defines. A method that only a test or a tool of the repository
    # defines is none that the gem has, and an extension's methods are in
    # no Ruby text.
    # @rbs declared: Declarations
    # @rbs claims: FalseSignatures::Claims
    #: (Declarations, FalseSignatures::Claims) -> Array[FalseSignatures::Finding]
    def undefined_claims(declared, claims)
      return [] if claims.methods.empty? || @workspace.extension?

      texts = @workspace.other_texts([]).select { |path, _| path.match?(%r{\A(?:lib|app|exe|bin)/}) }
      UndefinedClaims.new(texts) do |method|
        %w[Object Kernel BasicObject Module Class].any? { |name| declared.member?(name, :instance, method) }
      end.of(claims.methods)
    end

    # Every diagnostic of the files, each rewritten in the model's words
    # when the facts explain it, and what the app denies of the signature
    # files among them. With untyped, each call Steep could not check for
    # an untyped receiver too: the shelf holds their number per file and
    # method, so new code cannot add one unseen. Without a shelf they are
    # left out, because an app starts with hundreds. unsaved is the code
    # that the project reads as running before a row is written.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs denied: Array[Diagnostic]
    # @rbs unsaved: Array[Unsaved::Note]
    # @rbs paths: Array[String]
    # @rbs untyped: bool
    #: (Project, Facts, Array[Diagnostic], Array[Unsaved::Note], Array[String], untyped: bool) -> Array[Diagnostic]
    def diagnose(project, facts, denied, unsaved, paths, untyped:)
      silent = paths.empty? ? project.only_read : Set.new #: Set[String]
      checked = checked(project, facts, paths, untyped: untyped)
      explained(project, checked, facts, denied + changed_reads(project, facts, paths).reject { silent.include?(_1.path) }, unsaved, paths, PastColumns.new(ruby_texts(project), facts) { @workspace.other_texts([]) }, answering_classes(project, facts))
    end

    # What the checker says of the files, without the refusals of a call on an
    # element of `Array(value)` with an untyped value (WrappedLists), of a
    # call that hands on a list or hash of unknown size (OpenSplats), of a call on
    # a value whose type the checker never found (UnsolvedValues), and of a
    # nil that a test of the app rules out where the checker does not follow
    # the test: it reads the files again with what the test says of the reader
    # written out in front of it (ReaderTests). Nor a nil that a parameter
    # holds by its type alone, where each caller's test rules it out
    # (HandedNils).
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs paths: Array[String]
    # @rbs untyped: bool
    #: (Project, Facts, Array[String], untyped: bool) -> Array[[Diagnostic, (Call | Read)?]]
    def checked(project, facts, paths, untyped:)
      if facts.check_tests && !facts.infer_types
        project.constructor_helpers(facts, @workspace, ruby_texts(project)) { |path| text_of(path) }
      end
      setup_lookups(project, facts) if facts.check_tests && !facts.infer_types
      written = written(project, facts, declarations(project))
      # An association that code may write in memory reads as a loaded record
      # gives it (KeptInMemory).
      project.signing(@workspace.loaded_signatures(facts, written))
      # The hints cost a run of the checker, so an app with no such line of its
      # own is not asked for them.
      asked = MissedNils.written(signature_texts).any? { MissedNils.nilless?(_1.absolute) }
      hints = [] #: Array[[Diagnostic, (Call | Read)?]]
      found = project.with_pages_as_files do
        @page_texts = project.page_texts
        without_handed_nils(project, facts, checked_alone(project, facts, paths, untyped:, hints: asked ? hints : nil))
      ensure
        @page_texts = {}
      end
      (found + hints).reject { |row,| KeptInMemory.wider?(row.message) || EmptyLiterals.runs?(row) { text_of(_1) } }
    end

    # A setup lookup can tell the checker what an instance variable
    # holds in an example without declaring it on the whole test class.
    # Read both the dispatch and the result before narrowing any read.
    #: (Project, Facts) -> void
    def setup_lookups(project, facts)
      classes = @test_classes
      sets = facts.expansions&.fetch("fixture_sets", nil)
      return unless facts.check_tests && classes && sets && !sets.empty?

      files = ruby_texts(project).select { |path, text| path.start_with?("test/") && text.include?("setup") && SetUp.may?(text) }
      candidates = files.transform_values { SetUp.lookups(_1) }.reject { |_, found| found.empty? }
      return if candidates.empty?

      code = @workspace.other_texts([])
      bases = SetUp::CASES.flat_map { classes.above.call(_1) }.to_set | SetUp::CASES | %w[BasicObject Object]
      outside = facts.namespaces.select { _1.kind == "class" }.to_set { _1.name.delete_prefix("::") } - bases
      outside.delete_if { |name| classes.above.call(name).intersect?(SetUp::CASES) }
      return unless SetUp.fixture_callbacks?(code.values, outside:)

      blocks = SetUp.blocks_run?(code)
      yields = SetUp.yields?(code.values)
      answering = project.answering_results
      writes = answering.assignments(candidates.keys).group_by { [_1.owner.to_s.delete_prefix("::"), _1.name] }
      edits = {} #: Hash[String, SetUp::Narrowed]
      controllers = facts.controllers.to_set { _1.name.delete_prefix("::") }
      open = {} #: Hash[String, bool]
      answering.call_files(candidates.keys).each do |file|
        path = file.fetch("path").to_s
        calls = file["calls"] or next
        types = {} #: Hash[[String, String], String]
        known = lambda do |owner, name|
          write = candidates.fetch(path)[name] or next false
          call = write.value
          next false unless call.is_a?(Prism::CallNode)
          label = call.arguments&.arguments&.first
          next false unless label.is_a?(Prism::SymbolNode)

          rows = writes.fetch([owner, name], [])
          row = rows.first
          next false unless rows.one? && row && row.path == path && row.line == write.location.start_line
          next false unless sets.any? { _1["accessor"] == call.name.to_s && "::#{_1["model"]}" == row.type && _1["names"].to_s.split(" | ").include?(label.slice) }
          next false unless calls.any? do |entry|
            entry.dig("start", "line") == call.location.start_line && entry.dig("start", "column") == call.location.start_character_column &&
              entry["method_decls"] == ["::ActiveSupport::TestCase##{call.name}"]
          end

          above = classes.above.call(owner)
          next false unless above.intersect?(SetUp::CASES)
          next false unless code.values.sum { |text| text.scan(/\b#{Regexp.escape(owner.split("::").last.to_s)}\b/).size } == 1
          next false if written_above?(code, above - [owner], name)
          next false if open.fetch(name) { open[name] = SetUp.open_write?(code.values, name, controllers) }

          types[[owner, name]] = row.type
          true
        end #: ^(String, String) -> bool
        setup = SetUp.new(files.fetch(path), known, blocks:, yields:)
        edit = setup.narrowed(types)
        edits[path] = edit if edit
      end
      project.setup_reads(edits) unless edits.empty?
    end

    # The app's own signature files by path, each with its text.
    #: () -> Hash[String, String]
    def signature_texts = Declarations.app_files(@workspace.root).to_h { [_1, text_of(_1).to_s] }

    # The same, but for a nil that a caller hands on. The hints that MissedNils
    # asks for go into a list of their own, from the first reading alone: a
    # pass that reads a file again in other words would take a hint there for a
    # new refusal, and give up what it settles in that def.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs paths: Array[String]
    # @rbs untyped: bool
    # @rbs hints: Array[[Diagnostic, (Call | Read)?]]?
    #: (Project, Facts, Array[String], untyped: bool, ?hints: Array[[Diagnostic, (Call | Read)?]]?) -> Array[[Diagnostic, (Call | Read)?]]
    def checked_alone(project, facts, paths, untyped:, hints: nil)
      declared = nil #: Declarations?
      signed = ->(owner, kind, name) { (declared ||= declarations(project)).member?(owner, kind, name) } #: ^(String, Symbol, String) -> bool
      splats = OpenSplats.new(signed) { text_of(_1) }
      asked = AskedFirst.new { text_of(_1) }
      @said = project.with_missed_nils(!hints.nil?) { in_other_forms(project, untyped, paths) }
      if hints
        hinted, @said = @said.partition { |diagnostic,| MissedNils.asked?(diagnostic) }
        hints.concat(hinted)
      end
      found = @said.reject { |diagnostic,| splats.unknown?(diagnostic) || UnsolvedValues.unsolved?(diagnostic) { @workspace.own_signatures } }
      asks = ruby_texts(project).each_value.none? { AskedFirst.replaced?(_1) }
      found = found.reject { |diagnostic,| asked.found?(diagnostic) || (asks && asked.answered?(diagnostic)) }
      found = without_ranged_rand(project, found, paths)
      found = without_rest_key_types(project, without_given_paths(project, found))
      found = without_literal_shapes(project, facts, found)
      found = without_first_values(project, without_unnamed_class(project, found))
      found = without_module_self(project, facts, without_condition_self(project, facts, without_rake_self(project, facts, found)))
      found = without_ruled_nils(project, facts, without_nil_given(project, facts, without_set_up(project, found)))
      found = without_wrapped_lists(project, found)
      if found.any? { |diagnostic,| DurationSums.speaks?(diagnostic) }
        on_line = project.calls(paths).group_by { [_1.path, _1.line] }
        library = ->(name) { (declared ||= declarations(project)).library?(name) } #: ^(String) -> bool
        found = found.reject { |diagnostic,| DurationSums.speaks?(diagnostic) && DurationSums.runs?(diagnostic, on_line.fetch([diagnostic.path, diagnostic.line], []), text_of(diagnostic.path).to_s, library:, times: facts.read_from != "text") }
      end
      rows = found.map(&:first)
      return found if rows.none? { ReaderTests.nil?(_1) }

      files = ruby_texts(project)
      pure, read_only, writes = readers(facts)
      calls = calls_named(project, facts, paths)
      keys = Signatures.association_keys(facts)
      effects = ChangedReads.effects(files, calls, pure, read_only, writes, keys)
      columns = facts.models.to_h { |model| ["::#{model.name}", model.attributes.to_set(&:name)] }
      # A change of a column of its own row leaves the reader that gave the
      # record as it was.
      changes_nothing = lambda do |names|
        changed = effects.of(names) or next false
        changed.all? { |change| names.all? { columns[_1.split("#").first.to_s]&.include?(change) } }
      end #: ^(Array[String]) -> bool
      bodies = single_defs(files, facts)
      queries = column_queries(facts)
      places = ReaderTests.of(files, ReaderTests.filled(calls), pure, rows, changes_nothing, bodies, queries)
      return found if places.empty?

      before = ChangedReads.of(files, calls, pure, read_only, writes, keys:).map { [_1.path, _1.line, _1.owner, _1.name] }
      gone = Set.new #: Set[Diagnostic]
      behind = [] #: Array[[Diagnostic, (Call | Read)?]]
      settled = settled_before(found)
      NILS_BEHIND.times do
        seen = [] #: Array[Parameters::Call]
        gone = Set.new
        behind = []
        ReaderTests.turns(places).each do |turn|
          told = files.to_h { |path, text| [path, turn.key?(path) ? ReaderTests.written(text, turn.fetch(path)) : text] }
          changed = [] #: Array[ChangedReads::Read]
          said = [] #: Array[[Diagnostic, (Call | Read)?]]
          project.telling(turn) do
            said = project.diagnostics(turn.keys).reject { |row,| settled.include?(told_as(row)) }
            here = calls_named(project, facts, turn.keys)
            seen.concat(here)
            changed = ChangedReads.of(told, here, pure, read_only, writes, keys:, guessed: true)
            # A file the checker fails on has no refusal left, and shows none gone.
            turn = turn.except(*project.failed.keys)
            said.map(&:first)
          end
          changed = changed.reject { before.include?([_1.path, _1.line, _1.owner, _1.name]) }.group_by(&:path)
          turn.each do |path, rows_of|
            here = rows.select { _1.path == path }
            after = said.map(&:first).select { _1.path == path }
            left = ReaderTests.gone(files.fetch(path), rows_of, here, after, (changed[path] || []).map(&:line))
            gone.merge(left)
            ReaderTests.behind(files.fetch(path), rows_of, here, after, left).each do |row|
              behind << [row, said.assoc(row)&.last] unless splats.unknown?(row) || (asks && asked.answered?(row))
            end
          end
        end
        break if behind.none? { |row, _| ReaderTests.nil?(row) }

        # A call on the nil had no type, so only now does a test of
        # `order.coupon&.code` show which reader it asks.
        more = ReaderTests.of(files, ReaderTests.filled(calls, seen), pure, rows + behind.map(&:first), changes_nothing, bodies, queries)
        break if more == places

        places = more
      end
      kept = found.reject { |row, _| gone.include?(row) }
      behind.empty? ? kept : (kept + behind.uniq(&:first)).each_with_index.sort_by { |(row, _), at| [row.path, row.line, row.column, at] }.map(&:first)
    end

    # The diagnostics without the refusals of a nil that a parameter holds by
    # its type alone (HandedNils). The refused call is written at each caller
    # on what the caller hands on, and the whole check reads that text. The
    # next round takes the parameters it settled for no nil, so a value that
    # goes through two methods is followed too.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_handed_nils(project, facts, checked)
      decided = @decisions&.parameters or return checked
      rows = checked.map(&:first).select { HandedNils.may?(_1) }
      return checked if rows.empty?

      files = ruby_texts(project)
      models = facts.models.to_set(&:name)
      waiting = HandedNils.new(files, decided, rows, models).taken
      return checked if waiting.empty?

      kept = [@said, @said_anew, @left_to_tests] #: [Array[[Diagnostic, (Call | Read)?]], Hash[String, String], Array[Diagnostic]]
      settled = [] #: Array[HandedNils::Taken]
      # The type holds the nil of an `Array#first` whatever the Steepfile says.
      project.returning_nil(true)
      project.asking(true)
      NILS_BEHIND.times do
        now = settled_at_callers(project, facts, files, waiting, settled)
        settled += now
        waiting -= now
        break if now.empty? || waiting.none?(&:refused)
      end
      project.returning_nil(false)
      project.asking(false)
      @said, @said_anew, @left_to_tests = kept
      project.saying_anew(@said_anew)
      settled = settled.select(&:refused)
      return checked if settled.empty?

      read = settled.group_by(&:path).to_h { |path, taken| [path, LiteralShapes.new(files.fetch(path), [], FilteredReaders::NO_QUERIES, Set.new, taken.flat_map { HandedNils.edits(_1) })] }
      gone = shapes_gone(project, checked, checked.map(&:first), read).select { HandedNils.may?(_1) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The parameters among the ones waiting that no caller hands a nil the
    # check would name there, once the settled ones hold none.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs files: Hash[String, String]
    # @rbs waiting: Array[HandedNils::Taken]
    # @rbs settled: Array[HandedNils::Taken]
    #: (Project, Facts, Hash[String, String], Array[HandedNils::Taken], Array[HandedNils::Taken]) -> Array[HandedNils::Taken]
    def settled_at_callers(project, facts, files, waiting, settled)
      base = settled.group_by(&:path).to_h { |path, taken| [path, written_in(files.fetch(path), taken.flat_map { HandedNils.edits(_1) }) || files.fetch(path)] }
      base = @said_anew.merge(base)
      project.saying_anew(base)
      callers = HandedNils.new(files.merge(base), [], [], Set.new)
      calls = calls_named(project, facts, files.keys)
      asked = waiting.filter_map { |one| (found = callers.asked(one, calls)) && [one, *found] } #: Array[[HandedNils::Taken, Hash[String, Array[FilteredLists::place]], Array[HandedNils::Probe]]]
      # No nil at any caller, though the type holds one: it comes from
      # elsewhere, unless an earlier round took it away.
      asked = asked.reject { |one, _, probes| probes.empty? && one.beside.nil? } if settled.empty?
      return [] if asked.empty?

      places = asked.flat_map { |_, found, _| found.to_a }.group_by(&:first).transform_values { |rows| rows.flat_map(&:last) }
      texts = places.filter_map { |path, found| (text = written_in(files.merge(base).fetch(path), found)) && [path, text] }.to_h
      before = [] #: Array[Diagnostic]
      after = [] #: Array[Diagnostic]
      unless texts.empty?
        @read_as = base.merge(texts)
        @at_callers = true
        after = checked_alone(project, facts, texts.keys, untyped: false).map(&:first)
        before = @said.map(&:first)
        @read_as = {}
      end
      asked.filter_map do |one, found, probes|
        next if found.keys.any? { !texts.key?(_1) || project.failed.key?(_1) }

        one if probes.all? { HandedNils.refused?(_1, before) && !HandedNils.refused?(_1, after) }
      end
    ensure
      @read_as = {}
      @at_callers = false
    end

    # The text with the places written in it, nil where that is no Ruby. Two
    # places that hold each other, as a call in the arguments of another
    # does, are more than one text can take.
    # @rbs text: String
    # @rbs places: Array[FilteredLists::place]
    #: (String, Array[FilteredLists::place]) -> String?
    def written_in(text, places)
      bytes = text.b
      sorted = places.uniq.sort_by { -_1[3] }
      return if sorted.each_with_index.any? { |place, at| (later = sorted[at - 1]) && at.positive? && place[4] > later[3] }

      sorted.each { |_, _, _, from, to, put| bytes[from...to] = put.b }
      written = bytes.force_encoding(text.encoding)
      written if Prism.parse_success?(written)
    end

    # What the checker says of the files once the texts stand in their place,
    # without what an earlier pass settled: the texts do not hold that pass's
    # edits, so the checker says it again, and the pass that reads them would
    # take it for a new refusal and give up what it settles in the same def.
    # Gives the texts that the checker could read too: a file it fails on has
    # no refusal left, and shows none gone.
    # @rbs project: Project
    # @rbs texts: Hash[String, String]
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Hash[String, String], Array[[Diagnostic, (Call | Read)?]]) -> [Hash[String, String], Array[Diagnostic]]
    def read_again(project, texts, checked)
      settled = settled_before(checked)
      after = project.telling({}, in_place: texts) do
        again = project.diagnostics(texts.keys).map(&:first)
        texts = texts.except(*project.failed.keys)
        again
      end
      [texts, after.reject { settled.include?(told_as(_1)) }]
    end

    # What the passes so far took out of the checker's own refusals. One that
    # stands beside a kept one with the same words on its line is left out,
    # since nothing tells the two apart in another text.
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Array[[Diagnostic, (Call | Read)?]]) -> Set[[String, Integer, String?, String]]
    def settled_before(checked) = @said.to_set { |row,| told_as(row) } - checked.map { |row,| told_as(row) }

    # @rbs row: Diagnostic
    #: (Diagnostic) -> [String, Integer, String?, String]
    def told_as(row) = [row.path, row.line, row.id, row.message]

    # The diagnostics of the files, where one that holds a form the checker
    # does not follow is read as a text that says the same in another form:
    # `note ||= raise("no note")` where it refused a `bot` (OrRaise), and a
    # block that takes the first of two values (YieldedValues). Each later
    # pass reads that text too, for what the checker says of the file's own
    # tells it nothing: the local is a `bot` there, or the value a pair.
    # @rbs project: Project
    # @rbs untyped: bool
    # @rbs paths: Array[String]
    #: (Project, bool, Array[String]) -> Array[[Diagnostic, (Call | Read)?]]
    def in_other_forms(project, untyped, paths)
      project.saying_anew(@said_anew = @read_as) unless @said_anew == @read_as
      checked = project.diagnostics(paths, untyped: untyped)
      texts = other_forms(project, checked.map(&:first), paths)
      return checked if texts.empty?

      project.saying_anew(@read_as.merge(texts))
      after = project.diagnostics(texts.keys, untyped: untyped)
      # A file the checker fails on says nothing of the new text.
      failed = project.failed.keys & texts.keys
      unless failed.empty?
        texts = texts.except(*failed)
        project.saying_anew(@read_as.merge(texts))
      end
      @said_anew = @read_as.merge(texts)
      rows = checked.reject { |row, _| texts.key?(row.path) } + after.select { |row, _| texts.key?(row.path) }
      rows.each_with_index.sort_by { |row, at| [row.first.path, at] }.map(&:first)
    end

    # The files that hold such a form, each with the text in the other one.
    # @rbs project: Project
    # @rbs rows: Array[Diagnostic]
    # @rbs paths: Array[String]
    #: (Project, Array[Diagnostic], Array[String]) -> Hash[String, String]
    def other_forms(project, rows, paths)
      silent = paths.empty? ? project.only_read : Set.new #: Set[String]
      read = (project.checked_files + @page_texts.keys).select { Project.ruby?(_1) && !silent.include?(_1) && (paths.empty? || paths.include?(_1)) }.to_h { [_1, text_of(_1) || ""] }
      raising = read.slice(*rows.select { OrRaise.refused?(_1) }.map(&:path)).select { |_, text| OrRaise.may?(text) }
      pairs = read.select { |_, text| text.valid_encoding? && text.match?(YieldedValues::MAY) }
      splats = read.filter_map { |path, text| (body = OpenSplats.explicit(text)) && [path, body] }.to_h
      return splats if raising.empty? && pairs.empty?

      calls = project.calls(raising.keys | pairs.keys).group_by(&:path)
      code = @workspace.other_texts([])
      own = [] #: Array[Symbol]
      unless raising.empty?
        own = code.each_value.flat_map { OrRaise.defined_in(_1) }
        own |= OrRaise::NAMES.select { |name| raising.each_value.any? { _1.include?(name.to_s) } && ClosedWorld.may_replace?(code, name.to_s) }
      end
      texts = raising.to_h { |path, text| [path, OrRaise.rewrite(text, calls.fetch(path, []), own)] }.reject { |path, text| text == raising.fetch(path) }
      # Both keep the lines, which are all that a call says of its place.
      taken = pairs.merge(texts.slice(*pairs.keys)).filter_map { |path, text| (written = YieldedValues.new(text, calls.fetch(path, [])).written) && [path, written] }.to_h
      texts.merge!(taken) unless taken.empty? || !YieldedValues.own?(code)
      splats.merge(texts) { |_, _, body| OpenSplats.explicit(body) || body }
    end

    # The diagnostics without the refusals of a nil that `rand` of a range
    # written with two numbers cannot give (RangedRand). The checker reads the
    # files that may hold one again, with a number in place of each range.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    # @rbs paths: Array[String]
    #: (Project, Array[[Diagnostic, (Call | Read)?]], Array[String]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_ranged_rand(project, checked, paths)
      refused = checked.map(&:first).select { RangedRand.may?(_1) }.group_by(&:path)
      files = ruby_texts(project).slice(*refused.keys).select { |_, text| text.match?(/\brand\b/) }
      return checked if files.empty?

      code = @workspace.other_texts([])
      return checked if code.each_value.any? { RangedRand.replaced?(_1) } || ClosedWorld.may_replace?(code, "rand")

      calls = project.calls(paths).group_by(&:path)
      drawn = files.to_h { |path, text| [path, RangedRand.new(text, calls.fetch(path, []))] }
      texts = drawn.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| drawn.fetch(path).gone(checked.map(&:first).select { _1.path == path }, after.select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the refusals of a call on an element of an
    # `Array(value)` with an untyped value (WrappedLists). The checker reads
    # the files that hold one again, with the list written another way.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_wrapped_lists(project, checked)
      refused = checked.map(&:first).select { WrappedLists.speaks?(_1) }.group_by(&:path)
      return checked if refused.empty?

      files = ruby_texts(project).slice(*refused.keys)
      calls = project.calls(files.keys).group_by(&:path)
      lists = files.to_h { |path, text| [path, WrappedLists.new(text, calls.fetch(path, []))] }
      texts = lists.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| lists.fetch(path).gone(refused.fetch(path), after.select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the refusals of a Pathname that Ruby takes
    # (GivenPaths). The checker reads the files that hold one again, with a
    # String in its place, to say which method each call reaches.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_given_paths(project, checked)
      refused = checked.map(&:first).select { GivenPaths.may?(_1) }.group_by(&:path)
      return checked if refused.empty?

      read = ruby_texts(project).slice(*refused.keys).to_h { |path, text| [path, GivenPaths.new(text, refused.fetch(path))] }
      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      calls = [] #: Array[Parameters::Call]
      project.telling({}, in_place: texts) do
        calls = project.calls(texts.keys)
        []
      end
      found = calls.group_by(&:path)
      gone = texts.keys.flat_map { |path| read.fetch(path).gone(found.fetch(path, [])) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the refusals of a key that is no Symbol where the
    # method keeps its `**rest` as a table (RestKeyTypes). The checker reads
    # the files that hold one again, with a Symbol in its place, to say which
    # method each call reaches.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_rest_key_types(project, checked)
      refused = checked.map(&:first).select { RestKeyTypes.may?(_1) }.group_by(&:path)
      return checked if refused.empty?

      read = ruby_texts(project).slice(*refused.keys).to_h { |path, text| [path, RestKeyTypes.new(text, refused.fetch(path))] }
      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      # A definition of the app's under the name may stand in place of the
      # library's. One that no text names (`define_method(name)`) says nothing.
      definitions = Redefined.definitions(@workspace.other_texts([]))
      return checked if definitions.any? { |one| RestKeyTypes::NAMES.any? { ClosedWorld.gives?(one, _1.to_s) } }

      calls = [] #: Array[Parameters::Call]
      project.telling({}, in_place: texts) do
        calls = project.calls(texts.keys)
        []
      end
      found = calls.group_by(&:path)
      gone = texts.keys.flat_map { |path| read.fetch(path).gone(found.fetch(path, [])) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the refusals of what `scan` and `each_cons`
    # give where the literal they are called with says more than their
    # signature (LiteralShapes). The checker reads the files that hold one
    # again, with a call of the exact type in its place.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_literal_shapes(project, facts, checked)
      refused = checked.map(&:first).select { LiteralShapes.may?(_1) }.group_by(&:path)
      all = ruby_texts(project)
      return checked if refused.empty?

      built = built_values(project, facts)
      # A pass before this one may have the checker read the file in another
      # form, where the places of the file as it is written are elsewhere.
      reads = refused.keys.to_h do |path|
        text = all.fetch(path, "")
        [path, FilteredLists.moved((@own_reads || {}).fetch(path, []), (@own_texts || {}).fetch(path, text), text) + built.reader_edits(path, text)]
      end #: Hash[String, Array[FilteredLists::place]]
      files = all.slice(*refused.keys)
      return checked if files.empty?

      read = literal_shapes(project, facts, files, reads)
      with_reads = @held_with_reads
      project.held_at(with_reads) if with_reads
      gone = shapes_gone(project, checked, checked.map(&:first), read).to_set
      as_written = @held
      project.held_at(as_written) if as_written
      checked.reject { |row, _| gone.include?(row) }
    end

    # The refusals among the rows that are gone once the checker reads the
    # texts of these, with the places of every newer kind or without some
    # (LiteralShapes#others). Every pass asks here, so none leaves out the
    # other readings.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    # @rbs rows: Array[Diagnostic]
    # @rbs read: Hash[String, LiteralShapes]
    #: (Project, Array[[Diagnostic, (Call | Read)?]], Array[Diagnostic], Hash[String, LiteralShapes]) -> Array[Diagnostic]
    def shapes_gone(project, checked, rows, read)
      rows = rows.group_by(&:path)
      others = read.transform_values(&:others).reject { |_, all| all.empty? }
      readings = Array.new(others.each_value.map(&:size).max || 0) { |at| others.filter_map { |path, all| (one = all[at]) && [path, one] }.to_h } #: Array[Hash[String, LiteralShapes]]
      [read, *readings].flat_map do |shapes|
        texts = shapes.filter_map { |path, one| (text = one.written) && [path, text] }.to_h #: Hash[String, String]
        next [] if texts.empty?

        texts, after = read_again(project, texts, checked)
        texts.keys.flat_map { |path| shapes.fetch(path).gone(rows.fetch(path, []), after.select { _1.path == path }) }
      end
    end

    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs files: Hash[String, String]
    # @rbs reads: Hash[String, Array[FilteredLists::place]]
    # @rbs calls: Array[Parameters::Call]
    #: (Project, Facts, Hash[String, String], ?Hash[String, Array[FilteredLists::place]], ?calls: Array[Parameters::Call]) -> Hash[String, LiteralShapes]
    def literal_shapes(project, facts, files, reads = {}, calls: project.calls(files.keys))
      saved = files.any? { |_, text| SavedRecords::CALLED.match?(text) } ? saved_models(ruby_texts(project), facts) : Set.new #: Set[String]
      found = calls.group_by(&:path)
      writers = writers(facts)
      defines = ->(name) { writers.call(name, nil) } #: ^(String) -> bool
      queries = queries(ruby_texts(project), facts, defines)
      definitions = Redefined.definitions(@workspace.other_texts([]))
      above = facts.namespaces.filter_map { _1.superclass&.delete_prefix("::") }.to_set + facts.models.flat_map { [_1.name, _1.superclass.delete_prefix("::")] }
      classes = facts.namespaces.select { _1.kind == "class" }.to_h { [_1.name, !above.include?(_1.name)] }
      tested = tested_values(project, facts, calls) { |path| files[path] || text_of(path) }
      rewriting = SavedRecords.rewriting(saved.empty? ? [] : running_texts(project, facts))
      truths, filled = facts.models.flat_map(&:attributes).partition { _1.reads.to_s.match?(/\bbool\b/) }
      models = filled.map(&:name).to_set - truths.map(&:name)
      # `email?` of an enum with that value asks nothing of the column.
      taken = facts.models.flat_map { |model| model.enums.flat_map { |enum| enum.values.map { Signatures.enum_method(enum, _1) } } + [*model.replaced.keys, *model.accessors].map { _1.delete_suffix("?") } }
      asked = AskedCallbacks.new(@workspace.other_texts([]).merge(ruby_texts(project)).values, models | queries.associations, models - taken, &defines)
      once = ->(name) { definitions.one? { ClosedWorld.gives?(_1, name) } } #: ^(String) -> bool
      # A computed name, a fallback or a library mixed into Integer can
      # supply a method absent from the Integer running the checker.
      uncertain = lambda do
        unknown = definitions.any? do |row|
          row.names.nil? && row.label != Redefined::EXTENDED && !row.label.start_with?("prepend of ")
        end
        unknown || defines.call("method_missing") || frames_exposed?(facts) ||
          @workspace.other_texts([]).each_value.any? { integer_mixin?(_1) }
      end #: ^() -> bool
      files.to_h do |path, text|
        named = text.scan(/\bdef (?:self\.)?(\w+[?!]?)/).to_h { |name,| [name.to_s.to_sym, FilteredReaders.list(text, path, name.to_s.to_sym, definitions.select { |one| ClosedWorld.gives?(one, name.to_s) }, classes)] } #: Hash[Symbol, [String, Prism::CallNode]?]
        lists = ->(name) { named[name] } #: ^(Symbol) -> [String, Prism::CallNode]?
        [path, LiteralShapes.new(text, found.fetch(path, []), queries.with(lists:), saved, reads.fetch(path, []) + tested.edits(path) + asked.edits(Trees.parse(text).value), newer: [PipePids::CALLED.match?(text) ? PipePids.edits(Trees.parse(text).value) : []], defines:, rewriting:, once:, uncertain:)]
      end
    end

    # What FilteredReaders asks of the models. A class method that a module or
    # a class of the app defines may stand in front of Active Record's own of
    # the name.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs defines: ^(String) -> bool
    #: (Hash[String, String], Facts, ^(String) -> bool) -> FilteredReaders::Queries
    def queries(texts, facts, defines)
      own = facts.namespaces.flat_map { |one| one.defined_methods.select { _1.singleton || one.kind == "module" }.map(&:name) }.to_set
      columns = facts.models.flat_map { |model| model.attributes.map(&:name) }.uniq
      others = facts.models.flat_map { |model| model.attributes.reject { FilteredReaders::TIMED.include?(_1.reads) }.map(&:name) }
      FilteredReaders::Queries.new(
        columns: columns.reject { defines.call("#{_1}?") }.to_set, readers: (columns - others).reject { defines.call(_1) }.to_set,
        times: [*FilteredReaders::TIMES, *FilteredReaders::SPANS, *FilteredReaders::NOW, *FilteredReaders::LENGTHS].reject { defines.call(_1.to_s) }.to_set,
        associations: facts.models.flat_map { |model| model.associations.map(&:name) }.to_set, starts: FilteredReaders.starts(facts.models.map(&:name), own), scopes: FilteredReaders.scopes(texts, &defines), lists: FilteredReaders::NO_LISTS,
        compared: facts.models.flat_map { |model| model.attributes.reject { |one| model.replaced.key?(one.name) || model.enums.any? { _1.attribute == one.name } }.map { "::#{model.name}.where #{_1.name}" } }.to_set
      )
    end

    # What is left of the refusals that a text with a nil ruled out has once
    # its literals are read for what they say too. The checker says nothing of
    # them ahead of the nil: `@text.scan(/\d+/).map(&:to_i)`, or
    # `@rows.each_value(&)`, on a variable that may be nil.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs texts: Hash[String, String]
    # @rbs after: Array[Diagnostic]
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Hash[String, String], Array[Diagnostic], Array[[Diagnostic, (Call | Read)?]]) -> Array[Diagnostic]
    def behind_nils(project, facts, texts, after, checked)
      said = checked.to_set { |row,| told_as(row) }
      came = after.select { LiteralShapes.may?(_1) && !said.include?(told_as(_1)) }.group_by(&:path)
      files = texts.slice(*came.keys)
      return after if files.empty?

      # A call behind the nil is found in these texts alone.
      calls = project.telling({}, in_place: files) { project.calls(files.keys) }
      after - shapes_gone(project, checked, after, literal_shapes(project, facts, files, calls:))
    end

    # The Ruby of every text of the app, a template as the Ruby that it runs:
    # read as it is written, its text would spell each variable it reads.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> Array[String]
    def running_texts(project, facts)
      codes = facts.templates.filter_map { |one| (code = one.code) && [one.path, code] }.to_h
      others = @workspace.other_texts([]).map { |path, text| codes[path] || (InlineTemplates.compiled(text) if path.end_with?(".erb")) || text }
      [*ruby_texts(project).values, *others]
    end

    # The models whose `save` is that of Active Record, where one that raises
    # nothing has written the row, with every column that holds no nil read
    # back (SavedRecords), and whose `first!` has the type of its record.
    # @rbs files: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> Set[String]
    def saved_models(files, facts)
      schemas = Dir.glob("db/{,*_}{schema.rb,structure.sql}", base: @workspace.root).filter_map { text_of(_1) }
      return Set.new if schemas.empty? || schemas.any? { SavedRecords.computed?(_1) } || [*files.values, *@workspace.other_texts(files.keys).values].any? { SavedRecords.undone?(_1) }

      own = facts.namespaces.select { |one| one.defined_methods.any? { SavedRecords.name?(_1.name.to_sym) } }.to_set { "::#{_1.name}" }
      written = Dir.glob(File.join(@workspace.root, Workspace::SIGNATURES, "**/*.rbs"))
      written.flat_map { Inputs.text(_1).scan(SavedRecords::FIRST).flatten }.to_set - own
    end

    # The diagnostics without the refusals that hold a local to the value
    # it was first given (FirstValues). The checker reads the files that may
    # hold one again, with a note on each such local.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_first_values(project, checked)
      refused = checked.map(&:first).select { FirstValues.may?(_1) }.group_by(&:path)
      files = ruby_texts(project).slice(*refused.keys)
      types = project.local_writes(files.keys).group_by(&:path)
      read = files.to_h { |path, text| [path, FirstValues.new(text, refused.fetch(path), types.fetch(path, []).to_h { [[_1.line, _1.column], _1.type] })] }
      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| read.fetch(path).gone(checked.map(&:first).select { _1.path == path }, after.select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the refusals of a nil that a test cannot read,
    # since its class's `setup` or the test itself writes the variable first
    # (SetUp). The checker
    # reads the files that may hold one again, with a local that has no nil in
    # place of each such read.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_set_up(project, checked)
      classes = @test_classes or return checked
      refused = checked.map(&:first).select { TestHelperSelf.test?(_1.path) && ReaderTests.nil?(_1) }.group_by(&:path)
      files = ruby_texts(project).slice(*refused.keys).select { |_, text| SetUp.may?(text) }
      return checked if files.empty?

      code = @workspace.other_texts([])
      return checked unless SetUp.settled?(code.values)

      typed = (@decisions || Results::NONE).variables.filter_map { |variable| [variable.owner.delete_prefix("::"), variable.name] if variable.type } #: Array[[String, String]]
      writes = project.answering_results.assignments(files.keys).group_by { [_1.owner.to_s.delete_prefix("::"), _1.name] }
      known = lambda do |owner, name|
        rows = writes.fetch([owner, name], [])
        above = classes.above.call(owner)
        typed.include?([owner, name]) && rows.any? && rows.all? { holds_value?(_1.type) } && above.intersect?(SetUp::CASES) &&
          code.values.sum { |text| text.scan(/\b#{Regexp.escape(owner.split("::").last.to_s)}\b/).size } == 1 && !written_above?(code, above - [owner], name)
      end #: ^(String, String) -> bool
      blocks = SetUp.blocks_run?(code)
      called = ->(owner, method) { classes.called.call(owner, method) || written_above?(code, classes.above.call(owner) - [owner], method) } #: ^(String, String) -> bool
      yields = SetUp.yields?(code.values)
      read = files.transform_values { SetUp.new(_1, known, blocks:, called:, yields:) }
      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| read.fetch(path).gone(refused.fetch(path), after.select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the refusals of a nil that a test writes out for
    # a column of `Model.new` (NilGiven). The checker reads the files that may
    # hold one again, with a value of any type in place of each such nil.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_nil_given(project, facts, checked)
      refused = checked.map(&:first).select { TestHelperSelf.test?(_1.path) && NilGiven.may?(_1) }.group_by(&:path)
      return checked if refused.empty?

      columns = facts.models.to_h { |model| [model.name, model.attributes.map(&:name)] }
      code = @workspace.other_texts([])
      definitions = Redefined.definitions(code)
      # A writer whose name the text does not say may be the column's.
      return checked if definitions.any? do |one|
        one.names.nil? ? !one.label.start_with?("prepend", "load of a computed path") : NilGiven::STORES.any? { ClosedWorld.gives?(one, _1) }
      end

      taken = {} #: Hash[String, bool]
      takes = lambda do |model, column|
        columns.fetch(model, []).include?(column) && taken.fetch("#{column}=") { |writer| taken[writer] = writers_take_nil?(code, definitions, writer) }
      end #: ^(String, String) -> bool
      read = ruby_texts(project).slice(*refused.keys).to_h { |path, text| [path, NilGiven.new(text, refused.fetch(path), takes)] }
      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| read.fetch(path).gone(checked.map(&:first).select { _1.path == path }, after.select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the calls of Rake's own methods in a `.rb` file
    # that defines tasks (RakeFiles.tasks?), where the app's Rake files show
    # what Rake gives main.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_rake_self(project, facts, checked)
      return checked if (facts.rake_files&.extends || []).empty?

      refused = checked.map(&:first).group_by(&:path).select { |path, rows| !RakeFiles.file?(path) && RakeFiles.tasks?(rows) }
      return checked if refused.empty?

      texts = ruby_texts(project).slice(*refused.keys).filter_map { |path, text| (wrapped = RakeFiles.wrap(text).first) && [path, wrapped] }.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| RakeFiles.gone(refused.fetch(path), after.select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the calls of a condition that a controller
    # hands to a macro, which runs it on the controller and not on the class,
    # and of a method that a concern defines on its classes (ConditionSelf).
    # The checker reads those files again so.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_condition_self(project, facts, checked)
      controllers = facts.controllers.to_set(&:name)
      refused = checked.map(&:first).select { ConditionSelf.may?(_1, controllers) }.group_by(&:path)
      return checked if refused.empty?

      extended = facts.namespaces.select { _1.kind == "class" }.flat_map { |one| one.extends.map { [_1, "::#{one.name}"] } }.reverse.to_h #: Hash[String, String]
      loaded = facts.load_hooks.filter_map { |hook| (base = hook.base) && [hook.name, "::#{base}"] }.to_h #: Hash[String, String]
      read = ruby_texts(project).slice(*refused.keys).to_h { |path, text| [path, ConditionSelf.new(text, refused.fetch(path), extended:, loaded:)] }
      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| read.fetch(path).gone(after.select { _1.path == path }, checked.map(&:first).select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the calls that a class with no name, or a value
    # with a method of its own, answers (UnnamedClass). The checker reads the
    # files again where such a class has one above it.
    # @rbs project: Project
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_unnamed_class(project, checked)
      rows = checked.map(&:first).select { [UnnamedClass::UNDECLARED, "Ruby::NoMethod"].include?(_1.id) }.group_by(&:path)
      known = ->(name) { project.signed?(name) } #: ^(String) -> bool
      read = ruby_texts(project).slice(*rows.keys).filter_map { |path, text| [path, UnnamedClass.new(text, rows.fetch(path), known)] if UnnamedClass.may?(text) }.to_h
      return checked if read.empty?

      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      after = texts.empty? ? [] : project.telling({}, in_place: texts) do
        again = project.diagnostics(texts.keys).map(&:first)
        # A file the checker fails on has no refusal left, and shows none gone.
        texts = texts.except(*project.failed.keys)
        again
      end #: Array[Diagnostic]
      gone = read.flat_map { |path, one| one.gone(texts.key?(path) ? after.select { _1.path == path } : nil) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # The diagnostics without the calls in a module that each class holding
    # it answers, while the class they have in common does not (ModuleSelf).
    # The checker reads those files again with the classes as self.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_module_self(project, facts, checked)
      refused = checked.map(&:first).select { ModuleSelf.refused(_1) }.group_by(&:path)
      return checked if refused.empty?

      types = Signatures.module_selves(facts, declarations(project), outlines(project, facts), @workspace.contracts, typed: true)
      texts = ruby_texts(project).slice(*refused.keys).filter_map do |path, text|
        notes = ModuleSelf.notes(text, types.slice(*refused.fetch(path).filter_map { ModuleSelf.refused(_1) }))
        [path, Implements.instances(text, notes)] unless notes.empty?
      end.to_h
      return checked if texts.empty?

      texts, after = read_again(project, texts, checked)
      gone = texts.keys.flat_map { |path| ModuleSelf.gone(refused.fetch(path), after.select { _1.path == path }) }.to_set
      checked.reject { |row, _| gone.include?(row) }
    end

    # How often the tests are read again for a nil that shows only once the
    # one in front of it is ruled out, as in `Order.first.customer.name`. A
    # nil that is left keeps its finding.
    NILS_BEHIND = 4 #: Integer

    # The diagnostics without the calls that are refused for a nil alone, in
    # a test (TestNils) or behind lines that rule the nil out (SettledLocals,
    # LibraryGaps, TestedValues) or answer it (RescuedCalls). The checker reads the files
    # that hold one again, with the nil ruled out of each such receiver, so a
    # misspelled call stays. What goes only because a test makes the call is
    # kept in @left_to_tests, since nothing shows that the value is there.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]]) -> Array[[Diagnostic, (Call | Read)?]]
    def without_ruled_nils(project, facts, checked)
      settled = settled_locals(facts)
      gaps = LibraryGaps.new(writers(facts)) { text_of(_1) }
      rescued = rescued_calls { text_of(_1) }
      built = built_values(project, facts)
      nils = checked.map(&:first).select { TestNils.nil?(_1) }.map(&:path).uniq
      tested = tested_values(project, facts, nils.empty? ? [] : project.calls(nils)) { text_of(_1) }
      shown = ->(row) { TestNils.nil?(row) && (settled.settled?(row) || gaps.known?(row) || tested.given?(row) || built.given?(row)) } #: ^(Diagnostic) -> bool
      # What only a rescue answers is of a newer kind too (TestNils.newer?).
      newer = ->(row) { TestNils.may?(row) ? TestNils.newer?(row) : !shown.call(row) } #: ^(Diagnostic) -> bool
      refused = checked.map(&:first).select { TestNils.may?(_1) || shown.call(_1) || rescued.answered?(_1) }.group_by(&:path)
      return checked if refused.empty?

      older = refused.select { |_, found| found.any?(&newer) }.transform_values { |found| found.reject(&newer) }
      gone = (nils_gone(project, facts, checked, refused) + nils_gone(project, facts, checked, older, newer: false)).to_set
      @left_to_tests = gone.select { TestNils.may?(_1) && !shown.call(_1) }.sort_by { [_1.path, _1.line, _1.column] }
      checked.reject { |row, _| gone.include?(row) }
    end

    # The refused calls that go once the checker reads them with no nil. A nil
    # that shows behind the first one, left to a test or answered by a rescue,
    # is of a newer kind only where asked.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    # @rbs refused: Hash[String, Array[Diagnostic]]
    # @rbs newer: bool
    #: (Project, Facts, Array[[Diagnostic, (Call | Read)?]], Hash[String, Array[Diagnostic]], ?newer: bool) -> Array[Diagnostic]
    def nils_gone(project, facts, checked, refused, newer: true)
      rows = checked.map(&:first).group_by(&:path)
      first = ruby_texts(project).slice(*refused.keys)
      read = first.to_h { |path, text| [path, TestNils.new(text, refused.fetch(path))] }
      texts = read.filter_map { |path, one| (text = one.written) && [path, text] }.to_h
      after = {} #: Hash[String, Array[Diagnostic]]
      rounds = NILS_BEHIND
      until texts.empty? || rounds.zero?
        rounds -= 1
        texts, again = read_again(project, texts, checked)
        again = behind_nils(project, facts, texts, again, checked)
        texts.each_key { |path| after[path] = again.select { _1.path == path } }
        texts = texts.filter_map do |path, text|
          rescued = rescued_calls { text }
          found = after.fetch(path).select { newer ? TestNils.may?(_1) || rescued.answered?(_1) : TestNils.may?(_1) && !TestNils.newer?(_1) }
          (more = TestNils.new(text, found).written) && [path, more]
        end.to_h
      end
      after.flat_map { |path, left| read.fetch(path).gone(rows.fetch(path), left) }
    end

    # What says which nils a rescue on their line answers. None is answered
    # while HandedNils asks the callers of a method: the call that it writes
    # there stands for one in the body, which may be in a thread or a lambda
    # that runs once the rescued line is done.
    # @rbs &text: (String) -> String?
    #: () { (String) -> String? } -> RescuedCalls
    def rescued_calls(&text) = @at_callers ? RescuedCalls.new { nil } : RescuedCalls.new(&text)

    # What says which reads are of a value that initialize wrote.
    # @rbs project: Project
    # @rbs facts: Facts
    #: (Project, Facts) -> BuiltValues
    def built_values(project, facts)
      built = @built || Set.new
      return BuiltValues.new(Set.new, {}, []) { nil } if built.empty?

      files = ruby_texts(project)
      readers = files.each_value.flat_map { Outline.attribute_readers(_1, hooks: Workspace::HOOKS) }.to_h { |owner, name, variable| ["#{owner}##{name}", [owner, variable]] } #: Hash[String, [String, String]]
      ReaderTests.single_defs(files).each do |name, (_, node)|
        variable = BuiltValues.read_in(node)
        readers[name] ||= [name.split("#").first.to_s, variable] if variable
      end
      BuiltValues.new(built, readers, project.calls(files.keys)) { files[_1] }
    end

    # What says whether a test in front of a call rules its nil out.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs calls: Array[Parameters::Call]
    # @rbs &text: (String) -> String?
    #: (Project, Facts, Array[Parameters::Call]) { (String) -> String? } -> TestedValues
    def tested_values(project, facts, calls, &text)
      columns = facts.models.flat_map { |model| (model.attributes.map(&:name) + model.associations.map(&:name)).map { "::#{model.name}##{_1}" } }.to_set
      pure, = readers(facts)
      known = nil #: Array[Redefined::Definition]?
      defines = lambda do |name, owner|
        definitions = (known ||= Redefined.definitions(@workspace.other_texts([]))).select { ClosedWorld.gives?(_1, name) }
        # A def in a class of the app is none of another class.
        owner ? definitions.any? { _1.label != "def" || (_1.owners || []).empty? || (_1.owners || []).intersect?([owner, "Object", "Kernel", "BasicObject"]) } : definitions.any?
      end #: ^(String, String?) -> bool
      # A constant of the app that has the name of one of Ruby's, which a
      # word of any text may be: it is looked for as text, since a name that
      # is taken for one too often only leaves a refusal.
      shadowed = lambda do |name|
        facts.namespaces.any? { _1.name.end_with?("::#{name}") } || @workspace.other_texts([]).each_value.any? { _1.match?(/\b(?:class|module)\s+[\w:]*(?<!\w)#{name}\b|\b#{name}\s*(?:\|\|)?=(?![=~])|\bconst_\w+\W+#{name}\b/) }
      end #: ^(String) -> bool
      gives = facts.models.flat_map { |model| model.associations.filter_map { |one| ["::#{model.name}##{one.name}", one.model] if one.model && !one.collection } }.to_h
      TestedValues.new(calls, ->(name) { columns.include?(name) }, ->(name) { pure.include?(name) }, defines, keyed: keyed_readers(facts), acts: app_methods(facts), gives:, shadowed:, &text)
    end

    # The macros of Rails that make a reader of what the record holds.
    ATTRIBUTES = /\A(?:attribute|belongs_to|has_one|has_many|enum)\b/ #: Regexp

    # Whether the app wrote a method of a name, on a class where that is given
    # or on one that the text does not show.
    # @rbs facts: Facts
    #: (Facts) -> ^(String, String?) -> bool
    def app_methods(facts)
      written = nil #: Hash[String, Array[String]]?
      lambda do |name, owner|
        known = written ||= Redefined.definitions(@workspace.other_texts([])).reject { ATTRIBUTES.match?(_1.label) }.flat_map { |one| (one.names || []).map { [_1, one.owners || [""]] } } #: Array[[String, Array[String]]]
                                     .group_by(&:first).transform_values { |rows| rows.flat_map(&:last) }
        owners = known[name] or next false
        owner.nil? || owners.intersect?([owner, "", "Object", "Kernel", "BasicObject", "ApplicationRecord"])
      end
    end

    # The reader of the key for each reader of a belongs_to that gives a
    # record of a query wherever the key is there. One that the model or a
    # class below it answers another way, and a key that a query may fill with
    # something else (`select("0 AS coupon_id")`), say nothing. A method that
    # code makes under a computed name counts here no more than for the type of
    # the column, which such code takes away by itself (LateChanges).
    # @rbs facts: Facts
    #: (Facts) -> Hash[String, String]
    def keyed_readers(facts)
      return {} if facts.models.none? { |model| model.associations.any?(&:keyed) }

      texts = @workspace.other_texts([])
      defs = Redefined.definitions(texts).select { _1.label == "def" }
      asked = (TestedValues::QUERIES + TestedValues::BATCHES + TestedValues::EACH).map(&:to_s)
      facts.models.flat_map do |model|
        next [] if model.queries.keys.any? { asked.include?(_1.delete_prefix("self.")) }

        below = [model] #: Array[Facts::Model]
        below.each { |upper| below.concat(facts.models.select { _1.superclass.delete_prefix("::") == upper.name }) }
        names = below.map(&:name) + %w[Object Kernel BasicObject]
        model.associations.filter_map do |one|
          key = one.foreign_key
          next unless one.keyed && one.model && key.is_a?(String)
          next if [one.name, key].any? { |name| below.any? { _1.replaced.key?(name) } || below.any? { |lower| lower.associations.none? { _1.name == one.name && _1.keyed && _1.foreign_key == key } } || defs.any? { ClosedWorld.gives?(_1, name) && ((owners = _1.owners || []).empty? || owners.intersect?(names)) } }
          next if texts.each_value.any? { _1.match?(/\bas\s+\W{0,2}#{Regexp.escape(key)}\b/i) }

          ["::#{model.name}##{one.name}", "::#{model.name}##{key}"]
        end
      end.to_h
    end

    # The declarations of the `placed_at?` that Rails gives each column, where
    # the app defines none of its own.
    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def column_queries(facts)
      defines = writers(facts)
      facts.models.flat_map do |model|
        [*model.attributes.map(&:name), *model.virtual_attributes.map(&:name), *model.aliases.keys].uniq.reject { defines.call("#{_1}?", model.name) }.flat_map { |name| ["::#{model.name}##{name}?", "::#{model.name}::_Record##{name}?"] }
      end.to_set
    end

    # Whether each definition the app has of the writer is a def that takes a
    # nil as Rails' own writer does.
    # @rbs code: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs writer: String
    #: (Hash[String, String], Array[Redefined::Definition], String) -> bool
    def writers_take_nil?(code, definitions, writer)
      definitions.select { ClosedWorld.gives?(_1, writer) }.all? { |definition| definition.label == "def" && NilGiven.takes_nil?(code.fetch(definition.path), definition.line, writer) }
    end

    # Whether a text opens one of the classes and modules above a test class
    # and names the variable: the types of the class's own writes do not say
    # what that code writes.
    # @rbs code: Hash[String, String]
    # @rbs above: Array[String]
    # @rbs name: String
    #: (Hash[String, String], Array[String], String) -> bool
    def written_above?(code, above, name)
      names = above.map { _1.split("::").last.to_s }.to_set
      code.each_value.any? { |text| SetUp.written_above?(text, names, name) }
    end

    # Whether a written value of the type is one: never nil, and none that
    # the checker does not know.
    # @rbs type: String
    #: (String) -> bool
    def holds_value?(type) = Results.arms(type).none? { |arm| HOLLOW.include?(arm) || arm.end_with?("?") }

    # The def of a method that no other def of the app, and nothing that
    # runs, may stand in for, by its declaration.
    # @rbs files: Hash[String, String]
    # @rbs facts: Facts
    #: (Hash[String, String], Facts) -> ^(String) -> Prism::DefNode?
    def single_defs(files, facts)
      known = nil #: [Hash[String, [String, Prism::DefNode]], Hash[[String, Integer], String], Hash[String, String]]?
      lambda do |name|
        # Read once, and only where some test calls a method of the app.
        # What may replace a def is read as for a type from its body
        # (Workspace#settle): a test that sends a computed name runs in no
        # app, so it opens the defs of the tests alone.
        defs, replaced, texts = known ||= begin
          texts = Assigned.run(@workspace.other_texts(files.keys)).merge(files)
          run = Assigned.run(files)
          open = run.size == files.size ? {} : ClosedWorld.replaceable_defs(files).reject { |(path, _), _| run.key?(path) } #: Hash[[String, Integer], String]
          [ReaderTests.single_defs(texts), ClosedWorld.replaceable_defs(run).merge(open), texts] #: [Hash[String, [String, Prism::DefNode]], Hash[[String, Integer], String], Hash[String, String]]
        end
        path, node = defs[name]
        next if path.nil? || node.nil? || replaced.key?([path, node.location.start_line])

        node if @workspace.sole_answer?(name, [path, node.location.start_offset], texts, facts)
      end
    end

    # The reads the checker took as not nil after a test of a reader that
    # Signatures marks pure, where a change of the record can come between
    # the test and the read, as diagnostics the shelf can hold. It reuses
    # the typing of the check just run.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs paths: Array[String]
    #: (Project, Facts, Array[String]) -> Array[Diagnostic]
    def changed_reads(project, facts, paths)
      texts = ruby_texts(project)
      files = paths.empty? ? texts : texts.slice(*paths)
      pure, read_only, writes = readers(facts)
      calls = calls_named(project, facts, paths)
      found = ChangedReads.of(files, calls, pure, read_only, writes, keys: Signatures.association_keys(facts), named: NamedWrites.new(texts, ChangedReads.places(calls)))
      found.concat(RepeatedReads.unsure(files, calls, (@steady_results || {}).filter_map { |name, pure| name if pure }.to_set, read_only)).map(&:diagnostic) + CalendarWrites.of(files, calls, facts)
    end

    # The checker's calls, where a method of a model's record that a file of
    # the app defines goes by the class or module that defines it. The
    # checker names the record's interface, which says nothing of whose
    # body runs.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs paths: Array[String]
    #: (Project, Facts, Array[String]) -> Array[Parameters::Call]
    def calls_named(project, facts, paths)
      holders = {} #: Hash[String, String]
      facts.models.each do |model|
        methods = {} #: Hash[String, String]
        lines_of(facts, model.name).each { |namespace| namespace.defined_methods.each { methods[_1.name] ||= namespace.name unless _1.singleton } }
        [Signatures.record_interface(model.name), Signatures.unsaved_interface(model.name)].each do |interface|
          methods.each { |name, owner| holders["#{interface}##{name}"] = "::#{owner}##{name}" }
        end
      end
      project.calls(paths).map { |call| call.with(reached: call.reached.map { holders.fetch(_1, _1) }) }
    end

    # The app's classes and modules that Ruby asks for a method of the
    # class, in its order.
    # @rbs facts: Facts
    # @rbs name: String
    #: (Facts, String) -> Array[Facts::Namespace]
    def lines_of(facts, name)
      namespace = facts.namespace(name) or return []
      mixed = namespace.includes.flat_map { lines_of(facts, _1) }
      [*namespace.prepends.flat_map { lines_of(facts, _1) }, namespace, *mixed, *lines_of(facts, namespace.superclass.to_s)].uniq
    end

    # The declarations of the pure readers, of the methods that change
    # nothing, and for each writer that changes some readers alone the names
    # of those (ChangedReads).
    # @rbs facts: Facts
    #: (Facts) -> [Set[String], Set[String], Hash[String, Set[String]]]
    def readers(facts)
      pure, read_only = Signatures.reader_declarations(facts)
      # A guard's reader is written pure, and its test changes nothing.
      (@guards || []).each do |guard|
        pure << "::#{guard.owner}##{guard.reader}"
        read_only << "::#{guard.owner}##{guard.test}"
      end
      (@pure_results || []).each do |name|
        pure << name
        read_only << name
      end
      read_only.merge((@steady_results || {}).keys)
      # A column writer changes only its column and the belongs_to keyed by
      # it where the app holds the bodies the shipped contract checked.
      writes = {} #: Hash[String, Set[String]]
      writes = Signatures.column_writes(facts) unless Contracts.unwritten(@workspace.contracts, facts.bodies, Signatures::COLUMN_WRITE)
      [pure, read_only, writes]
    end

    # The diagnostics without the refusals of Grape's present that say
    # nothing for sure (Presented).
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    # @rbs facts: Facts
    #: (Array[[Diagnostic, (Call | Read)?]], Facts) -> Array[[Diagnostic, (Call | Read)?]]
    def presented(checked, facts)
      entities = Signatures.entity_reads(facts)
      return checked if entities.empty?

      # No request runs a query of a migration or a test.
      made = -> { @queried ||= QueryNames.of(@workspace.code_files.fetch(0).reject { |path, _| path.start_with?("db/", "test/", "spec/") }.values, facts) } #: ^() -> Set[String]
      checked.group_by { |diagnostic, _| diagnostic.path }.flat_map do |path, found|
        file = File.join(@workspace.root, path)
        Presented.of(found, File.file?(file) ? Inputs.text(file) : "", entities, facts, made)
      end
    end

    # What the project gave for the paths, each diagnostic in the model's
    # words where the facts explain it, with the denied claims among them.
    # A migration's refusal that stands on past columns alone is left out,
    # and so is a constant that the file's own require brings or that the file
    # writes at its top, a keyword that OpenStruct takes, and a view helper
    # that sigfactory's own signature mixes into a test. A nil that the lines
    # above rule out of a type with other classes went before, where the checker
    # said of the call without it (without_ruled_nils).
    # @rbs checked: Array[[Diagnostic, (Call | Read)?]]
    # @rbs facts: Facts
    # @rbs denied: Array[Diagnostic]
    # @rbs unsaved: Array[Unsaved::Note]
    # @rbs paths: Array[String]
    # @rbs past: PastColumns
    # @rbs answering: AnsweringClasses
    #: (Project, Array[[Diagnostic, (Call | Read)?]], Facts, Array[Diagnostic], Array[Unsaved::Note], Array[String], PastColumns, AnsweringClasses) -> Array[Diagnostic]
    def explained(project, checked, facts, denied, unsaved, paths, past, answering)
      reached = unsaved.map(&:reached)
      required = RequiredConstants.new(facts, -> { @workspace.other_texts([]) }) { text_of(_1) }
      joined = JoinedTables.new(facts) { text_of(_1) }
      structs = OpenStructs.new(-> { @workspace.other_texts([]) }) { text_of(_1) }
      given = GivenBlocks.new(-> { @workspace.other_texts([]) }) { text_of(_1) }
      loaded = LoadedMethods.new(-> { @workspace.other_texts([]) }) { text_of(_1) }
      settled = settled_locals(facts)
      cleared = ClearedColumns.new(facts, writers(facts)) { text_of(_1) }
      factories = FactoryNames.new { text_of(_1) }
      blocks = TestBlocks.new { text_of(_1) }
      gaps = LibraryGaps.new(writers(facts)) { text_of(_1) }
      wide = WideArguments.new(facts, ids: -> { WideArguments.plain_ids?(@workspace.other_texts([])) }) { text_of(_1) }
      # A Steepfile may ask for the checker's own word on these: that one stays.
      hints, checked = checked.partition { |diagnostic,| MissedNils.asked?(diagnostic) }
      kept = presented(checked, facts)
             .reject { |diagnostic, call| required.brought?(diagnostic) || joined.taken?(diagnostic, call) || DataInitializers.taken?(diagnostic, facts) { text_of(_1) } || StructInitializers.taken?(diagnostic, facts) { text_of(_1) } || CompactNames.top?(diagnostic, facts) { text_of(_1) } || structs.taken?(diagnostic) || structs.answered?(diagnostic) || given.given?(diagnostic) || cleared.cleared?(diagnostic) || answering.answers?(diagnostic) || loaded.brought?(diagnostic) || factories.answered?(diagnostic) || blocks.answered?(diagnostic) || (!TestNils.nil?(diagnostic) && (settled.settled?(diagnostic) || gaps.known?(diagnostic))) || own_mixin?(diagnostic, facts) }
             .filter_map { |diagnostic, call| past.settle(diagnostic, call) }
             .filter_map { |diagnostic, call| wide.settle(diagnostic, call) }
      needed = Needed.new((@decisions || Results::NONE).interfaces, Declarations.held_interfaces(@workspace.root))
      found = kept.map do |diagnostic, call|
        said = call ? Diagnosis.rewrite(diagnostic, call, facts, Unsaved.around(diagnostic.path, diagnostic.line, reached)) : diagnostic
        said.kind ? said : needed.rewrite(said) { text_of(diagnostic.path) }
      end
      among(found, denied.select { paths.empty? || paths.include?(_1.path) } + missed_nils(project, hints.map(&:first), facts))
    end

    # The hand-written types that leave out a nil which the code gives, each
    # at the line that says the type (MissedNils).
    # @rbs project: Project
    # @rbs hints: Array[Diagnostic]
    # @rbs facts: Facts
    #: (Project, Array[Diagnostic], Facts) -> Array[Diagnostic]
    def missed_nils(project, hints, facts)
      return [] if hints.empty?

      required = facts.models.flat_map { |model| model.associations.select { _1.macro == "belongs_to" && !_1.optional }.map { "::#{model.name}##{_1.name}" } }.to_set
      reached = {} #: Hash[[String, Integer, String], Array[String]]
      unless required.empty?
        # A record that a query gives has an interface of the model.
        project.calls(hints.map(&:path).uniq).each { |call| (reached[[call.path, call.line, call.name]] ||= []).concat(call.reached.map { _1.sub(/::_\w+(?=#)/, "") }) }
      end
      asked = ->(path, line, name) { (found = reached.fetch([path, line, name], [])).any? && found.all? { required.include?(_1.sub("#reload_", "#")) } } #: ^(String, Integer, String) -> bool
      writer = nil #: Signatures::Writer?
      above = lambda do |owner|
        (writer ||= Signatures::Writer.new(facts, declarations(project), outlines(project, facts), @workspace.contracts)).above(owner)
      end #: ^(String) -> Array[String]
      MissedNils.new(signature_texts, asked, above) { text_of(_1) }.findings(hints)
    end

    # Extending an individual object changes its singleton class, not
    # the ancestors of the integers. A mixin on the class itself can add
    # methods even when the application never defines their names.
    #: (String) -> bool
    def integer_mixin?(source)
      # A string of Ruby may install a module without a visible mixin call.
      return true if source.match?(/\b(?:#{ClosedWorld::STRING_EVALS.join("|")})\b/o)

      # The receiver might be 1.class or an alias from another file.
      return false unless ClosedWorld::MIXING.match?(source)

      mixed = Trees.of(source).value.breadth_first_search do |node|
        next false unless node.is_a?(Prism::CallNode)
        if ClosedWorld::SENDS.include?(node.name) || ClosedWorld::METHOD_OBJECTS.include?(node.name)
          first = node.arguments&.arguments&.first
          next true unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)

          next ClosedWorld::MIXING.match?(first.unescaped)
        end
        next false unless ClosedWorld::MIXERS.include?(node.name)
        next false if node.name == :extend

        target = node.receiver
        !target.is_a?(Prism::CallNode) || target.name != :singleton_class
      end
      !mixed.nil?
    end

    # A trace callback in another file may change a parameter between
    # its truth test and its read, even where the method has no block.
    # @rbs facts: Facts
    #: (Facts) -> bool
    def frames_exposed?(facts)
      texts = @workspace.other_texts([])
      texts.each_value.any? { BindingUses.traces?(_1) } || @workspace.binding_writer(texts, [], facts)&.blocks == false
    end

    #: (Facts) -> SettledLocals
    def settled_locals(facts)
      SettledLocals.new(writers(facts), exposed: -> { frames_exposed?(facts) }) { text_of(_1) }
    end

    # Whether the app may define a method of a name, on an object of the
    # class where that is given. A def in the body of another model is none of
    # a model that does not descend from it.
    # @rbs facts: Facts
    #: (Facts) -> ^(String, String?) -> bool
    def writers(facts)
      known = nil #: Array[Redefined::Definition]?
      models = facts.models.to_h { [_1.name, _1.superclass.delete_prefix("::")] }
      lambda do |name, owner|
        above = [owner].compact
        above << models.fetch(above.last) while models.key?(above.last) && !above.include?(models[above.last])
        definitions = (known ||= Redefined.definitions(@workspace.other_texts([])))
        definitions.any? do |one|
          next false unless ClosedWorld.gives?(one, name)

          owners = one.owners || [] #: Array[String]
          other = one.label == "def" && models.key?(owner) && owners.any? && owners.all? { models.key?(_1) && !above.include?(_1) }
          !other
        end
      end
    end

    # Whether the diagnostic says that a class which mixes in a view helper
    # is no view, in a signature sigfactory wrote. The app does mix it in, as
    # a test of the helper may, and the self type of the helper is
    # sigfactory's: no code of the app is wrong, and the file is not the
    # app's to change. The helper's methods stay on the class.
    # @rbs diagnostic: Diagnostic
    # @rbs facts: Facts
    #: (Diagnostic, Facts) -> bool
    def own_mixin?(diagnostic, facts)
      return false unless diagnostic.id == "RBS::ModuleSelfTypeError" && diagnostic.path.start_with?("#{Workspace::SIGNATURES}/")

      helper = text_of(diagnostic.path)&.lines&.[](diagnostic.line - 1)&.[](/\A\s*include ::(\S+)$/, 1)
      !helper.nil? && facts.namespace(helper)&.self_type == Signatures::VIEW
    end

    # The denied claims put among Steep's diagnostics, which come file by
    # file in the order Project reads the files: each goes in its file
    # before the first diagnostic that starts after it, so Steep's own
    # order stands.
    # @rbs found: Array[Diagnostic]
    # @rbs denied: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def among(found, denied)
      return found if denied.empty?

      steep = found.group_by(&:path)
      mine = denied.group_by(&:path)
      # Project orders the files as Pathname does, which reads a slash as
      # the lowest character.
      (steep.keys | mine.keys).sort_by { _1.tr("/", "\0") }.flat_map do |path|
        pending = (mine[path] || []).sort_by { [_1.line, _1.column] }
        merged = (steep[path] || []).flat_map do |diagnostic|
          earlier = pending.take_while { _1.line < diagnostic.line || (_1.line == diagnostic.line && _1.column < diagnostic.column) }
          pending = pending.drop(earlier.size)
          [*earlier, diagnostic]
        end
        merged + pending
      end
    end

    # @rbs result: Baseline::Result
    # @rbs shelf: bool
    #: (Baseline::Result, shelf: bool) -> String
    def summary(result, shelf:)
      printed = count(result.printed.size, "diagnostic")
      return printed unless shelf

      # Without the number, a run right after `baseline` looks as if the
      # command had failed to record what it still prints.
      kept_out = result.printed.count { !Baseline.holds?(_1) }
      "#{printed} (#{result.hidden} in the baseline#{"; #{kept_out} cannot go in it" unless kept_out.zero?})"
    end

    # @rbs number: Integer
    # @rbs noun: String
    #: (Integer, String) -> String
    def count(number, noun) = "#{number} #{noun}#{number == 1 ? "" : "s"}"

    # The decisions of the run, and the first signature file that is not as
    # the run would write it, nil when each is. The rounds write each
    # step's signatures for the checker to read, so where the kept
    # decisions do not hold for this code, they run on the app's own files,
    # which are put back when they come out otherwise.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs declared: Declarations
    # @rbs sources: Array[Outline::Namespace]
    #: (Project, Facts, Declarations, Array[Outline::Namespace]) -> [Results::Decisions, String?]
    def held_signatures(project, facts, declared, sources)
      kept = facts.infer_types ? @workspace.kept_decisions(project, facts) : Results::NONE
      if kept
        return [kept, @workspace.stale_signature(facts, declared, sources, kept, written: written(project, facts, declared), calls: @workspace.module_calls(project.checked_files), project:)]
      end

      decisions = Results::NONE #: Results::Decisions
      stale = @workspace.holding_signatures { _, decisions, = write_signatures(project, facts, declared, sources) }
      [decisions, stale]
    end

    # Only this report needs the origins of non-query calls.
    # @rbs json: bool
    #: (json: bool) -> Integer
    def roots(json:)
      prepared = prepare(frozen: false) or return 2
      project, _, _, _, _, _, decisions = prepared
      held = Workspace.held_by(decisions.variables)
      ranked = Unchecked.roots(project.queries(roots: true), held, held.empty? ? {} : @workspace.safer_loads(project.checked_files))
      ranked.each do |row|
        @out.puts(json ? JSON.generate(row.to_h) : "#{row.count}  #{row.root}  #{row.reason}. #{row.fix}")
      end
      @err.puts "#{count(ranked.sum(&:count), "call")} by first untyped receiver in the chain"
      0
    end

    # The methods where one line of RBS would settle the most calls, with
    # the line to start from. The tests count as callers and get no line.
    # A parameter that has a type is not where a call lost its own.
    # passed is a file that `sigtap report --json` wrote: what the tests gave
    # each parameter then stands beside the question.
    # @rbs json: bool
    # @rbs passed: String?
    #: (json: bool, ?passed: String?) -> Integer
    def lines(json:, passed: nil)
      begin
        values = passed ? PassedValues.read(File.read(passed, encoding: "UTF-8")) : PassedValues.new
      rescue SystemCallError, JSON::ParserError, KeyError => e
        @err.puts "sigfactory: #{passed} is no report of sigtap (`sigtap run --untyped --dir DIR -- COMMAND`, then `sigtap report DIR --json`): #{e.message}"
        return 2
      end
      prepared = prepare(frozen: false) or return 2
      project, facts, _, _, declared, sources = prepared
      texts = ruby_texts(project).reject { |path, _| path.start_with?("test/", "spec/") }
      methods = {} #: Hash[String, Facts::Method]
      (facts.namespaces + sources).each do |namespace|
        namespace.defined_methods.each { |method| methods["#{namespace.name}#{method.singleton ? "." : "#"}#{method.name}"] ||= method }
      end
      decided = @decisions || Results::NONE
      results = {} #: Hash[String, String]
      decided.methods.each do |row|
        (type = row.type) && results["#{row.owner.delete_prefix("::")}#{row.singleton ? "." : "#"}#{row.name}"] = type
      end
      settled = decided.parameters.select(&:type).to_set { "#{_1.owner.delete_prefix("::")}##{_1.method} #{_1.parameter}" }
      open, closed = declared.claims.methods.partition { |claim| claim.shapes.any? { _1.text.match?(/\buntyped\b|\(\?\)/) } }
      written = open.to_set { claimed(_1) }
      closed.each { |claim| methods[claimed(claim)]&.parameters&.each { settled << "#{claimed(claim)} #{_1.name}" } }
      advice = LineAdvice.new(texts, calls: project.calls(project.checked_files.select { Project.ruby?(_1) }), methods:, results:, written:, settled:)
      fitting = project.classes_answering(advice.asks.values.uniq)
      rows = advice.rows(fitting, passed: values, plain: project.plain_classes(fitting.values.flatten | values.names))
      rows.each { |row| @out.puts(json ? JSON.generate(row.to_h) : row.to_s) }
      @err.puts "#{count(rows.sum(&:count), "call")} of #{advice.untyped_calls} with an untyped receiver lead back to a parameter; " \
                "each count is the most a line can settle, since a call may meet the next untyped value behind it"
      0
    end

    # @rbs claim: FalseSignatures::Claims::Method
    #: (FalseSignatures::Claims::Method) -> String
    def claimed(claim) = "#{claim.owner.delete_prefix("::")}#{claim.singleton ? "." : "#"}#{claim.name}"

    # What the facts leave untyped and what the signatures leave out, by
    # the class or module each belongs to. A library's class or module that
    # no signature the app reads declares is counted by its library, after
    # the rest, unless all asks for each: an app with no RBS collection has
    # hundreds, and they would hide what the app can do something about.
    # A reason that holds many entries is printed once, at the first, for
    # the same cause: one line of code can hold every method of a gem. A
    # parameter with an interface alone is not untyped, so those stand apart,
    # after the rest of the app's own.
    # @rbs json: bool
    # @rbs all: bool
    #: (json: bool, ?all: bool) -> Integer
    def untyped(json:, all: false)
      project = open_project
      declared, facts = declared_facts(project)
      reasons = {} #: Hash[String, String]
      sources = @workspace.outlines(facts, project.checked_files, group_reasons: reasons)
      groups = reasons.map { |where, why| [where, Facts::Untyped.new(subject: "spec group", reason: why, fix: nil, library: nil)] } #: Array[[String, Facts::Untyped]]
      decisions = Results::NONE
      _, decisions, = write_signatures(project, facts, declared, sources) if facts.infer_types
      owned = facts.models.flat_map { |model| model.untyped.map { [model.name, _1] } } #: Array[[String, Facts::Untyped]]
      unread = facts.templates.filter_map do |template|
        reason = template.unread or next
        [template.path, Facts::Untyped.new(subject: "template", reason: "#{reason}, so the checker does not read it", fix: nil, library: nil)]
      end #: Array[[String, Facts::Untyped]]
      tests = if (reason = project.tests_unread)
                [*([[Init::STEEPFILE, Facts::Untyped.new(subject: "test/ and spec/", reason: "#{reason}, so the checker does not read the tests although check_tests is on",
                                                        fix: "add `check \"test\"` to the target that checks app/", library: nil)]] if facts.check_tests),
                 *([[Init::STEEPFILE, Facts::Untyped.new(subject: "db/", reason: "#{reason}, so the checker does not read db/ although check_db is on",
                                                        fix: "add `check \"db\"` to the target that checks app/", library: nil)]] if facts.check_db),
                 *([[Init::STEEPFILE, Facts::Untyped.new(subject: "config/, Rake tasks, and scripts", reason: "#{reason}, so the checker does not read them although check_scripts is on",
                                                        fix: "add `check \"config\"` and the other files to the target that checks app/", library: nil)]] if facts.check_scripts)]
              else
                []
              end #: Array[[String, Facts::Untyped]]
      rake = facts.rake_files
      raking = if rake && rake.extends.empty?
                 why = rake.skipped || (rake.error && "requiring #{RakeFiles::FEATURE} raised #{rake.error}") || "Rake extends main with nothing"
                 [[Init::STEEPFILE, Facts::Untyped.new(subject: "Rake files", reason: "#{why}, so the checker reads their top level as Object", fix: nil, library: nil)]]
               else
                 project.rake_files_unwrapped.map do |path, why|
                   [path, Facts::Untyped.new(subject: "Rake file", reason: "#{why}, so the checker reads its top level as Object, not as Rake's main", fix: nil, library: nil)]
                 end
               end #: Array[[String, Facts::Untyped]]
      unrun = (facts.library_files&.files || []).filter_map { |file| (why = file.reason) && [file.path, why] }.to_h #: Hash[String, String]
      running = unrun.merge(project.library_files_unwrapped).map do |path, why|
        [path, Facts::Untyped.new(subject: "top level", reason: "#{why}, so the checker reads it as Object", fix: nil, library: nil)] #: [String, Facts::Untyped]
      end
      reads = [] #: Array[Guards::Refusal]
      _, refusals = guarded_code(project, facts, declared, sources, [], reads:)
      guarding = refusals.map do |refusal|
        [refusal.callback.split("#").first.delete_prefix("::"),
         Facts::Untyped.new(subject: "callback #{refusal.callback.split("#").last} (#{refusal.path}:#{refusal.line})",
                            reason: "#{refusal.reason}, so the defs it runs before keep nil", fix: nil, library: nil)]
      end #: Array[[String, Facts::Untyped]]
      reads.each do |read|
        owner, _, name = read.callback.partition("#")
        guarding << [owner.delete_prefix("::"), Facts::Untyped.new(subject: "method #{name} (#{read.path}:#{read.line})", reason: read.reason, fix: nil, library: nil)]
      end
      writes = written(project, facts, declared)
      entries = owned + unread + tests + raking + running + groups + guarding + unsettled(project, facts) + Signatures.untyped(facts, declared, sources, @workspace.contracts, decisions, written: writes, calls: @workspace.module_calls(project.checked_files))
      held_back = Workspace.held_by(decisions.variables)
      safer = held_back.empty? ? {} : @workspace.safer_loads(project.checked_files) #: Hash[String, String]
      unless safer.empty?
        entries = entries.map do |owner, entry|
          place = held_back.fetch([owner, entry.subject.delete_prefix("instance variable ")], nil)
          [owner, place ? entry.with(fix: Workspace.freed_by(place, safer)) : entry] #: [String, Facts::Untyped]
        end
      end
      sorted = entries.each_with_index.sort_by { |(owner, _), index| [owner, index] }.map(&:first)
      alone = Interfaces.alone(decisions, Declarations.held_interfaces(@workspace.root))
      if json
        sorted.each { |owner, entry| @out.puts JSON.generate({ owner: owner, subject: entry.subject, reason: entry.reason, fix: entry.fix, library: entry.library }) }
        alone.each { |entry| @out.puts JSON.generate(entry.to_h) }
        return 0
      end

      counted, listed = all ? [[], sorted] : sorted.partition { |_, entry| entry.library }
      causes = all ? {} : listed.group_by { |_, entry| [entry.reason, entry.fix] }.select { |_, held| held.size > HELD_SHOWN } #: Hash[[String, String?], Array[[String, Facts::Untyped]]]
      listed.each do |owner, entry|
        cause = [entry.reason, entry.fix] #: [String, String?]
        held = causes.fetch(cause, nil)
        next if held&.empty?

        @out.puts "#{held ? holds(held) : "#{owner} #{entry.subject}"}: #{entry.reason}"
        @out.puts "  fix: #{entry.fix}" if entry.fix
        if held && (line = entry.reason[/\A(.+:\d+) may give it another body after the boot/, 1])
          readers = facts.models.flat_map { |model| model.attributes.map { |attribute| [model.name, attribute.name] } }.to_set
          blocked = held.filter_map do |held_owner, item|
            name = item.subject.delete_prefix("method ")
            [held_owner, name] if readers.include?([held_owner, name])
          end.uniq #: Array[[String, String]]
          unless blocked.empty?
            remaining = @workspace.without_late_line(writes, line)
            files = Signatures.of(facts, declared, sources, @workspace.contracts, decisions, written: remaining, calls: @workspace.module_calls(project.checked_files))
            count = blocked.count do |model, name|
              text = files.fetch(Signatures.path_of(model), "")
              text.split("\nend", 2).first.to_s.match?(/^  (?:%a\{pure\} )?def #{Regexp.escape(name)}: \(\) -> (?!.*\buntyped\b)/)
            end
            @out.puts "  #{line} alone blocks #{count} of these #{blocked.size} column readers"
          end
        end
        causes[cause] = [] if held
      end
      alone.each { @out.puts "#{_1.owner} #{_1.subject} has an interface alone, #{_1.interface}, since its class is not known: #{_1.reason}" }
      counted.group_by { |_, entry| entry.library.to_s }.sort.each do |library, found|
        @out.puts "#{library}: #{found.size} #{found.size == 1 ? "class or module" : "classes and modules"} that no signature the app reads declares, written untyped as the booted app reports them"
      end
      @out.puts "  sigfactory has no type of its own for them yet; sigfactory untyped --all lists each" unless counted.empty?
      0
    end

    # How many entries a reason that holds more names.
    HELD_SHOWN = 3 #: Integer

    # The entries one reason holds, as one subject.
    # @rbs held: Array[[String, Facts::Untyped]]
    #: (Array[[String, Facts::Untyped]]) -> String
    def holds(held)
      named = held.first(HELD_SHOWN).map { |owner, entry| "#{owner} #{entry.subject}" }
      "#{named.join(", ")}, and #{held.size - HELD_SHOWN} more (#{held.size} in all; --all lists each)"
    end
  end
end
