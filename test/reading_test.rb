# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/reading"

# Types read from the bodies that a process runs: a small library and the code
# of an app are loaded in a process of their own, Lookup says there what
# answers each name, and the reader reads the two texts by it.
class ReadingTest < Minitest::Test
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
  def reader(held: [], replaced: [], app_text: APP)
    @dir ||= Dir.mktmpdir
    library, app, lookup = %w[library.rb app.rb lookup.json].map { File.join(File.realpath(@dir), _1) }
    unless File.exist?(lookup)
      File.write(library, LIBRARY)
      File.write(app, app_text)
      booted = File.expand_path("../lib/sigfactory/booted/lookup.rb", __dir__)
      assert system(RbConfig.ruby, "-r", booted, "-r", library, "-r", app, "-e", "Sigfactory::Lookup.write(ARGV.fetch(0))", lookup)
    end
    signatures = File.join(@dir, "sig")
    loader = RBS::EnvironmentLoader.new
    loader.add(path: Pathname(signatures)) if File.directory?(signatures)
    env = RBS::Environment.from_loader(loader).resolve_type_names
    Sigfactory::Reading.open(lookup, own: [app]).reader(env, signatures: signatures, held: held.to_set) { replaced.include?(_1.name) }
  end

  def teardown = @dir && FileUtils.remove_entry(@dir)

  def names(value) = value.is_a?(Sigfactory::Reading::Unknown) ? nil : value.map { _1.itself ? "singleton(#{_1.name})" : _1.name }.sort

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
