# frozen_string_literal: true

require "minitest/autorun"
require "sigfactory"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "collection_readers"
require_relative "shop_facts"
require_relative "accept" if ENV["SIGFACTORY_ACCEPT"]

# The invented app under test/fixture/shop, its facts (ShopFacts), and the
# ways a test reaches it: as files, as a booted app, or through exe/sigfactory.
# The shop has no RBS collection, as an app has after `sigfactory init`;
# Shop::Collection is the same shop with one.
#
# The shop is this repository's own code, and every copy lies in a folder of
# its own, so each would be asked about again. The name is written out, since
# bin/probe loads this file with the lib/ of a commit that may not have it.
ENV["SIGFACTORY_ALLOW_BOOT"] = "1"
module Shop
  DIR = File.expand_path("fixture/shop", __dir__)
  EXE = File.expand_path("../exe/sigfactory", __dir__)
  LIB = File.expand_path("../lib", __dir__)

  # The environment of a process outside sigfactory's bundle.
  UNBUNDLED = Bundler.unbundled_env.freeze

  # The shop as its first check leaves it: with the facts that this
  # sigfactory reads from it, which DIR does not hold.
  def self.dir
    raise Minitest::Skip, missing if missing && ENV["SIGFACTORY_FIXTURE"] != "required"

    ShopFacts.dir
  end

  def self.facts = @facts ||= Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))

  # The text of facts.json in the folder and of each gem's file beside it.
  def self.facts_files(folder) = Dir.glob("{facts.json,facts/*}", base: folder).sort.to_h { [_1, File.read(File.join(folder, _1))] }

  # What the shop's own signature files declare, over the core signatures
  # and the standard libraries the booted shop said it can call: what the
  # committed signatures were written around.
  def self.declarations = @declarations ||= Sigfactory::Declarations.read(DIR, [library])

  # The core signatures and the standard libraries the facts name, which
  # is all a signature the shop reads comes from but its own files.
  def self.library
    loader = RBS::EnvironmentLoader.new
    (facts.libraries&.loaded || []).each { loader.add(library: _1, version: nil) }
    loader
  end

  # The project of the shop, or of a copy, as the command opens it:
  # reading the standard libraries the facts name, which the Steepfile of
  # an app with no collection does not.
  def self.project(dir = DIR) = Sigfactory::Project.open(dir).tap { _1.reading(facts.libraries&.loaded || []) }

  # What the shop's test folder defines, read from its source as sigfactory
  # reads it: the Steepfile checks the folder and the autoloaders never
  # load it.
  def self.outlines = @outlines ||= Sigfactory::Workspace.new(DIR).outlines(facts, checked)

  # The facts of a run: with what sigfactory reads from the shop's texts, such
  # as the types of constants written with a literal.
  def self.run_facts = @run_facts ||= Sigfactory::Workspace.new(DIR).with_checked(facts, checked, declarations)

  # What each module of the shop can call on its self, as sigfactory reads
  # it from the checked files.
  def self.module_calls = @module_calls ||= Sigfactory::Workspace.new(DIR).module_calls(checked)

  # What the shop's texts write or define that takes a shipped type away, as
  # `sigfactory rbs` reads it.
  def self.written = @written ||= Sigfactory::Workspace.new(DIR).written_variables(checked, facts)

  def self.checked = @checked ||= Sigfactory::Project.open(DIR).checked_files

  # The shop's own signature files, by path, as an app keeps them.
  def self.app_signatures = Sigfactory::Declarations.app_files(DIR).to_h { [_1, File.read(File.join(DIR, _1))] }

  def self.missing = ShopFacts.missing

  # Skips a test that needs the booted fixture, or fails it when
  # SIGFACTORY_FIXTURE=required says the fixture must be there.
  def self.require!(test)
    reason = missing or return
    test.flunk("SIGFACTORY_FIXTURE=required, but #{reason}") if ENV["SIGFACTORY_FIXTURE"] == "required"
    test.skip(reason)
  end

  # Skips a test whose expected text follows from what Ruby itself
  # defines, such as the committed signatures, on a Ruby other than the one
  # that wrote them. They hold what Ruby defines where a library adds to
  # it, such as the methods of Pathname and Set, and that differs from one
  # Ruby to the next.
  def self.ruby!(test)
    test.skip("the fixture's signatures were written on Ruby #{ShopFacts::SIGNATURES_RUBY}, and this is Ruby #{Sigfactory::Inputs::RUBY}") unless ShopFacts::SIGNATURES_RUBY == Sigfactory::Inputs::RUBY
  end

  # A copy of the fixture to change. With a database, the copy can boot.
  # With collection, the copy is the shop that keeps an RBS collection.
  # Of the caches it holds only what the shop's boot read in the texts of the
  # gems, which every boot of a copy would read again in seconds.
  # What check prints of findings that nothing confirms, after the others.
  def self.not_confirmed(text) = "Not confirmed (#{text.lines.size}): sigfactory found no evidence of its own that these are faults.\n#{text}"

  def self.copy(dir, database: false, collection: false)
    Dir.children(self.dir).each { |entry| FileUtils.cp_r(File.join(self.dir, entry), dir) unless ShopFacts::LEFT_OUT.include?(entry) }
    Dir[File.join(dir, ".sigfactory/cache/*.json")].each { FileUtils.rm_f(_1) unless File.basename(_1) == "libraries.json" }
    FileUtils.rm_f(Dir[File.join(dir, "db/*.sqlite3*")])
    Collection.lay(dir) if collection
    FileUtils.cp(ShopFacts.database, File.join(dir, "db/development.sqlite3")) if database
    dir
  end

  # The shop with an RBS collection of its own, which sigfactory reads
  # where an app has one: the collection's two files, and the facts and
  # signatures the booted shop gives beside them. They need the collection
  # installed. The pure tests read the facts over a stand-in for the Rails
  # signatures.
  module Collection
    DIR = ShopFacts::COLLECTION
    FILES = ShopFacts::COLLECTION_FILES
    INSTALLED = ShopFacts::INSTALLED
    STUB = File.expand_path("support/rails.rbs", __dir__)
    MISSING = "the fixture's RBS collection is not installed (cd test/fixture/collection && BUNDLE_GEMFILE=../../../Gemfile bundle exec rbs collection install --frozen)"

    # The shop with the collection, as its first check leaves it.
    def self.dir
      CollectionReaders.reached!
      raise Minitest::Skip, MISSING unless File.directory?(INSTALLED) || ENV["SIGFACTORY_COLLECTION"] == "required"

      ShopFacts.collection_dir
    end

    def self.facts = @facts ||= Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))

    # What the shop's own signature files declare, over the core signatures
    # and the stand-in for the Rails ones.
    def self.declarations = @declarations ||= Sigfactory::Declarations.read(Shop::DIR, [library])

    # The core signatures, the libraries the probes name, and the stand-in.
    def self.library
      loader = RBS::EnvironmentLoader.new
      %w[date bigdecimal].each { loader.add(library: _1, version: nil) }
      loader.add(path: Pathname(STUB))
      loader
    end

    # Skips a test that type checks against the installed collection, or
    # fails it when SIGFACTORY_COLLECTION=required says it must be there.
    def self.require!(test)
      CollectionReaders.reached!
      Shop.require!(test)
      return if File.directory?(INSTALLED)

      test.flunk("SIGFACTORY_COLLECTION=required, but #{MISSING}") if ENV["SIGFACTORY_COLLECTION"] == "required"
      test.skip(MISSING)
    end

    # Gives a copy of the shop the collection's two files, and the
    # installed collection where there is one, linked rather than copied.
    # The facts and signatures in the copy stay those of the shop with no
    # collection, as in an app that has just added one.
    def self.name_in(dir)
      CollectionReaders.reached!
      FILES.each { FileUtils.cp(File.join(DIR, _1), dir) }
      File.symlink(INSTALLED, File.join(dir, ".gem_rbs_collection")) if File.directory?(INSTALLED)
    end

    # Turns a copy of the shop into the shop with the collection: its two
    # files, the installed collection, and the facts and signatures
    # sigfactory writes there.
    def self.lay(dir)
      name_in(dir)
      keep(File.join(self.dir, ".sigfactory"), File.join(dir, ".sigfactory"))
      FileUtils.rm_r(File.join(dir, "sig/sigfactory"))
      FileUtils.cp_r(File.join(self.dir, "sig/sigfactory"), File.join(dir, "sig/sigfactory"))
    end

    # Puts the facts of one folder, with the files of the gems, in the
    # place of those of another.
    def self.keep(from, to)
      FileUtils.rm_rf(File.join(to, "facts"))
      %w[facts.json facts].each { FileUtils.cp_r(File.join(from, _1), File.join(to, _1)) }
    end
  end

  # Slow fixture boots can cross the 30-second timer. Keep warnings,
  # errors and round reports visible even when they follow a timer line.
  def self.without_rbs_ticks(stderr)
    stderr.gsub(/^sigfactory rbs \(\d+s elapsed\) (?:reading project|reading declarations and app facts|generating signatures|checking signatures|reporting signatures)\n/, "")
  end

  # Runs the sigfactory command in dir, in sigfactory's own bundle. Returns the
  # exit status, stdout, and stderr. The command runs in a fork of this
  # process, which has sigfactory loaded: starting Ruby and loading it again
  # took 0.6 s of each of the suite's 48 runs. Shop.exe runs the file a
  # user runs. The line on the types that ends a run is left out unless a
  # test asks for it, since its counts move with every rule and few tests are
  # about them.
  def self.sigfactory(dir, *args, contracts: Sigfactory::Contracts.shipped, types: false)
    out, out_writer = IO.pipe
    err, err_writer = IO.pipe
    pid = fork do
      out.close
      err.close
      $stdout.reopen(out_writer)
      $stderr.reopen(err_writer)
      Dir.chdir(dir)
      status =
        begin
          Sigfactory::CLI.new(contracts: contracts).run(args)
        rescue SystemExit => e
          e.status
        rescue Exception => e # rubocop:disable Lint/RescueException
          $stderr.puts e.full_message(highlight: false)
          1
        end
      $stdout.flush
      $stderr.flush
      # exit! leaves Minitest's at_exit run to the parent.
      exit!(status)
    end
    out_writer.close
    err_writer.close
    texts = [out, err].map { |io| Thread.new { io.read.tap { io.close } } }.map(&:value)
    texts[1] = texts.fetch(1).gsub(/^sigfactory: types of \d+ places?: .*\n/, "") unless types
    texts[1] = without_rbs_ticks(texts.fetch(1)) if args.first == "rbs"
    [Process.wait2(pid).last.exitstatus, *texts]
  end

  # What `rbs validate` says against the app in dir, of the declarations
  # its sig folder writes, read beside its RBS collection; empty when it
  # says nothing. The command itself validates the collection's every
  # declaration too, which took 18 s and says nothing of sigfactory.
  # Where the app has no collection, the standard libraries the facts name
  # stand beside the app's files, as sigfactory reads them.
  def self.validation(dir)
    require "rbs/cli"
    options = RBS::CLI::LibraryOptions.new
    config = Pathname(dir) + "rbs_collection.yaml"
    if config.file? then options.config_path = config
    else
      options.config_path = nil
      options.libs.concat(Sigfactory::Workspace.new(dir).facts&.libraries&.loaded || [])
    end
    options.dirs << File.join(dir, "sig")
    env = RBS::Environment.from_loader(options.loader).resolve_type_names
    sig = File.join(dir, "sig", "")
    written = ->(decl) { decl.location&.buffer&.name.to_s.start_with?(sig) }
    tables = {
      class_decls: ->(entry) { entry.each_decl.any?(&written) },
      class_alias_decls: ->(entry) { written.(entry.decl) },
      interface_decls: ->(entry) { written.(entry.decl) },
      constant_decls: ->(entry) { written.(entry.decl) },
      global_decls: ->(entry) { written.(entry.decl) },
      type_alias_decls: ->(entry) { written.(entry.decl) }
    }
    # The command walks its environment's tables and looks other entries
    # up in them, so each table keeps every entry and walks the written.
    narrowed = env.dup
    tables.each do |name, written_entry|
      table = env.public_send(name).dup
      walked = table.select { |_, entry| written_entry.(entry) }
      table.define_singleton_method(:each) { |&block| walked.each(&block) }
      narrowed.define_singleton_method(name) { table }
    end
    command = RBS::CLI::Validate.allocate
    said = StringIO.new
    { env: narrowed, builder: RBS::DefinitionBuilder.new(env: env), validator: RBS::Validator.new(env: env),
      errors: Said.new(said) }.each { |name, value| command.instance_variable_set(:"@#{name}", value) }
    command.run
    said.string
  end

  # Where the command's errors go: a text, not the logger all tests share.
  class Said
    def initialize(io) = @io = io
    def add(error) = @io.puts(error.respond_to?(:detailed_message) ? error.detailed_message(highlight: false) : "#{error.message} (#{error.class})")
    def try = yield
    def finish = 0
  end

  # Runs exe/sigfactory itself in dir, as a user would.
  def self.exe(dir, *args)
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", LIB, EXE, *args, chdir: dir)
    [status.exitstatus, out, err]
  end
end

# A scratch project that type checks Ruby against the signatures of the
# shop's facts and the fixture's value classes, so it needs
# neither the app nor the network. With collection, the facts are those of
# the shop with an RBS collection, and a stand-in for the Rails signatures
# is where the collection would be.
module Probe
  STEEPFILE = <<~RUBY
    target :app do
      signature "sig"
      check "app"
    end
  RUBY

  COLLECTION_STEEPFILE = <<~RUBY
    target :app do
      signature "sig"
      check "app"
      library "date", "bigdecimal"
    end
  RUBY

  # Each diagnostic Steep reports on the given Ruby, as sigfactory prints it.
  # The shop's own signature files and the given RBS are the app's, so
  # sigfactory leaves out what they declare, as it does in an app. With
  # outlined, the Ruby is read as code the autoloaders do not load, and the
  # checker reads it with the notes Implements adds.
  def self.check(ruby, rbs: "", collection: false, facts: shop(collection), app: Shop.app_signatures, untyped: false, outlined: false, contracts: [])
    project(ruby, rbs: rbs, facts: facts, app: app, outlined: outlined, collection: collection, contracts: contracts) do |project|
      # As the command does: the code of the probe that the facts say runs
      # before a row is written is read as such.
      files = { "app/probe.rb" => ruby }
      notes, = Sigfactory::Unsaved.notes(files, Sigfactory::Unsaved.reached(files, facts.models))
      project.unsaved_at(notes.group_by(&:path).transform_values { |rows| rows.to_h { [_1.line, Sigfactory::Signatures.unsaved(_1.owner.delete_prefix("::"))] } })
      unsaved = notes.map(&:reached)
      found = project.diagnostics(untyped: untyped).map do |diagnostic, call|
        (call ? Sigfactory::Diagnosis.rewrite(diagnostic, call, facts, Sigfactory::Unsaved.around(diagnostic.path, diagnostic.line, unsaved)) : diagnostic)
      end
      # And the reads a change can make nil after their test.
      pure, read_only = Sigfactory::Signatures.reader_declarations(facts)
      writes = Sigfactory::Contracts.unwritten(contracts, facts.bodies, Sigfactory::Signatures::COLUMN_WRITE) ? {} : Sigfactory::Signatures.column_writes(facts)
      changed = Sigfactory::ChangedReads.of(files, project.calls, pure, read_only, writes, keys: Sigfactory::Signatures.association_keys(facts)).map(&:diagnostic)
      changed.empty? ? found : (found + changed).sort_by { [_1.path, _1.line, _1.column] }
    end
  end

  # What sigfactory unchecked reports on the given Ruby.
  def self.unchecked(ruby, rbs: "", collection: false, facts: shop(collection), app: Shop.app_signatures)
    project(ruby, rbs: rbs, facts: facts, app: app, collection: collection) { Sigfactory::Unchecked.of(_1.queries, facts) }
  end

  def self.shop(collection) = collection ? Shop::Collection.facts : Shop.facts

  def self.project(ruby, rbs:, facts:, app:, outlined: false, collection: false, contracts: [])
    Dir.mktmpdir do |dir|
      app.each { write(dir, _1, _2) }
      write(dir, "sig/rails.rbs", File.read(Shop::Collection::STUB)) if collection
      write(dir, "sig/probe.rbs", rbs)
      write(dir, "app/probe.rb", ruby)
      write(dir, "Steepfile", collection ? COLLECTION_STEEPFILE : STEEPFILE)
      project = Sigfactory::Project.open(dir)
      project.reading(facts.libraries&.loaded || []) unless collection
      declared = Sigfactory::Declarations.read(dir, project.libraries("sig/sigfactory/x.rbs"))
      outlines = outlined ? Sigfactory::Outline.of(ruby) : []
      Sigfactory::Signatures.of(facts, declared, outlines, contracts).each { write(dir, File.join("sig/sigfactory", _1), _2) }
      project.implementing(*Sigfactory::Signatures.known(facts, declared, outlines)) if outlined
      yield project
    end
  end

  def self.write(dir, path, text)
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), text)
  end
end
