# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# A project with one gemspec and no bin/rails: sigfactory reads its text
# and runs none of its code. The gem here is invented, written into a
# temporary folder. The test passes with each checker: CI runs scarp, and
# SIGFACTORY_CHECKER=steep runs Steep.
class PlainProjectTest < Minitest::Test
  GEMSPEC = <<~RUBY
    Gem::Specification.new do |spec|
      spec.name = "crate"
      spec.version = "0.1.0"
      spec.summary = "An invented gem"
      spec.authors = ["Nobody"]
      spec.files = Dir["lib/**/*.rb"]
    end
  RUBY

  def test_a_plain_gem_constructor_can_take_an_input_from_an_outside_caller
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p([File.join(root, "config"), File.join(root, "lib")])
      File.write(File.join(root, "crate.gemspec"), GEMSPEC)
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(root, "lib/crate.rb"), <<~RUBY)
        class Crate
          def initialize(value) = @value = value
          attr_reader :value

          def self.sample = new(1)
        end
      RUBY
      status, out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, "#{out}#{err}"
      rbs = File.read(File.join(root, "sig/sigfactory/crate.rbs"))
      assert_match(/def initialize: \((?:top|untyped) value\)/, rbs)
      assert_match(/def value: .* -> untyped$/, rbs)
    end
  end

  def test_a_plain_gem_still_locates_calls_that_leak_past_a_handwritten_constructor
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p([File.join(root, "config"), File.join(root, "lib"), File.join(root, "sig/hand")])
      File.write(File.join(root, "crate.gemspec"), GEMSPEC)
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(root, "Steepfile"), "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n")
      File.write(File.join(root, "lib/crate.rb"), <<~RUBY)
        class Crate
          def initialize(value = 1) = @value = value
        end
        Crate.public_send(["n", "ew"].join, 1)
      RUBY
      File.write(File.join(root, "sig/hand/crate.rbs"), <<~RBS)
        class Crate
          def initialize: (?String value) -> void
        end
      RBS
      status, out, err = Shop.sigfactory(root, "assumed", "--leaks", "--json")
      assert_equal 0, status, "#{out}#{err}"
      assert_match(/lib\/crate\.rb:4/, out)
    end
  end

  CRATE = <<~RUBY
    require "json"
    require_relative "crate/parcel"

    # Running this file would fail: sigfactory never runs it.
    raise "sigfactory ran the project's code"

    module Crate
      class Shelf
        FIELDS = %i[a b].freeze
        Loose = Struct.new(*FIELDS)
        Spot = Struct.new(:row, :column, keyword_init: true)

        def initialize(name)
          @name = name
        end

        def to_json(*) = JSON.generate({ name: @name })

        define_method(:label) { @name.upcase }

        def method_missing(name, *args) = super
      end
    end
  RUBY

  PARCEL = <<~RUBY
    module Crate
      Parcel = Data.define(:weight, :tag) do
        def heavy? = weight > 10
      end
    end
  RUBY

  USE = <<~RUBY
    module Crate
      module Use
        def self.run
          parcel = Parcel.new(weight: 1, tag: "x")
          parcel.with(weight: 2).to_h
          Parcel.members
          Parcel[1, "y"].heavy?
          Shelf::Spot.new(row: 1).to_h
          Shelf::Loose.new(1, 2)
          Parcel.new(1)
        end
      end
    end
  RUBY

  # One text that a reader stumbled over ended the whole run, with no type
  # for any other file: a body that holds nothing, and a call whose first
  # twelve bytes end inside a character.
  def test_no_text_that_ruby_takes_ends_the_run
    ["def go = ()", "def go = eval(euc(\"こんにちは\"))\n  def first = [1].first"].each do |body|
      Dir.mktmpdir do |dir|
        root = File.realpath(dir)
        FileUtils.mkdir_p([File.join(root, "config"), File.join(root, "lib")])
        File.write(File.join(root, "crate.gemspec"), GEMSPEC)
        File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
        File.write(File.join(root, "lib/odd.rb"), "class Odd\n  #{body}\nend\n")
        status, out, err = Shop.sigfactory(root, "init")

        assert_equal 0, status, "#{out}#{err}"
        assert_path_exists File.join(root, "sig/sigfactory/odd.rbs")
      end
    end
  end

  # Ruby's Singleton gives each class that includes it `instance`. Another
  # module of that name gives nothing.
  def test_a_class_that_includes_singleton_answers_instance
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      Probe.write(root, "lib/crate/settings.rb", <<~RUBY)
        require "singleton"

        module Crate
          class Settings
            include Singleton
            def level = 1
          end

          class Loud < Settings; end

          module Quiet
            module Singleton; end

            class Settings
              include Singleton
            end
          end

          def self.right = [Settings.instance.level, Loud.instance.level]
          def self.misspelled = Settings.instance.levle
          def self.other = Quiet::Settings.instance
        end
      RUBY
      status, out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      found = out.lines.grep(%r{\Alib/crate/settings\.rb.*does not have method}).map { [_1[/:(\d+):/, 1].to_i, _1[/Type `([^`]+)`/, 1]] }
      assert_equal [[20, "::Crate::Settings"], [21, "singleton(::Crate::Quiet::Settings)"]], found, out + err
    end
  end

  def test_init_rbs_and_check_read_a_gem_from_its_text
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      status, out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      assert_includes out, "wrote Steepfile\n"
      assert_includes out, "added library \"json\" to Steepfile\n"
      assert_includes out, "wrote .sigfactory/facts.json (0 models)\n"
      assert_equal Sigfactory::Init::PLAIN_CONFIG, File.read(File.join(root, "config/sigfactory.rb"))

      facts = Sigfactory::Facts.load(File.join(root, Sigfactory::Workspace::FACTS))
      assert_equal "text", facts.read_from
      assert_empty facts.namespaces
      assert_equal ["json"], facts.libraries&.loaded

      assert_equal <<~RBS, File.read(File.join(root, "sig/sigfactory/crate/parcel.rbs"))
        # Generated by sigfactory from .sigfactory/facts.json. Do not edit: run `sigfactory rbs`.
        class ::Crate::Parcel < ::Data
          def weight: () ?{ (?) -> untyped } -> untyped
          def tag: () ?{ (?) -> untyped } -> untyped
          def self.new: (untyped weight, untyped tag) ?{ (?) -> untyped } -> instance
                      | (weight: untyped, tag: untyped) ?{ (?) -> untyped } -> instance
          def self.`[]`: (untyped weight, untyped tag) ?{ (?) -> untyped } -> instance
                       | (weight: untyped, tag: untyped) ?{ (?) -> untyped } -> instance
          def self.members: () -> ::Array[::Symbol]
          def heavy?: () ?{ (?) -> untyped } -> untyped
        end
      RBS
      assert_includes File.read(File.join(root, "sig/sigfactory/crate/shelf.rbs")), "  Loose: untyped\n"

      # Only the call the records do not take is refused.
      status, out, = Shop.sigfactory(root, "check", "--no-baseline")
      assert_equal 1, status
      assert_equal ["lib/crate/use.rb:10:6: [error] Cannot find compatible overloading of method `new` of type `singleton(::Crate::Parcel)`"],
                   out.lines(chomp: true).grep(/\[error\]/)

      _, out, = Shop.sigfactory(root, "untyped")
      assert_equal <<~TEXT, out
        Crate::Shelf Struct class Loose (lib/crate.rb:10): its members are not written as literal symbols, so sigfactory writes the constant untyped
        Crate::Shelf method label (define_method) (lib/crate.rb:19): define_method makes it when the code runs, so sigfactory leaves it out
        Crate::Shelf method_missing (lib/crate.rb:21): it answers names that no def spells, so sigfactory declares none of them
      TEXT
    end
  end

  # The checker reports such a comment at a place in the RBS of the
  # comment, not in the Ruby: the counts must still come.
  def test_stats_counts_a_file_whose_type_comment_names_no_known_type
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/basket.rb"), <<~RUBY)
        class Basket
          def label
            items = [] #: Array[json]
            items.size.to_s
          end
        end
      RUBY
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      status, out, err = Shop.sigfactory(root, "stats", "--json", "lib/basket.rb")
      assert_equal 0, status, err
      calls = JSON.parse(out).fetch("call_coverage")
      assert_equal [0, false], calls.values_at("unread", "incomplete"), out
      assert_equal 2, calls.fetch("total"), out
    end
  end

  # One line that takes a method object of a computed name holds every
  # method: untyped prints it once, with how many it holds, and results.json
  # keeps the same short reason. --all and --json give a row for each.
  def test_untyped_prints_a_reason_that_holds_many_methods_once
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/basket.rb"), <<~RUBY)
        class Basket
          def one = 1.to_s
          def two = 2.to_s
          def three = 3.to_s
          def four = 4.to_s
          def five = 5.to_s
          def look(name) = self.class.instance_method(name)
        end
      RUBY
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      cause = "lib/basket.rb:7 may give any name to a method that defines methods or runs code"
      status, out, err = Shop.sigfactory(root, "untyped")
      assert_equal 0, status, err
      holding = out.lines(chomp: true).select { _1.include?(cause) }
      assert_equal 1, holding.size, out
      assert_match(/\ABasket method \w+, Basket method \w+, Basket method \w+, and \d+ more \(\d+ in all; --all lists each\): /, holding.first)

      _, out, = Shop.sigfactory(root, "untyped", "--all")
      each = out.lines.grep(/\ABasket method (one|two|three|four|five): #{Regexp.escape(cause)}/)
      assert_equal 5, each.size, out
      _, out, = Shop.sigfactory(root, "untyped", "--json")
      assert_equal(5, out.lines.map { JSON.parse(_1) }.count { _1["reason"].start_with?(cause) && _1["subject"].match?(/\Amethod (one|two|three|four|five)\z/) })
    end
  end

  # The project's own signatures are its own: sigfactory writes none of
  # what they declare, and boots nothing to judge them.
  def test_a_plain_gem_cannot_see_all_the_callers_of_a_writer
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/basket.rb"), <<~RUBY)
        class Basket
          attr_accessor :item

          def initialize
            @item = nil
            @count = 0
          end

          def price = @price ||= 1
        end
      RUBY
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      variables = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("variables")
      basket = variables.select { _1["owner"] == "::Basket" }.to_h { [_1["name"], _1] }
      assert_equal "::Integer", basket.fetch("@count")["type"]
      # Only `@price ||= 1` takes @price, and the nil it finds is never
      # handed on, so the memo has no nil.
      assert_equal "::Integer", basket.fetch("@price")["type"]
      assert_nil basket.fetch("@item")["type"]
      assert_includes basket.fetch("@item")["reason"], "attribute writer"
    end
  end

# A string of bytes that are not valid UTF-8, such as an image's magic
# number, names no method. Each place that reads a literal as a name
# once raised EncodingError or RegexpError on it, and stopped the run.
def test_literals_of_invalid_bytes_name_nothing
  Dir.mktmpdir do |dir|
    root = gem_in(dir)
    File.write(File.join(root, "lib/sniff.rb"), <<~'RUBY')
      class Sniff
        JPEG = "\xFF\xD8\xFF".b
        HEADS = { "\xFF" => :jpeg, png: "\x89PNG" }.freeze
        attr_reader :seen

        def initialize
          @seen = { jpeg: false }
          @count = 0
        end

        def jpeg?(head) = head.start_with?(JPEG)
        def other(head) = head.__send__("\xFF")
        def sent = send("\xFE", 1)
        def fetched = instance_variable_get("\xFF")
        def set = instance_variable_set("\xFF", 1)
        def mirrored = public_send("\xFF#{@count}")
        alias_method "\xFF", :jpeg?
        define_method("\xFE") { 1 }
        private "\xFF"
      end
    RUBY
    status, _, err = Shop.sigfactory(root, "init")
    assert_equal 0, status, err
    File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
    status, _, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, err
  end
end

  def test_the_projects_own_signatures_are_left_out
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      FileUtils.mkdir_p(File.join(root, "sig"))
      File.write(File.join(root, "sig/parcel.rbs"), "module Crate\n  class Parcel < Data\n    def heavy?: () -> bool\n  end\nend\n")
      File.write(File.join(root, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      assert_includes out, "wrote sig/sigfactory/crate/shelf.rbs\n"
      parcel = File.read(File.join(root, "sig/sigfactory/crate/parcel.rbs"))
      refute_includes parcel, "heavy?"
      assert_includes parcel, "class ::Crate::Parcel\n  def weight:"
    end
  end

  # A gemspec beside bin/rails is a Rails app's: the app is booted.
  def test_a_folder_with_bin_rails_is_an_app_whatever_else_it_holds
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      File.write(File.join(dir, "crate.gemspec"), GEMSPEC)
      assert workspace.plain?
      assert_nil workspace.unbootable
      FileUtils.mkdir_p(File.join(dir, "bin"))
      File.write(File.join(dir, "bin/rails"), "")
      refute workspace.plain?
      assert_nil workspace.unbootable
    end
  end

  # The switches are read as they are written; anything else would take a
  # run of the file.
  def test_the_config_switches_are_read_not_run
    assert_equal({ "infer_types" => false, "check_templates" => false, "check_tests" => false, "check_db" => false, "check_scripts" => false }, Sigfactory::Plain.switches(nil))
    assert_equal({ "infer_types" => true, "check_templates" => false, "check_tests" => false, "check_db" => false, "check_scripts" => false },
                 Sigfactory::Plain.switches("Sigfactory.infer_types = true\nSigfactory.attribute_type \"X\", reads: X, writes: [X]\n"))
    old = "Sigfactory.types_from_bodies = true\n"
    assert Sigfactory::Plain.switches(old).fetch("infer_types"), "the old name still works"
    assert_equal [["types_from_bodies"], []], [old, "# #{old}Sigfactory.infer_types = true\n"].map { Sigfactory::Plain.renamed(_1) }
    assert_equal({ infer_types: true, check_db: false }, Sigfactory::Plain.written("#{old}Sigfactory.check_db = false\nSigfactory.check_tests = on\nputs 1 if Sigfactory.check_scripts = true\n"))
    assert_equal [{}, {}], [nil, "#{old}Sigfactory.infer_types = on\n"].map { Sigfactory::Plain.written(_1) }
    error = assert_raises(Sigfactory::Plain::Unreadable) { Sigfactory::Plain.switches("on = true\nSigfactory.infer_types = on\n") }
    assert_equal "config/sigfactory.rb:2: infer_types takes true or false as written, because sigfactory does not run a project's code", error.message
  end

  # The premises the app says do not hold are read as written too, in a
  # Rails app as in a plain project, so the sentence a person copied from
  # sigfactory assumed is the one compared.
  def test_the_premises_that_do_not_hold_are_read_not_run
    assert_equal [], Sigfactory::Plain.withdrawn(nil)
    text = "Sigfactory.infer_types = true\nSigfactory.does_not_hold \"a\", \"b\"\nSigfactory.does_not_hold \"c\"\n"
    assert_equal [[2, "a"], [2, "b"], [3, "c"]], Sigfactory::Plain.withdrawn(text)
    error = assert_raises(Sigfactory::Plain::Unreadable) { Sigfactory::Plain.withdrawn("said = \"a\"\nSigfactory.does_not_hold said\n") }
    assert_equal "config/sigfactory.rb:2: does_not_hold takes the sentences of sigfactory assumed as written, because sigfactory does not run the config to read them", error.message
  end

  def test_the_libraries_are_the_ones_the_text_requires_or_the_lock_holds
    texts = ["require \"net/http\"\nrequire name\n", "require_relative \"json\"\n"]
    lock = "GEM\n  specs:\n    bigdecimal (3.1.9)\n    rake (13.3.0)\n"
    assert_equal %w[bigdecimal net-http], Sigfactory::Plain.libraries(texts, lock, %w[bigdecimal json net-http set])
  end

  INDEX = <<~RUBY
    module Bin
      class Index
        def initialize
          @table = { "a" => 1 }
          @names = ["x"]
          @label = @names.first
        end

        def find(key) = @table[key]
        def first_name = @names.first
        def size = @table.size
      end
    end
  RUBY

  # RBS writes `Hash#[]` and `Array#first` without the nil they can return
  # (`%a{implicitly-returns-nil}`). A type the rounds write from such a
  # call keeps the nil, and the check reads the app's own Steepfile.
  def test_the_rounds_keep_the_nil_of_a_call_that_can_return_nil
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      File.write(File.join(root, "bin.gemspec"), GEMSPEC.sub('"crate"', '"bin"'))
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "lib/bin.rb"), INDEX)
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      steepfile = File.read(File.join(root, "Steepfile"))
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err

      results = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
      types = results.fetch("methods").to_h { [_1.fetch("name"), _1["type"]] }
      assert_equal "::Integer | nil", types.fetch("find")
      assert_equal "::String | nil", types.fetch("first_name")
      assert_equal "::Integer", types.fetch("size")
      variables = results.fetch("variables").to_h { [_1.fetch("name"), _1["type"]] }
      assert_equal "::String | nil", variables.fetch("@label")
      assert_equal steepfile, File.read(File.join(root, "Steepfile"))
    end
  end

  def test_allocate_bypasses_the_write_in_initialize
    assert_cold_reader("allocate")
  end

  def test_a_handle_to_allocate_bypasses_the_write_in_initialize
    assert_cold_reader("public_method(:allocate).call")
  end

  def assert_cold_reader(factory)
    Dir.mktmpdir do |root|
      File.write(File.join(root, "crate.gemspec"), GEMSPEC)
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "lib/crate.rb"), <<~RUBY)
        class Hidden
          attr_reader :label
          def initialize
            @label = "ok"
          end
          def self.blank = #{factory}
          def read = @label
        end
      RUBY
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      sig = File.read(File.join(root, "sig/sigfactory/hidden.rbs"))
      assert_includes sig, "@label: ::String | nil"
      assert_includes sig, "def label: () ?{ (?) -> untyped } -> (::String | nil)"
      assert_includes sig, "def read: () ?{ (?) -> untyped } -> (::String | nil)"
    end
  end

  # A plain project boots no Rails, so `tag.x` is the project's own
  # method and no tag builder of Action View: reopening that class there
  # names what no signature declares, and the checker reads nothing.
  def test_a_call_on_tag_is_the_projects_own_method
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/crate/label.rb"), "module Crate\n  class Label\n    attr_reader :tag\n\n    def initialize(tag) = @tag = tag.to_s\n\n    def size = tag.size\n  end\nend\n")
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      status, _out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      refute File.exist?(File.join(root, "sig/sigfactory/action_view/helpers/tag_helper/tag_builder.rbs"))
    end
  end

  # `class Lib::Adapter` reopens a class of a library the project does not
  # read: whether Lib is a class or a module, the text does not say, so no
  # skeleton is written for it, and the rest is still checked.
  def test_a_class_inside_a_name_nothing_declares_is_left_out
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/crate/patch.rb"), "class Lib::Adapter\n  def exec(sql) = sql\nend\n\nclass Crate::Shelf::Tray\nend\n")
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      status, _out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      refute File.exist?(File.join(root, "sig/sigfactory/lib/adapter.rbs"))
      assert File.exist?(File.join(root, "sig/sigfactory/crate/shelf/tray.rbs")), "an outer name the text defines keeps it"
      _, out, = Shop.sigfactory(root, "untyped")
      assert_includes out, "the text writes Lib::Adapter inside a name that no signature declares"
    end
  end

  # `Parser = build` and a later `class Parser` reopen one constant. RBS
  # refuses a constant beside a class of the name, and the class says more.
  def test_a_constant_that_a_class_reopens_is_written_as_the_class
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/crate/parser.rb"), "module Crate\n  Parser = Class.new\n\n  class Parser\n    def parse(text) = text.to_s\n  end\nend\n")
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      refute_includes File.read(File.join(root, "sig/sigfactory/crate.rbs")), "Parser: untyped"
      assert_includes File.read(File.join(root, "sig/sigfactory/crate/parser.rbs")), "class ::Crate::Parser"
    end
  end

  # A gem can mix a module into a class from the module's own file, at its
  # top. The class's file never says so, and without the mixin every call
  # of the module's methods on the class would be refused.
  def test_a_module_mixed_in_at_the_top_of_another_file_joins_the_class
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/crate/label.rb"), <<~RUBY)
        module Crate
          module Label
            def label = "box"
          end
        end

        Crate::Shelf.include Crate::Label
        Crate::Shelf.send(:extend, Crate::Label)
        if false
          Crate::Parcel.include Crate::Label
        end
      RUBY
      File.write(File.join(root, "lib/crate/tag.rb"), "module Crate\n  module Tag\n    def self.run = [Shelf.allocate.label, Shelf.label]\n  end\nend\n")
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      shelf = File.read(File.join(root, "sig/sigfactory/crate/shelf.rbs"))
      assert_includes shelf, "  include ::Crate::Label\n"
      assert_includes shelf, "  extend ::Crate::Label\n"
      refute_includes File.read(File.join(root, "sig/sigfactory/crate/parcel.rbs")), "Label", "a statement in a body may not run"
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      assert_empty out.lines(chomp: true).grep(/tag\.rb.*\[error\]/)
    end
  end

  # What a module's methods run on is every class that includes it, itself
  # or through another module, and every one that extends it. RBS says none
  # of them, so a check says so in the text.
  def test_a_modules_methods_are_checked_on_the_classes_that_run_them
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/crate/sized.rb"), <<~RUBY)
        module Crate
          module Sized
            def sized # :nodoc:
              [width, depth, name]
            end
          end

          module Boxed
            include Sized
          end

          class Small
            include Boxed
            def width = 1
            def depth = 1
          end

          class Large
            include Sized
            def width = 2
          end

          class Kind
            extend Boxed
            def self.width = 3
            def self.depth = 3
          end
        end
      RUBY
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      found = out.lines(chomp: true).grep(/sized\.rb/)
      assert_empty found.grep(/`width`/)
      assert_equal 1, found.grep(/`depth`/).size, "Large has no depth"
      assert_equal 1, found.grep(/`name`/).size
    end
  end

  # A gem that mixes its own module into Object, as a mocking library does,
  # makes the module an ancestor of Object. With no self type RBS would
  # give the module Object for its self, the two would be each other's
  # ancestors, and the checker would read none of the files.
  def test_a_module_mixed_into_object_stands_under_basic_object
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      File.write(File.join(root, "lib/crate/inspect.rb"), <<~RUBY)
        module Crate
          module Inspect
            def crate_inspect = inspect
          end
        end

        class Object
          include Crate::Inspect
        end
      RUBY
      File.write(File.join(root, "lib/crate/tag.rb"), "module Crate\n  module Tag\n    def self.run = 1.crate_inspect\n  end\nend\n")
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      assert_includes File.read(File.join(root, "sig/sigfactory/crate/inspect.rbs")), "module ::Crate::Inspect : ::BasicObject\n"
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      refute_match(/RecursiveAncestor/, out)
      assert_empty out.lines(chomp: true).grep(/tag\.rb.*\[error\]/)
    end
  end

  # A gem can set a constant in a dependency's module, whose signatures the
  # Steepfile reads from a directory outside sig/. The skeleton must leave
  # the constant out: RBS refuses a second declaration of it, and the
  # checker would read none of the files.
  def test_a_constant_a_signature_directory_declares_is_not_declared_again
    Dir.mktmpdir do |dir|
      root = gem_in(dir)
      FileUtils.mkdir_p(File.join(root, "deps/parcel_post"))
      File.write(File.join(root, "deps/parcel_post/parcel_post.rbs"), "module ParcelPost\n  RATES: Hash[Symbol, Integer]\nend\n")
      File.write(File.join(root, "lib/crate/rates.rb"), "module ParcelPost\n  RATES = { box: 1 }\nend\n")
      status, _out, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      steepfile = File.read(File.join(root, "Steepfile"))
      File.write(File.join(root, "Steepfile"), steepfile.sub(/^(\s*)signature "sig"\n/) { "#{$&}#{$1}signature \"deps/parcel_post\"\n" })
      status, _out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      written = Dir.glob("sig/sigfactory/**/*.rbs", base: root).sum("") { File.read(File.join(root, _1)) }
      refute_includes written, "RATES: untyped"
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      refute_match(/DuplicatedDeclaration/, out)
    end
  end

  private

  def gem_in(dir)
    root = File.realpath(dir)
    File.write(File.join(root, "crate.gemspec"), GEMSPEC)
    FileUtils.mkdir_p(File.join(root, "lib/crate"))
    File.write(File.join(root, "lib/crate.rb"), CRATE)
    File.write(File.join(root, "lib/crate/parcel.rb"), PARCEL)
    File.write(File.join(root, "lib/crate/use.rb"), USE)
    root
  end
end
