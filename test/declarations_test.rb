# frozen_string_literal: true

require "test_helper"

# The library signatures are the slow part of reading what is declared, and
# they change only when a file the loaders read changes. A cache keyed by
# those files stands in for them, and never for anything else.
class DeclarationsTest < Minitest::Test
  STEEPFILE = <<~RUBY
    target :app do
      signature "sig"
      check "app"
    end
  RUBY

  SOURCE = <<~YAML
    source:
      type: git
      name: ruby/gem_rbs_collection
      revision: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
      remote: https://example.invalid/collection.git
      repo_dir: gems
  YAML

  # A file of the app's that opens a module for one method makes it no
  # library's, and it may open a library's too.
  def test_a_module_that_the_app_alone_declares_is_no_librarys
    Dir.mktmpdir do |dir|
      Probe.write(dir, "sig/app.rbs", "module Stamped\n  def code: () -> String\nend\nmodule Comparable\n  def code: () -> String\nend\nmodule Ordered = Comparable\nmodule Marked = Stamped\nclass Shelf\nend\n")
      declared = Sigfactory::Declarations.read(dir, [RBS::EnvironmentLoader.new])
      assert_equal %w[Comparable Ordered], %w[Stamped Comparable Ordered Marked Shelf String Nowhere].select { declared.library_module?(_1) }
    end
  end

  # A collection of one invented gem in two versions, and a lock that picks
  # one of them, as `rbs collection install` leaves it: each version beside
  # the metadata Steep checks it against.
  def collection(dir, version)
    { "1.0" => "class LanternLedger\n  def total: () -> Integer\nend\n",
      "2.0" => "class LanternLedger\n  def balance: () -> Integer\nend\n" }.each do |number, rbs|
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/#{number}/lantern_ledger.rbs", rbs)
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/#{number}/.rbs_meta.yaml", "name: lantern_ledger\nversion: '#{number}'\n#{SOURCE}")
    end
    Probe.write(dir, "rbs_collection.yaml", "sources: []\npath: .gem_rbs_collection\n")
    lock(dir, version)
    Probe.write(dir, "Steepfile", STEEPFILE)
    Probe.write(dir, "sig/app.rbs", "class Shelf\nend\n")
  end

  def lock(dir, version)
    gem = "- name: lantern_ledger\n  version: '#{version}'\n#{SOURCE.gsub(/^/, "  ")}"
    Probe.write(dir, "rbs_collection.lock.yaml", "---\npath: \".gem_rbs_collection\"\ngems:\n#{gem}")
  end

  def read(dir, cache: File.join(dir, ".sigfactory/cache/declarations.json"))
    libraries = Sigfactory::Project.open(dir).libraries("sig/sigfactory/x.rbs")
    Sigfactory::Declarations.read(dir, libraries, cache: cache)
  end

  # What the loaders' own walk gives, added in the order it gives it: the
  # app's files first, then each library file.
  def walked(dir, libraries)
    declarations = Sigfactory::Declarations.new
    Sigfactory::Declarations.app_files(dir).each do |path|
      buffer = RBS::Buffer.new(name: Pathname(path), content: File.read(File.join(dir, path), encoding: "UTF-8"))
      directives, decls = Sigfactory::Declarations.parse(buffer)
      declarations.add(decls, app: true, directives: !directives.empty?)
    end
    libraries.each { |loader| loader.each_signature { |_s, _p, _b, decls, _d| declarations.add(decls) } }
    declarations
  end

  # Some readers empty the list they get as they read it.
  def test_the_kept_declarations_of_a_text_are_each_callers_own_list
    text = "class Crate\nend\nclass Lid\nend\n"
    first = Sigfactory::Declarations.kept("sig/crate.rbs", text)
    names = first.map { _1.name.to_s }
    first.clear
    again = Sigfactory::Declarations.kept("sig/crate.rbs", text)
    assert_equal %w[Crate Lid], names
    assert_equal names, again.map { _1.name.to_s }
    assert_equal ["Lid"], Sigfactory::Declarations.kept("sig/crate.rbs", "class Lid\nend\n").map { _1.name.to_s }
  end

  def test_the_cache_holds_what_the_loaders_read
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      libraries = Sigfactory::Project.open(dir).libraries("sig/sigfactory/x.rbs")
      expected = walked(dir, libraries)
      cache = File.join(dir, ".sigfactory/cache/declarations.json")
      # Thousands of classes: a failure names the read, not its contents.
      assert expected == Sigfactory::Declarations.read(dir, libraries), "a read without the cache differs"
      assert expected == Sigfactory::Declarations.read(dir, libraries, cache: cache), "the read that wrote the cache differs"
      assert File.file?(cache)
      assert expected == Sigfactory::Declarations.read(dir, libraries, cache: cache), "the read from the cache differs"
    end
  end

  # The names of the numbers that code may write, which a length of time
  # may take the place of (DurationSums.given).
  def test_the_numbers_with_a_writer
    declared = Sigfactory::Declarations.new
    declared.add(RBS::Parser.parse_signature(<<~RBS).last)
      class LanternLedger
        attr_accessor oil: Integer
        attr_reader wicks: Integer
        attr_accessor glass: String
        attr_accessor self.shelf: Integer
        def height: () -> (Float | Integer)
        def height=: (Float) -> Float
        def name: () -> String
        def name=: (String) -> String
        def total: () -> Integer
      end
      class LanternPole
        attr_writer wicks: Integer
        def height: () -> Integer
        alias depth height
        alias depth= height=
      end
    RBS
    assert_equal %w[depth height oil wicks], declared.written_numbers.sort
  end

  def test_a_read_with_the_same_files_takes_the_cache
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      read(dir)
      cache = File.join(dir, ".sigfactory/cache/declarations.json")
      written = JSON.parse(File.read(cache, encoding: "UTF-8"))
      written["entries"]["LanternLedger"]["members"] << %w[instance planted]
      File.write(cache, JSON.generate(written))
      assert read(dir).member?("LanternLedger", :instance, "planted")
    end
  end

  # A type alias is a member of the class or module it is written in, so
  # sigfactory names it only where a signature has it. The cache keeps it
  # as it keeps a method. An alias at the top level belongs to none.
  def test_the_methods_that_take_a_block_in_every_overload
    text = <<~RBS
      class Lantern
        def burn: [A] (?Integer hours) { (Lantern) -> A } -> A
        def dim: () { () -> void } -> void | (Integer) { () -> void } -> void
        def each: () { () -> void } -> void | () -> Enumerator[Integer, void]
        def self.lit: () { () -> void } -> void
        def wait: () ?{ () -> void } -> void
        def wick: () -> String
        alias glow burn
        alias cord wick
      end
    RBS
    read = Sigfactory::Declarations.new.add(Sigfactory::Declarations.parse(RBS::Buffer.new(name: "a.rbs", content: text)).last)
    assert_equal Set["burn", "dim", "lit", "glow"], read.taking_blocks
  end

  def test_the_pure_readers_are_the_attributes_and_the_marked_methods
    text = <<~RBS
      class Lantern::Post
        attr_reader wick: String?
        attr_writer oil: Integer
        attr_accessor self.lit: bool?
        %a{pure} def glass: () -> String?
        def glow: %a{pure} () -> String?
        def wind: () -> String?
        alias cord wick
        alias gust wind
        interface _Lamp
          %a{pure} def shade: () -> Integer?
        end
      end
    RBS
    buffer = RBS::Buffer.new(name: Pathname("a.rbs"), content: text)
    declared = Sigfactory::Declarations.new.add(Sigfactory::Declarations.parse(buffer).last)
    assert_equal Set["::Lantern::Post#wick", "::Lantern::Post.lit", "::Lantern::Post#glass", "::Lantern::Post#glow", "::Lantern::Post#cord", "::Lantern::Post::_Lamp#shade"], declared.pure
  end

  # RBS takes no second declaration of an alias, so sigfactory asks for the
  # name an alias stands for, read where the alias is written: a neighbor
  # first, through another alias, and never the alias itself.
  def test_an_alias_answers_for_what_it_stands_for
    text = <<~RBS
      module Lantern
        class Glass[T]
          def shine: () -> T
        end
        class Pane = Glass
        class Lamp = Pane
        class Glow = ::Glow
        class Wick = Oil
      end
      class Glow
        include Lamps
      end
      module Lamps
        def burn: () -> void
      end
      class Loop = Round
      class Round = Loop
      class Glass
      end
    RBS
    entries = Sigfactory::Declarations.new.add(Sigfactory::Declarations.parse(RBS::Buffer.new(name: "a.rbs", content: text)).last).entries
    # As a library's come, from the cache or not.
    read = Sigfactory::Declarations.new.absorb(entries)
    assert_equal %w[Lantern::Glass Lantern::Glass Lantern::Glass Glow], %w[Lantern::Glass Lantern::Pane Lantern::Lamp Lantern::Glow].map { read.real_name(_1) }
    assert_equal ["T"], read.type_params("Lantern::Lamp")
    assert read.member?("Lantern::Lamp", :instance, "shine")
    assert read.answers?("Lantern::Glow", :instance, "burn")
    assert_equal "Lantern::Wick", read.real_name("Lantern::Wick")
    assert read.alias?(read.real_name("Loop"))
  end

  def test_a_type_alias_is_a_member_of_where_it_is_written
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/1.0/entries.rbs",
                  "class LanternLedger\n  type entry = Integer\n  module Pages\n    type t = String\n  end\nend\ntype loose = Symbol\n")
      2.times do
        declared = read(dir)
        assert declared.member?("LanternLedger", :type, "entry")
        assert declared.member?("LanternLedger::Pages", :type, "t")
        refute declared.member?("LanternLedger", :type, "t")
        refute declared.member?("LanternLedger", :instance, "entry")
        refute declared.declared?("loose")
      end
    end
  end

  # A record's interface gives a method that hands its receiver on the
  # overloads a declaration at the top writes, with its names made
  # absolute, the overloads of the method an alias copies, and nothing for
  # a private method, which no interface can hold. The cache keeps them.
  def test_overloads_of_methods_that_hand_the_receiver_on
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/1.0/entries.rbs", <<~RBS)
        module Lamp
          def shine: () { (self) -> void } -> self
          def wrap: (Wick wick) -> self
          alias glow shine
          private def kindle: () -> self
          def initialize_copy: (self other) -> self
          private
          def snuff: () -> self
        end
        class Wick
        end
        class LanternLedger
          include Lamp
          def cord: (Hold hold) -> self
          class Hold
          end
        end
      RBS
      2.times do
        declared = read(dir)
        lamp = declared.instance_overloads("Lamp")
        assert_equal "() { (self) -> void } -> self", lamp["shine"]
        assert_equal "(::Wick wick) -> self", lamp["wrap"]
        assert_equal lamp["shine"], lamp["glow"]
        %w[kindle initialize_copy snuff].each { |name| assert lamp.key?(name) && lamp[name].nil?, name }
        ledger = declared.instance_overloads("LanternLedger")
        assert ledger.key?("cord") && ledger["cord"].nil?, "Hold may mean LanternLedger::Hold"
        assert_equal lamp["shine"], ledger["shine"]
      end
    end
  end

  def test_a_changed_lock_reads_the_libraries_again
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      assert read(dir).member?("LanternLedger", :instance, "total")
      lock(dir, "2.0")
      declared = read(dir)
      assert declared.member?("LanternLedger", :instance, "balance")
      refute declared.member?("LanternLedger", :instance, "total")
    end
  end

  def test_a_changed_library_file_reads_the_libraries_again
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      read(dir)
      Probe.write(dir, ".gem_rbs_collection/lantern_ledger/1.0/lantern_ledger.rbs", "class LanternLedger\n  def due: () -> Integer\nend\n")
      declared = read(dir)
      assert declared.member?("LanternLedger", :instance, "due")
      refute declared.member?("LanternLedger", :instance, "total")
    end
  end

  # The app's own files are read every time, and win over nothing in the
  # cache: a class the app declares is declared whatever the cache holds.
  def test_the_apps_own_files_are_never_cached
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      refute read(dir).declared?("Crate")
      Probe.write(dir, "sig/app.rbs", "class Crate\nend\n")
      declared = read(dir)
      assert declared.declared?("Crate")
      refute declared.declared?("Shelf")
    end
  end

  def test_a_cache_that_does_not_parse_is_read_again
    Dir.mktmpdir do |dir|
      collection(dir, "1.0")
      Probe.write(dir, ".sigfactory/cache/declarations.json", "{")
      assert read(dir).member?("LanternLedger", :instance, "total")
      assert_equal "*\n", File.read(File.join(dir, ".sigfactory/cache/.gitignore"))
    end
  end
end

# What the app's own signature files claim, read as RBS reads them: names
# resolved through the declarations around them, visibility by the
# sections and RBS's own rules, and each claim at the place it is written.
class DeclarationsClaimsTest < Minitest::Test
  CRATE = <<~RBS
    class Crate < Box
      include Stackable
      include _Countable
      extend Ordering
      SIZES: Array[Integer]
      attr_reader label: String
      attr_accessor weight: Integer
      def initialize: (String label) -> void
      def fill: (Integer count, ?String note, *Integer more, size: Integer, ?color: String, **untyped) -> void
              | (?) -> void
      def self.stack: () -> Crate
      def self?.measure: (Integer) -> Integer
      alias tag label
      private
      def seal: () -> void
      public def open: () -> void

      class Lid < Box
      end
    end
    module Stackable end
    module Ordering end
    class Box end
    class Box2 = Box
    class Pallet < Box2
    end
    class Bin < Shelf
    end
    LIMIT: Integer
    Crate::Lid::DEPTH: Integer
  RBS

  def claims(files, known: ->(_) { false })
    Dir.mktmpdir do |dir|
      files.each { Probe.write(dir, _1, _2) }
      Sigfactory::Declarations.read(dir, []).claims(known)
    end
  end

  def at(line, column) = Sigfactory::FalseSignatures::Place.new(path: "sig/crate.rbs", line: line, column: column)

  def test_each_class_and_module_is_claimed_where_it_is_declared
    assert_equal [["Crate", "class", at(1, 0)], ["Crate::Lid", "class", at(18, 2)], ["Stackable", "module", at(21, 0)],
                  ["Ordering", "module", at(22, 0)], ["Box", "class", at(23, 0)], ["Pallet", "class", at(25, 0)], ["Bin", "class", at(27, 0)]],
                 claims({ "sig/crate.rbs" => CRATE }).namespaces.map { [_1.name, _1.kind, _1.at] }
  end

  # An interface is no module, an alias's name is not its class's, and a
  # name that resolves to nothing declared names nothing to hold against
  # the app, so none of them has a name.
  def test_a_superclass_and_a_mixin_are_claimed_by_the_name_rbs_resolves
    assert_equal [["Crate", "superclass", "Box"], ["Crate", "include", "Stackable"], ["Crate", "include", nil], ["Crate", "extend", "Ordering"],
                  ["Crate::Lid", "superclass", "Box"], ["Pallet", "superclass", nil], ["Bin", "superclass", nil]],
                 claims({ "sig/crate.rbs" => CRATE }).relations.map { [_1.owner, _1.how, _1.name] }
  end

  def test_a_name_resolves_innermost_first_and_through_what_other_signatures_declare
    rbs = "module Depot\n  class Box end\n  class Crate < Box\n  end\nend\nclass Box end\nclass Bin < Shelf\nend\n"
    assert_equal [%w[Depot::Crate superclass Depot::Box], %w[Bin superclass Shelf]],
                 claims({ "sig/depot.rbs" => rbs }, known: ->(name) { name == "Shelf" }).relations.map { [_1.owner, _1.how, _1.name] }
  end

  # A `use` changes what a written name means in its file.
  def test_a_file_with_directives_names_no_superclass_or_mixin
    claimed = claims({ "sig/depot.rbs" => "use Depot::*\nclass Crate < Box\n  include Stackable\nend\n", "sig/box.rbs" => "class Box end\nmodule Stackable end\n" })
    assert_equal [["Crate", "superclass", nil], ["Crate", "include", nil]], claimed.relations.map { [_1.owner, _1.how, _1.name] }
    assert_equal %w[Box Stackable Crate], claimed.namespaces.map(&:name)
  end

  def test_constants_are_claimed_of_the_class_or_module_that_holds_them
    assert_equal [["Crate", "SIZES", at(5, 2)], ["Object", "LIMIT", at(29, 0)], ["Crate::Lid", "DEPTH", at(30, 0)]],
                 claims({ "sig/crate.rbs" => CRATE }).constants.map { [_1.owner, _1.name, _1.at] }
  end

  # initialize is private and `def self?.x` is both, as RBS reads them; an
  # alias says nothing of its visibility; `(?)` claims no parameters.
  def test_methods_are_claimed_with_their_visibility_and_the_calls_each_overload_allows
    methods = claims({ "sig/crate.rbs" => CRATE }).methods.map { [_1.name, _1.singleton, _1.visibility, _1.shapes.map(&:text), _1.at.line] }
    assert_equal [["label", false, "public", ["()"], 6], ["weight", false, "public", ["()"], 7], ["weight=", false, "public", ["(Integer)"], 7],
                  ["initialize", false, "private", ["(String label)"], 8],
                  ["fill", false, "public", ["(Integer count, ?String note, *Integer more, size: Integer, ?color: String, **untyped)"], 9],
                  ["stack", true, "public", ["()"], 11], ["measure", true, "public", ["(Integer)"], 12], ["measure", false, "private", ["(Integer)"], 12],
                  ["tag", false, nil, [], 13], ["seal", false, "private", ["()"], 15], ["open", false, "public", ["()"], 16]], methods
  end

  def test_an_overload_says_the_calls_it_allows
    fill = claims({ "sig/crate.rbs" => CRATE }).methods.find { _1.name == "fill" }
    assert_equal [{ required: 1, optional: 1, rest: true, trailing: 0, required_keywords: ["size"], optional_keywords: ["color"], keyword_rest: true, at: at(9, 12) }],
                 fill.shapes.map { _1.to_h.except(:text) }
  end

  def test_the_request_names_each_class_or_module_and_what_is_claimed_of_it
    request = claims({ "sig/crate.rbs" => CRATE }).request
    assert_equal({ instance: %w[fill initialize label measure open seal tag weight weight=], singleton: %w[measure stack], constants: %w[SIZES], ancestors: true },
                 request["Crate"].to_h)
    assert_equal({ instance: [], singleton: [], constants: %w[LIMIT], ancestors: false }, request["Object"].to_h)
    assert_equal %w[Bin Box Crate Crate::Lid Object Ordering Pallet Stackable], request.keys
  end

  # A mixin is asked about by its owner's ancestors even where its name
  # resolves to nothing, so what other files declare never changes what
  # the app is asked.
  def test_a_mixin_asks_for_its_owners_ancestors_whatever_it_names
    request = claims({ "sig/depot.rbs" => "class Crate\n  include Unknown\nend\nclass Lid < Unknown\nend\n" }).request
    assert_equal [true, false], [request["Crate"].ancestors, request["Lid"].ancestors]
  end

  def test_the_names_that_some_text_declares_never_to_return
    texts = ["module Kernel\n  def stop!: () -> bot\n  alias halt stop!\n  def go: () -> void\nend\n", "class Box\n  def self.fail: (Integer) -> bot | () -> nil\n  alias size length\nend\n", "class Crate\n  alias quit halt\n  def each: () { () -> bot } -> void\nend\n"]
    assert_equal Set[:stop!, :halt, :fail, :quit], Sigfactory::Declarations.stopping(texts)
    assert_empty Sigfactory::Declarations.stopping(["class Box\n  def go: () -> void\nend\n"])
  end

  def test_an_answer_is_asked_again_once_another_declaration_comes
    read = Sigfactory::Declarations.new
    read.add(Sigfactory::Declarations.kept("sig/a.rbs", "class Crate\n  include Lids\nend\nmodule Lids\nend\n"))
    refute read.answers?("Crate", :instance, "seal")
    read.add(Sigfactory::Declarations.kept("sig/b.rbs", "module Lids\n  def seal: () -> void\nend\n"))
    assert read.answers?("Crate", :instance, "seal")
    refute read.answers?("Crate", :instance, "open")
    read.absorb(Sigfactory::Declarations.new.add(Sigfactory::Declarations.kept("sig/c.rbs", "module Lids\n  def open: () -> void\nend\n")).entries)
    assert read.answers?("Crate", :instance, "open")
  end
end
