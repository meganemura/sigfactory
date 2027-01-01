# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/reading"

# Types read from the bodies that a process runs: a small library and the code
# of an app are loaded in a process of their own, Lookup says there what
# answers each name, and the reader reads the two texts by it.
class ReadingTest < Minitest::Test
  def test_macro_lookups_keep_the_file_line_name_and_order
    Dir.mktmpdir do |dir|
      first = File.join(dir, "first.rb")
      second = File.join(dir, "second.rb")
      File.write(first, <<~RUBY)
        attr_reader :title, :price; delegate :title, to: :book
        attr_accessor :title
        other.attr_reader :title
      RUBY
      File.write(second, "delegate :title, to: :shelf, allow_nil: true\n")
      sources = Sigfactory::Reading::Sources.new
      assert_equal Sigfactory::Reading::Sources::Reads.new(:@price), sources.at([first, 1, :price])
      assert_equal Sigfactory::Reading::Sources::Forwards.new("shelf", true), sources.at([second, 1, :title])
      assert_equal Sigfactory::Reading::Sources::Forwards.new("book", false), sources.at([first, 1, :title])
      assert_equal Sigfactory::Reading::Sources::Reads.new(:@title), sources.at([first, 2, :title])
      assert_instance_of Sigfactory::Reading::Unknown, sources.at([first, 3, :title])
    end
  end

  LIBRARY = <<~RUBY
    module Shelf
      class Label
        attr_reader :text
        attr_accessor :color

        def initialize(text)
          @text = text
          @color = "red"
          @count = 0
        end

        def to_s = "[\#{@text}]"
        def size = @text.size
        def add = @count += 1
        def plain(value) = value
        def twice(value) = [value, value]
        def printed = [to_s, size].join(" ")
        def self.of(text) = new(text)
        def self.known = @known ||= {}
        def first_line = @text.lines.first
        def answer
          return 1 if @text.empty?

          yield
        end

        def small? = size < 3
        def copy = dup
        def with(&block) = block.call(self)
      end

      class Wide < Label
        def size = super * 2
        def color = nil
      end
    end
  RUBY

  APP = <<~RUBY
    class Cart
      def self.pick = new("a")
      def initialize(name)
        @label = Shelf::Label.of(name)
        @text = Shelf::Label.new("cart").copy
        @names = []
      end

      def label = @label
      def text = @label.text
      def width = @label.size
      def kept = @label.plain("cart")
      def pair = @label.twice(1)
      def color = Shelf::Wide.new("a").color
      def answered = @label.answer { :none }
      def handed = @label.with { |label| label.printed }
      def total(items) = items.sum
      def loops(left) = left.zero? ? "end" : loops(left - 1)
      def guarded = held.to_s
      def held = 1
      def replaced = "text"

      def unpack
        @first, second, @third = 1, "two"
        @rest, @last = "a b".split
        second
      end
    end
  RUBY

  # The reader over both texts, with the methods named in held held back and
  # those in replaced open to another definition.
  def reader(held: [], replaced: [], app_text: APP, library: LIBRARY, &late)
    @dir ||= Dir.mktmpdir
    text = library
    library, app, lookup = %w[library.rb app.rb lookup.json].map { File.join(File.realpath(@dir), _1) }
    unless File.exist?(lookup)
      File.write(library, text)
      File.write(app, app_text)
      booted = File.expand_path("../lib/sigfactory/booted/lookup.rb", __dir__)
      # Bundler first: Ruby 4.1 brings a newer json than the lock has, and
      # the reader requires json, as it does in an app that has booted.
      assert system(RbConfig.ruby, "-r", "bundler/setup", "-r", booted, "-r", library, "-r", app, "-e", "Sigfactory::Lookup.write(ARGV.fetch(0))", lookup)
    end
    signatures = File.join(@dir, "sig")
    loader = RBS::EnvironmentLoader.new
    loader.add(path: Pathname(signatures)) if File.directory?(signatures)
    env = RBS::Environment.from_loader(loader).resolve_type_names
    Sigfactory::Reading.open(lookup, own: [app]).reader(env, signatures: signatures, held: held.to_set, &late || ->(entry, _) { :late if replaced.include?(entry.name) })
  end

  def teardown = @dir && FileUtils.remove_entry(@dir)

  def names(value) = value.is_a?(Sigfactory::Reading::Unknown) ? nil : value.map { _1.itself ? "singleton(#{_1.name})" : _1.name }.sort

  def test_writes_in_defaults_and_continued_assignments
    library = <<~'CODE'
      class Cart
        def initialize
          @units = 1
          @count = 1
          @total = 1
        end
      end
    CODE
    app = <<~'CODE'
      class Cart
        def fill(x = (@units = nil), y: (@count = nil))
          @total \
            = nil
        end
      end
    CODE
    read = reader(library:, app_text: app)
    assert_equal [%w[Integer NilClass]] * 3, %i[@units @count @total].map { names(read.variable("Cart", _1)) }
  end

  def test_continued_writes_and_the_expressions_that_open_definitions
    classes = Sigfactory::Reading::Classes.new({}, constants: Set.new, later: Set.new, others: Set.new, values: {}, loaded: [], compiled: [])
    texts = ["@total \\\n = nil", "@total \\\n ||= nil", "@total \\\r\n += 1",
             "class Child < (@total = Parent); end", "class << (@total = Object.new); end",
             "def (@total = Object.new).show; end", "@total == 1"]
    Dir.mktmpdir do |dir|
      paths = texts.each_with_index.map do |text, i|
        assert Prism.parse(text).success?, text
        File.join(dir, "#{i}.rb").tap { File.write(_1, text) }
      end
      writes = Sigfactory::Reading::Writes.new(classes, Sigfactory::Reading::Sources.new, paths:, own: paths.to_set)
      assert_equal paths[0...-1], writes.of(:@total).map(&:path)
    end
  end

  def test_a_rescue_target_can_be_the_only_write_in_a_file
    classes = Sigfactory::Reading::Classes.new({}, constants: Set.new, later: Set.new, others: Set.new, values: {}, loaded: [], compiled: [])
    Dir.mktmpdir do |dir|
      paths = ["\t", "\n", " # rescue\n ", " \\\n "].each_with_index.map do |gap, i|
        text = "class Cart; def go; work; rescue =>#{gap}@failure; nil; end; end"
        assert Prism.parse_success?(text), text
        File.join(dir, "#{i}.rb").tap { File.write(_1, text) }
      end
      writes = Sigfactory::Reading::Writes.new(classes, Sigfactory::Reading::Sources.new, paths:, own: paths.to_set)
      assert_equal paths, writes.of(:@failure).map(&:path)
    end
  end

  def test_a_rescue_target_prevents_relying_on_the_initial_integer
    library = "class Cart; def initialize; @failure = 1; end; end"
    app = "class Cart; def go; work; rescue =>\n @failure; nil; end; end"
    assert_nil names(reader(library:, app_text: app).variable("Cart", :@failure))
  end

  def test_a_file_with_only_non_ascii_variable_writes
    library = "class Cart\n  def initialize\n    @other = 0\n    @色 = 1\n    @item数 = 2\n  end\nend"
    app = "class Cart\n  def clear\n    @色 = nil\n    @item数 = nil\n  end\nend"
    read = reader(library:, app_text: app)
    assert_equal [%w[Integer NilClass], %w[Integer NilClass]], [:@色, :@item数].map { names(read.variable("Cart", _1)) }
  end

  def test_a_non_ascii_name_passed_to_a_library_writer
    library = <<~'CODE'
      class Sheet
        def fill(all) = all.each_entry { |key, value| instance_variable_set("@#{key}", value) }
        def tone = @色 ||= "red"
      end
    CODE
    read = reader(library:, app_text: 'class Cart; def go(it) = it.fill("色" => 1); end')
    assert_nil names(read.result("Sheet", false, :tone))
  end

  def test_a_method_of_a_library_whatever_a_call_passes
    read = reader
    given = %i[to_s size add printed small? plain twice color].to_h { [_1, names(read.result("Shelf::Label", false, _1))] }
    assert_equal({ to_s: ["String"], size: nil, add: ["Integer"], printed: ["String"], small?: nil, plain: nil, twice: ["Array"], color: nil }, given)
  end

  def test_a_method_of_the_app_reads_what_its_call_passes
    read = reader
    given = %i[label text width kept pair color answered handed total loops].to_h { [_1, names(read.result("Cart", false, _1))] }
    assert_equal({ label: ["Shelf::Label"], text: nil, width: nil, kept: ["String"], pair: ["Array"], color: ["NilClass"], answered: %w[Integer Symbol], handed: nil, total: nil, loops: ["String"] }, given)
  end

  # Each line writes a constant of the library, and `one` is what a method gives
  # that returns it.
  CONSTANT_LINES = {
    "ONE = 1024" => "Integer", "ONE = ONE_K * 1024" => "Integer", "ONE = (ONE_K * 1.5)" => "Float", "ONE = %w[a b].freeze" => "Array", "ONE = /a/i" => "Regexp", "ONE = { a: 1 }" => "Hash",
    "ONE = \"a\#{1}\"" => "String", "ONE = Other" => "singleton(Other)", "ONE = nil" => "NilClass", "ONE = ::Other::DEEP" => "Symbol",
    "ONE = ENV[\"HOME\"]" => nil, "ONE = [1].first" => nil, "ONE = 1 if ENV[\"HOME\"]" => nil, "ONE = 1\n  Shop.send(:remove_const, :ONE)\n  ONE = 2" => nil, "ONE ||= 1" => nil, "ONE, = 1, 2" => nil,
    "ONE = ENV[\"HOME\"] ? 1 : \"a\"" => nil, "begin\n    ONE = 1\n  rescue LoadError\n    ONE = \"a\"\n  end" => nil, "ONE = Object.new" => nil, "ONE = \"a\"\n  def ONE.size = nil" => nil,
    "[1].each { ONE = 1 }" => nil, "Shop::ONE = 1" => nil, "const_set(:ONE, 1)" => nil, "ONE = 1\n  def self.late = const_set(:ONE, \"a\")" => nil, "ONE = 1\n  def self.late = Shop.send(:remove_const, \"ONE\")" => nil
  }.freeze

  def test_a_constant_of_a_library_holds_what_its_line_writes
    given = CONSTANT_LINES.to_h do |line, _|
      read = reader(library: "class Other\n  DEEP = :a\nend\nmodule Shop\n  ONE_K = 1024\n  #{line}\n  def self.one = ONE\nend\n", app_text: "class Cart\nend\n")
      value = names(read.result("Shop", true, :one))
      teardown
      @dir = nil
      [line, value&.join("|")]
    end
    assert_equal CONSTANT_LINES, given
  end

  # A text of the app may give the constant another value, by its name alone or
  # by a name in full, and its own constants are not a library's.
  def test_a_constant_that_a_text_of_the_app_names_is_not_known
    library = "module Shop\n  ONE = 1\n  def self.one = ONE\nend\n"
    given = ["", "Shop::ONE = 2 if ENV[\"NO\"]", "def self.late = Shop.const_set(:ONE, \"a\")", "def self.late = stub_const(\"Shop::ONE\", \"a\")", "def self.late = Shop.class_eval(\"ONE = nil\")", "module Shop\n    ONE = nil if ENV[\"NO\"]\n  end"].map do |line|
      read = reader(library: library, app_text: "class Cart\n  #{line}\nend\n")
      value = names(read.result("Shop", true, :one))
      teardown
      @dir = nil
      value
    end
    assert_equal [["Integer"], nil, nil, nil, nil, nil], given
  end

  # A call on a Label may run the body of a class below it, and self is an
  # object of that class there: it has the methods that Label lacks, and super
  # goes on from it.
  def test_self_in_a_body_of_a_class_below_the_receiver
    library = <<~RUBY
      module Shelf
        class Label
          def name = "label"
          def tag = name
          def kind = :plain
          def self.of = "label"
          def self.made = of
        end

        module Loud
          def kind = volume
          def volume = :loud
        end

        class Bold < Label
          def name = weight + super
          def weight = "bold "
          def self.of = prefix + super
          def self.prefix = "bold "
        end

        class Shout < Label
          include Loud
          def kind = super
        end
      end
    RUBY
    read = reader(library: library, app_text: "class Cart\nend\n")
    given = %i[name tag kind].map { names(read.result("Shelf::Label", false, _1))&.uniq }
    assert_equal [["String"], ["String"], ["Symbol"], ["String"]], [*given, names(read.result("Shelf::Label", true, :made))&.uniq]
  end

  # Ruby's own class writes a method of Object's over in C, and its signature
  # leaves it out; one object has a method of its own.
  def test_a_method_of_c_that_the_signature_leaves_out_and_one_object_with_a_method
    library = <<~RUBY
      module Shelf
        class Text
          def copied(text) = "a".dup
          def same = "a".eql?("b")
          def label = kind
          def kind = "text"
        end
        ODD = Text.new
        def ODD.kind = odd
        def ODD.odd = :odd
      end
    RUBY
    read = reader(library: library, app_text: "class Cart\nend\n")
    assert_equal [["String"], %w[FalseClass TrueClass], %w[String Symbol]], %i[copied same label].map { names(read.result("Shelf::Text", false, _1)) }
  end

  # A type names no class beside the one it stands below.
  def test_a_class_below_another_of_the_union_is_left_out
    value = %w[Integer Numeric String NilClass].to_set { Sigfactory::Reading::Atom.new(itself: false, name: _1, exact: true) }
    assert_equal "(::Numeric | ::String)?", reader.signed.written(value)
  end

  def test_defaults_can_write_before_the_method_body_or_read_before_initialization
    app = <<~RUBY
      class EarlyCart
        def initialize(x = tone)
          @tone = "red"
        end
        def tone = @tone
      end
      class Cart
        def initialize
          @cart_name = "cart"
          @cart_size = "small"
          @cart_label = "label"
        end
        def fill(x = (@cart_name = 1)) = x
        def resize(x: (@cart_size = 2)); end
        def name = @cart_name
        def size = @cart_size
        def label = @cart_label
      end
    RUBY
    read = reader(app_text: app)
    assert_equal %w[NilClass String], names(read.result("EarlyCart", false, :tone))
    assert_equal %w[Integer String], names(read.result("Cart", false, :name))
    assert_equal %w[Integer String], names(read.result("Cart", false, :size))
    assert_equal ["String"], names(read.result("Cart", false, :label))
  end

  def test_a_variable_of_the_app
    read = reader
    held = %i[@label @names @first @third @last].map { names(read.variable("Cart", _1)) }
    assert_equal [["Shelf::Label"], ["Array"], %w[Integer NilClass], ["NilClass"], nil], held
    assert_equal ["String"], names(read.result("Cart", false, :unpack))
  end

  def test_what_another_rule_holds_and_what_may_be_replaced_is_unknown
    assert_equal ["String"], names(reader.result("Cart", false, :guarded))
    assert_nil names(reader(held: [["Cart", false, :held]]).result("Cart", false, :held))
    assert_equal ["String"], names(reader.result("Cart", false, :replaced))
    assert_nil names(reader(replaced: [:replaced]).result("Cart", false, :replaced))
  end

  COMPILED_GEM = <<~RUBY
    module Ledger
      class Page
        attr_reader :number, :title, :lines
        def initialize = @lines = []
        def self.sheets = @sheets
        def self.count = @count
      end
      class Other
        attr_reader :number
      end
    end
  RUBY

  # What a gem with this text reads from its variables, beside a compiled file
  # that holds these strings.
  def beside_compiled(*strings, gem: "ledger-1.0", between: "\0")
    Dir.mktmpdir do |made|
      dir = File.realpath(made)
      text, file = "#{dir}/gems/ledger-1.0/lib/ledger.rb", "#{dir}/gems/#{gem}/lib/ledger.so"
      [text, file].each { FileUtils.mkdir_p(File.dirname(_1)) }
      File.write(text, COMPILED_GEM)
      File.binwrite(file, "\x7FELF\0\xFF".b + strings.join(between).b + "\0")
      booted = File.expand_path("../lib/sigfactory/booted/lookup.rb", __dir__)
      assert system(RbConfig.ruby, "-r", "bundler/setup", "-r", booted, "-r", text, "-e", "Sigfactory::Lookup.write(ARGV.fetch(0))", "#{dir}/lookup.json")
      answers = JSON.parse(File.read("#{dir}/lookup.json"))
      File.write("#{dir}/lookup.json", JSON.generate(answers.merge("compiled" => [file])))
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      read = Sigfactory::Reading.open("#{dir}/lookup.json", own: []).reader(env, signatures: "#{dir}/sig") {}
      [["Page", false, :number], ["Page", false, :title], ["Page", false, :lines], ["Page", true, :sheets], ["Page", true, :count], ["Other", false, :number]]
        .to_h { |on, itself, name| ["#{on}#{itself ? "." : "#"}#{name}", names(read.result("Ledger::#{on}", itself, name))] }
    end
  end

  def test_matching_extension_bytes_still_belong_to_each_gem
    Dir.mktmpdir do |dir|
      files = {
        "gems/other-1/lib/page.so" => "@number",
        "gems/ledger-1/lib/page.so" => "@number",
        "extensions/platform/version/ledger-1/page.so" => "@number",
        "gems/ledger-1/lib/title.so" => "@title"
      }.map do |path, name|
        file = File.join(dir, path)
        FileUtils.mkdir_p(File.dirname(file))
        File.binwrite(file, "rb_iv_set\0#{name}\0")
        file
      end
      methods = { read: [File.join(dir, "gems/ledger-1/lib/page.rb"), 1, :read] }
      page = Sigfactory::Reading::Classes::Row.new(:class, ["Page"], [], methods, {}, Set.new, Set.new)
      classes = Sigfactory::Reading::Classes.new({ "Page" => page }, constants: Set.new, later: Set.new,
                                                others: Set.new, values: {}, loaded: [], compiled: files)
      compiled = Sigfactory::Reading::Compiled.new(classes)
      assert compiled.writes?(:@number, ["Page"])
      assert compiled.writes?(:@title, ["Page"])
      refute compiled.writes?(:@lines, ["Page"])
      assert_equal 3, compiled.send(:libraries).size
    end
  end

  # No text writes these variables, so they are nil unless the gem's own C or
  # Rust does: it names them by strings.
  def test_what_compiled_code_may_write_is_unknown
    plain = { "Page#number" => ["NilClass"], "Page#title" => ["NilClass"], "Page#lines" => ["Array"], "Page.sheets" => ["NilClass"], "Page.count" => ["NilClass"], "Other#number" => ["NilClass"] }
    unborn = plain.merge("Page#lines" => %w[Array NilClass])
    # The file of another gem that names none of it says nothing.
    assert_equal plain, beside_compiled("rb_iv_set", "rb_obj_alloc", "@number", "Page", gem: "other-1.0")
    # One that builds the objects may leave a variable of initialize unset.
    assert_equal unborn, beside_compiled("rb_obj_alloc", "Ledger", "Page", gem: "other-1.0")
    assert_equal plain.merge("Page#number" => nil, "Page.sheets" => nil, "Other#number" => nil), beside_compiled("rb_iv_set", "@number", "@sheets")
    assert_equal unborn.merge("Page#number" => nil), beside_compiled("rb_ivar_set", "rb_data_typed_object_wrap", "Ledger", "Page", "@number", gem: "other-1.0")
    # A name that the file makes may be any.
    all = plain.transform_values { nil }
    assert_equal all, beside_compiled("rb_ivar_set", "rb_intern_str")
    assert_equal all, beside_compiled("rb_iv_set", "@%s")
    # Rust keeps its strings with nothing between them.
    assert_equal plain.merge("Page#number" => nil, "Other#number" => nil), beside_compiled("RUST_BACKTRACE", "rb_ivar_set", "@number", between: "x")
  end

  # What code that no boot ran may put ahead of a method, with what is left of
  # the types that the bodies give: text, a value of the library's; pick, an
  # object that new of a class of the library makes; none, a call on nil.
  AHEAD = {
    "nothing" => ["", {}, %w[String Shelf::Wide Integer]],
    "a def below the owner" => ["class Shelf::Wide\n  def to_s = 1\nend", {}, [nil, "Shelf::Wide", "Integer"]],
    "a def of a class above the owner" => ["class Object\n  def to_s = 1\nend", {}, %w[String Shelf::Wide Integer]],
    "a def of the owner" => ["class Shelf::Label\n  def to_s = 1\nend", {}, [nil, "Shelf::Wide", "Integer"]],
    "a def on another class" => ["class Array\n  def to_s = 1\nend", {}, %w[String Shelf::Wide Integer]],
    "a def of a class of its own" => ["class Unseen\n  def to_s = 1\nend", {}, %w[String Shelf::Wide Integer]],
    "a def of a class below that the booted app lacks" => ["class Unseen < Shelf::Wide\n  def to_s = 1\nend", { joined: Set["Unseen"] }, [nil, "Shelf::Wide", "Integer"]],
    "a def on the class itself" => ["def (Shelf::Wide).new(_) = 7", {}, [nil, nil, "Integer"]],
    "a def on another class itself" => ["class Array\n  def self.new = 7\nend", {}, %w[String Shelf::Wide Integer]],
    "a def on some object" => ["def any(it) = it.define_singleton_method(:to_s) { 1 }", {}, [nil, "Shelf::Wide", "Integer"]],
    "a def on nil" => ["class NilClass\n  def +(other) = :odd\nend", {}, ["String", "Shelf::Wide", nil]],
    "method_missing on nil" => ["class NilClass\n  def method_missing(*) = :odd\nend", {}, ["String", "Shelf::Wide", nil]],
    "a module with the name mixed in" => ["", { mixins: [[nil, "Loud"]] }, [nil, "Shelf::Wide", "Integer"]],
    "a module without it" => ["", { mixins: [[nil, "Quiet"]] }, %w[String Shelf::Wide Integer]],
    "a module of class methods with the name" => ["", { mixins: [[nil, "Wordy"]] }, [nil, nil, "Integer"]],
    "a module that goes into the class" => ["", { mixins: [["Wide", "Loud"]] }, [nil, "Shelf::Wide", "Integer"]],
    "a module that goes into the class above" => ["", { mixins: [["Label", "Loud"]] }, [nil, "Shelf::Wide", "Integer"]],
    "a module that goes into another class" => ["", { mixins: [["Array", "Loud"]] }, %w[String Shelf::Wide Integer]],
    "a module that goes into a class below one" => ["", { mixins: [["Wider", "Loud"]], joined: Set["Wider"] }, [nil, "Shelf::Wide", "Integer"]],
    "a module that goes into a class of its own" => ["", { mixins: [["Wider", "Loud"]] }, %w[String Shelf::Wide Integer]],
    "a module that the booted app lacks" => ["", { mixins: [[nil, "Unseen"]] }, [nil, nil, nil]],
    "such a module into the class" => ["", { mixins: [["Wide", "Unseen"]] }, [nil, nil, "Integer"]],
    "such a module at the top of a script" => ["", { mixins: [%w[Object Unseen]] }, ["String", "Shelf::Wide", nil]],
    "such a module into another class" => ["", { mixins: [["Array", "Unseen"]] }, %w[String Shelf::Wide Integer]],
    "any module" => ["", { mixins: nil }, [nil, nil, nil]],
    "a helper of another view" => ["", { helpers: Set["Shelf::Wide"] }, [nil, "Shelf::Wide", "Integer"]]
  }.freeze

  def test_what_code_that_runs_later_may_put_ahead
    app = <<~RUBY
      module Loud
        def to_s = 1
      end
      module Quiet
        def quiet = 1
      end
      module Wordy
        module ClassMethods
          def new(*) = 7
        end
      end
      class Cart
        def text = pick.to_s
        def pick = Shelf::Wide.new("a")
        def none = (true.nil? ? 1 : nil) + 1
      end
    RUBY
    given = AHEAD.transform_values do |text, others, _|
      late = Sigfactory::Reading::Late.new(Sigfactory::Redefined.definitions({ "lib/late.rb" => text }), mixins: [], joined: Set.new, extending: [], helpers: nil, **others)
      read = nil
      read = reader(app_text: app) { |entry, on| :late if late.answers?(entry, on, read.classes) }
      %i[text pick none].map { names(read.result("Cart", false, _1))&.first }
    end
    assert_equal AHEAD.transform_values(&:last), given
  end

  # A module that RSpec mixes into its example groups stands on no object of
  # an app's class. What a module's own method calls on self may run on an
  # example, though, and so may a call on any object.
  def test_a_module_that_goes_into_the_example_groups
    app = "module Quiet\n  def quiet = 1\n  def told = quiet\nend\nclass Cart\n  include Quiet\n  def text = Shelf::Wide.new(\"a\").to_s\n  def calm = quiet\nend\n"
    groups = Sigfactory::ClosedWorld::GROUPS
    given = [[], [[groups, "Unseen"]], [[nil, "Unseen"]]].map do |mixins|
      late = Sigfactory::Reading::Late.new([], mixins:, joined: Set[groups], extending: [], helpers: nil)
      read = nil
      read = reader(app_text: app) { |entry, on| :late if late.answers?(entry, on, read.classes) }
      [%w[Cart text], %w[Cart calm], %w[Quiet told]].map { |owner, name| names(read.result(owner, false, name.to_sym))&.first }
    end
    assert_equal [%w[String Integer Integer], ["String", "Integer", nil], [nil, nil, nil]], given
  end

  # A test, a script, or a page that holds a helper module may answer a name
  # itself, ahead of the module that the booted app shows.
  def test_a_name_that_the_holder_of_a_helper_answers
    app = "module Quiet\n  def quiet = 1\n  def told = quiet\n  def other = 1\n  def more = other\nend\nclass Cart\n  include Quiet\n  def calm = quiet\nend\n"
    late = Sigfactory::Reading::Late.new([], mixins: [], joined: Set.new, extending: [], helpers: nil, beside: ->(helper, name) { helper == "Quiet" && name == "quiet" })
    read = nil
    read = reader(app_text: app) { |entry, on| :late if late.answers?(entry, on, read.classes) }
    assert_equal [nil, "Integer", "Integer"], [%w[Quiet told], %w[Quiet more], %w[Cart calm]].map { |owner, name| names(read.result(owner, false, name.to_sym))&.first }
  end

  # A library may extend an object with a module that is written inside its
  # class and that nothing has yet, as Capybara extends its driver with the
  # module of the browser.
  def test_a_module_inside_a_class_that_an_object_may_get_later
    driver = ->(body, rest = "") do
      <<~RUBY
        module Shelf
          class Base
            def reset! = nil
          end
          class Driver < Base
            def reset! = nil
            def size = 1
            def told = reset!
            #{body}
          end
          class Plain < Base
            def told = reset!
          end
          #{rest}
        end
      RUBY
    end
    table = "module Chrome\n def reset! = {}\n end\n TABLE = { chrome: Chrome }\n def specialize(name) = extend(TABLE.fetch(name))"
    app = "class Cart\n  def reset = Shelf::Driver.new.reset!\n  def size = Shelf::Driver.new.size\n  def plain = Shelf::Plain.new.told\n  def told = Shelf::Driver.new.told\nend\n"
    nils = ["NilClass"]
    either = %w[Hash NilClass]
    {
      table => [either, ["Integer"], nils, either],
      # The same type from both bodies, and a name that the class lacks.
      "module Chrome\n def reset! = nil\n def other = 1\n end" => [nils, ["Integer"], nils, nils],
      # A module that a class has already answers there as the boot showed.
      "module Chrome\n def reset! = {}\n end\n class Fast < Driver\n include Chrome\n end" => [nils, ["Integer"], nils, nils],
      # A module that names no class is one that stays with the premise.
      "" => [nils, ["Integer"], nils, nils]
    }.each do |body, wanted|
      @dir = Dir.mktmpdir
      read = reader(app_text: app, library: driver.call(body))
      assert_equal wanted, %i[reset size plain told].map { names(read.result("Cart", false, _1)) }, body
      FileUtils.remove_entry(@dir)
      @dir = nil
    end
  end

  # A write by a name that comes from elsewhere: on an object that the app
  # hands on, and on self in a block that some method runs.
  def test_a_variable_that_a_computed_name_may_write
    sheet = "class Sheet\n  def fill(all) = all.each_entry { |key, value| instance_variable_set(\"@\#{key}\", value) }\n  def tone = @tone ||= \"red\"\nend\n"
    { "" => ["String"], "class Cart\n  def go(it) = it.fill(\"tone\" => 1)\nend\n" => nil, "class Cart\n  def go(it) = it.fill(\"tones\" => 1)\nend\n" => ["String"],
      "class Cart\n  def go(it, name) = it.method(:instance_variable_set).call(name, 1)\nend\n" => nil }.each do |app, wanted|
      @dir = Dir.mktmpdir
      File.write(File.join(@dir, "sheet.rb"), sheet)
      root = File.realpath(@dir)
      booted = File.expand_path("../lib/sigfactory/booted/lookup.rb", __dir__)
      File.write(File.join(root, "app.rb"), app)
      assert system(RbConfig.ruby, "-r", "bundler/setup", "-r", booted, "-r", "#{root}/sheet.rb", "-r", "#{root}/app.rb", "-e", "Sigfactory::Lookup.write(ARGV.fetch(0))", "#{root}/lookup.json")
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      read = Sigfactory::Reading.open("#{root}/lookup.json", own: ["#{root}/app.rb"]).reader(env, signatures: "#{root}/sig") {}
      assert_equal [wanted], [names(read.result("Sheet", false, :tone))], app
    ensure
      FileUtils.remove_entry(@dir)
      @dir = nil
    end
  end

  # What each premise that a type takes for granted holds back, by a library
  # and an app where it fails: the type while it is taken, and without it.
  FAILS = {
    named_writes: ["class Keeper\n  def fill(it, name) = it.instance_variable_set(\"@\#{name}\", 1)\nend", "@open = true", %w[TrueClass], nil],
    allocated: ["class Keeper\n  def fill(kind) = kind.allocate\nend", "@open = true", %w[TrueClass], %w[NilClass TrueClass]],
    restored: ["class Keeper\n  def fill(text) = Marshal.load(text)\nend", "@open = true", %w[TrueClass], nil],
    constants: ["class Keeper\n  def fill(on, name) = on.const_set(name, 1)\nend", "@open = Keeper.new", %w[Keeper], nil],
    blocks: ["class Keeper\n  def method_missing(_, &) = \"\".instance_eval(&)\nend", "@open = true\n  def fill = Keeper.new.each { @open = 1 }", %w[Integer TrueClass], nil],
    hooks: ["class Keeper\nend", "@open = true", %w[TrueClass], :unread],
    single_objects: ["class Keeper\nend", "@open = true", %w[TrueClass], :unread]
  }.freeze

  # The type of Till#open where initialize is the code given, with a library.
  def opened(library, code, withdrawn: Set.new, above: "")
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      File.write("#{root}/library.rb", "#{library}\n")
      File.write("#{root}/app.rb", "class Till#{above}\n  def initialize = #{code}\n  def open = @open\nend\n")
      booted = File.expand_path("../lib/sigfactory/booted/lookup.rb", __dir__)
      assert system(RbConfig.ruby, "-r", "bundler/setup", "-r", booted, "-r", "#{root}/library.rb", "-r", "#{root}/app.rb", "-e", "Sigfactory::Lookup.write(ARGV.fetch(0))", "#{root}/lookup.json")
      program = Sigfactory::Reading.open("#{root}/lookup.json", own: ["#{root}/app.rb"], withdrawn: withdrawn) or return :unread
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      names(program.reader(env, signatures: "#{root}/sig") {}.result("Till", false, :open))
    end
  end

  def test_a_premise_that_does_not_hold_takes_its_types_away
    premises = Sigfactory::Reading::Premises
    assert_equal premises::SENTENCES.keys.sort, FAILS.keys.sort
    given = FAILS.to_h do |name, (library, code, *)|
      [name, [opened(library, code), opened(library, code, withdrawn: premises.withdrawn([premises::SENTENCES.fetch(name)]))]]
    end
    assert_equal FAILS.transform_values { _1.last(2) }, given
  end

  # Devise's test helpers write "@current_#{scope}" on a controller that
  # their text does not show, and a query makes its records with allocate.
  def test_what_a_library_does_to_objects_that_its_text_does_not_show
    writer = "class Keeper\n  def fill(it, name) = it.instance_variable_set(\"@op\#{name}\", nil)\nend"
    assert_nil opened(writer, "@open = true")
    assert_equal %w[TrueClass], opened(writer.sub("@op", "@current_"), "@open = true")
    records = "module ActiveRecord\n  class Base\n    def self.instantiate(kind) = kind.allocate\n    def self.descendants = []\n  end\nend"
    assert_equal %w[NilClass TrueClass], opened(records, "@open = true", above: " < ActiveRecord::Base")
  end

  # Module#constants leaves out what private_constant hides, and Ruby finds it
  # all the same. A line of code in a string may write the constant again.
  def test_a_constant_of_a_library_that_is_hidden_or_written_again
    given = {
      "ONE = 1\n  class Kid\n    ONE = \"a\"\n    private_constant :ONE\n    def one = ONE\n  end" => ["String"],
      "ONE = 1\n  class Kid\n    ONE = \"a\"\n    TWO = 2\n    private_constant(\n      # Not for others.\n      :TWO,\n      :ONE\n    )\n    def one = ONE\n  end" => ["String"],
      "ONE = 1\n  class Kid\n    ONE = \"a\"\n    TWO = 2\n    private_constant(:TWO, *constants(false))\n    def one = ONE\n  end" => ["String"],
      "class Base\n    ONE = \"a\"\n    private_constant :ONE\n  end\n  class Kid < Base\n    def one = ONE\n  end\nend\nONE = 1\nmodule Shop" => ["String"],
      "class One\n    def self.tell = 1\n  end\n  class Kid\n    class One\n      def self.tell = \"a\"\n    end\n    private_constant :One\n    def one = One.tell\n  end" => ["String"],
      "ONE = 1\n  def self.late = eval(\"ONE = 'a'\")\n  class Kid\n    def one = ONE\n  end" => nil,
      "ONE = 1\n  def self.late = eval(\"p(ONE => 2)\")\n  class Kid\n    def one = ONE\n  end" => ["Integer"]
    }
    found = given.to_h { |body, _| [body, opened("module Shop\n  #{body}\nend", "@open = Shop::Kid.new.one")] }
    assert_equal given, found
  end

  # A signature speaks of the method that it was read from, so it does not
  # stand in for one that another may answer.
  def test_a_signature_of_a_method_that_another_may_answer
    @dir = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@dir, "sig"))
    File.write(File.join(@dir, "sig/cart.rbs"), "class Cart\n  def total: (untyped) -> Integer\n  def asked: () -> untyped\nend\n")
    app = "class Cart\n  def total(items) = items.sum\n  def asked = total([])\nend\n"
    assert_equal ["Integer"], names(reader(app_text: app).result("Cart", false, :asked))
    assert_nil names(reader(replaced: [:total]).result("Cart", false, :asked))
    assert_equal(["Integer"], names(reader { |entry, _| :signed if entry.name == :total }.result("Cart", false, :asked)))
  end

  def test_a_type_as_rbs_writes_it
    signed = reader.signed
    atom = ->(name) { Sigfactory::Reading::Atom.new(itself: false, name: name, exact: false) }
    written = [%w[TrueClass], %w[TrueClass NilClass], %w[TrueClass FalseClass NilClass], %w[NilClass], %w[String Array], %w[Object]].map { |names| signed.written(names.to_set(&atom)) }
    assert_equal ["true", "true?", "bool?", "nil", "(::Array[untyped] | ::String)", nil], written
  end

  def test_a_part_of_an_intersection_that_names_a_class_says_what_the_value_is
    @dir = Dir.mktmpdir
    Dir.mkdir(File.join(@dir, "sig"))
    File.write(File.join(@dir, "sig/tray.rbs"), "class Tray\n  interface _Held\n  end\n  def held: () -> ((::Tray::_Held & ::String) | nil)\n  def asked: () -> ::Tray::_Held\nend\n")
    read = reader(app_text: "class Tray\n  def held = HELD.fetch(:now)\n  def asked = held\n  def size = held.size\nend\n")
    assert_equal [%w[NilClass String], ["Integer"]], [read.result("Tray", false, :held), read.result("Tray", false, :size)].map { names(_1) }
  end

  def test_answers_of_another_form_are_none
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "lookup.json"), "{}")
      assert_nil Sigfactory::Reading.open(File.join(dir, "lookup.json"), own: [])
      assert_nil Sigfactory::Reading.open(File.join(dir, "none.json"), own: [])
    end
  end

  # Each is a small app with a method `total` of Cart, and what it may give.
  # One that Ruby can lead elsewhere is nil, unknown, or holds both classes.
  WAYS = {
    "a symbol key is a keyword" => ["def pick(a: 5, **rest) = a\n  def total = pick(a: 's')", ["String"]],
    "a string key is none" => ["def pick(a: 5, **rest) = a\n  def total = pick('a' => 's')", nil],
    "& asks the coerce of what it is given" => ["def total = 1 & Coin.new", nil],
    "a list compares with the <=> of its elements" => ["def total = [Coin.new] <=> [1]", nil],
    "a name that a signature says may be nil" => ["def total = self.class.name", %w[NilClass String]],
    "message gives what to_s gives" => ["def total = Refused.new.message", ["Integer"]],
    "super under an alias looks for the name of the def" => ["def sum = super\n  alias total sum", ["Integer"]],
    "a variable that initialize read before it wrote it" => ["def initialize\n    @early = @late\n    @late = 1\n  end\n  def total = @late", %w[Integer NilClass]],
    "an object made with a method of its own" => ["def total = Coin.main.label", %w[Integer String]],
    "a chain in a body of an unknown value" => ["def initialize = @step = Coin.new\n  def go(value) = (@step = @step.after; value)\n  def total = @step", %w[Basket Coin Refused]],
    "a writer made by a name that no text shows" => ["send(\"attr_\#{:writer}\", :open)\n  def initialize = @open = true\n  def total = @open", nil],
    "allocate handed on as a name" => ["MADE = [self].map(&:allocate)\n  def initialize = @open = true\n  def total = @open", %w[NilClass TrueClass]],
    "a loader that builds any object" => ["def initialize = @open = true\n  def total = @open\n  def self.read(text) = Marshal.load(text)", nil],
    "class << self in a block" => ["def initialize = @open = true\n  def total = @open\n  OTHER.class_eval { class << self; def turn = @open = 1; end }", nil]
  }.freeze

  AROUND = <<~RUBY
    class Refused < StandardError
      def to_s = 5
      def after = Basket.new
    end
    class Coin
      def self.main = @main ||= new
      def coerce(other) = [self, other]
      def &(other) = "s"
      def <=>(other) = "s"
      def label = 1
      def after = Refused.new
    end
    def (Coin.main).label = "s"
    OTHER = Class.new
    class Basket
      def sum = 1
      def total = "s"
      def after = self
    end
  RUBY

  def test_ways_that_ruby_can_take
    given = WAYS.to_h do |name, (body, _)|
      @dir = Dir.mktmpdir
      [name, names(reader(app_text: "#{AROUND}class Cart < Basket\n  #{body}\nend\n").result("Cart", false, :total))]
    ensure
      FileUtils.remove_entry(@dir)
      @dir = nil
    end
    assert_equal WAYS.transform_values(&:last), given
  end

  def test_the_body_of_a_module_that_each_class_writes_over
    read = reader(app_text: "module Priced\n  def total = 's'\nend\nclass Cart\n  include Priced\n  def total = 1\nend\n")
    assert_equal %w[Integer String], names(read.result("Priced", false, :total))
  end

  # In each, a loop of a method that calls itself reads another method with a
  # value that the next round no longer has. The reader keeps what it read for
  # the next question, so an answer that hangs on an early round shows here.
  ORDERS = {
    "top then one" => [%w[top one], <<~RUBY],
      class Q
        def top = get(5)
        def get(n)
          v = 1
          i = 0
          while i < 3
            step(v, 5) if n > 9
            v = "s"
            i += 1
          end
          n > 0 ? "a" : 2.5
        end
        def step(v, n) = n == 0 ? nil : get(0)
        def one = step(1, 5)
      end
    RUBY
    "write" => [%w[top one seen], <<~RUBY],
      class Q
        def top = get(5)
        def get(n)
          v = 1
          i = 0
          while i < 3
            step(v, 5) if n > 9
            v = "s"
            i += 1
          end
          n > 0 ? "a" : 2.5
        end
        def step(v, n)
          @seen = n == 0 ? nil : get(0)
          nil
        end
        def one = step(1, 5)
        def seen = @seen
      end
    RUBY
    "in a block" => [%w[top one], <<~RUBY],
      class Q
        def top = get
        def get
          v = nil
          3.times do
            go(v) if v == 7
            v = v.nil? ? 1 : :b
          end
          "end"
        end
        def go(v) = v == 7 ? get : 2.5
        def one = go(7)
      end
    RUBY
    "receiver" => [%w[top one], <<~RUBY],
      class A; def go(q) = q.get; end
      class B < A; end
      class C < A; end
      class Q
        def top = get
        def get
          v = B.new
          i = 0
          while i < 2
            v.go(self) if i > 5
            v = C.new
            i += 1
          end
          "end"
        end
        def one = B.new.go(self)
      end
    RUBY
    "tree walk" => [%w[all leaf_text], <<~RUBY],
      class Node
        def initialize(up) = @up = up
        def all = text
        def text
          part = 1
          [1, 2].each do |x|
            show(part) if x > 5
            part = "s"
          end
          @up ? 2.5 : "text"
        end
        def show(part) = part == 0 ? nil : text
        def leaf_text = show(1)
      end
    RUBY
  }.freeze

  def test_an_answer_hangs_on_no_question_before_it
    ORDERS.each do |form, (asked, text)|
      @dir = Dir.mktmpdir
      owner = text.include?("class Q") ? "Q" : "Node"
      ask = ->(read, name) { names(read.result(owner, false, name.to_sym)) }
      fresh = asked.to_h { [_1, ask.(reader(app_text: text), _1)] }
      asked.permutation.each do |order|
        read = reader(app_text: text)
        assert_equal fresh, order.to_h { [_1, ask.(read, _1)] }, "#{form}, asked in the order #{order.join(", ")}"
      end
    ensure
      FileUtils.remove_entry(@dir)
      @dir = nil
    end
  end
end
