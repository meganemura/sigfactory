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
  def reader(held: [], replaced: [])
    @dir ||= Dir.mktmpdir
    library, app, lookup = %w[library.rb app.rb lookup.json].map { File.join(File.realpath(@dir), _1) }
    unless File.exist?(lookup)
      File.write(library, LIBRARY)
      File.write(app, APP)
      booted = File.expand_path("../lib/sigfactory/booted/lookup.rb", __dir__)
      assert system(RbConfig.ruby, "-r", booted, "-r", library, "-r", app, "-e", "Sigfactory::Lookup.write(ARGV.fetch(0))", lookup)
    end
    env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
    Sigfactory::Reading.open(lookup, own: [app]).reader(env, signatures: File.join(@dir, "sig"), held: held.to_set) { replaced.include?(_1.name) }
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

  def test_answers_of_another_form_are_none
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "lookup.json"), "{}")
      assert_nil Sigfactory::Reading.open(File.join(dir, "lookup.json"), own: [])
      assert_nil Sigfactory::Reading.open(File.join(dir, "none.json"), own: [])
    end
  end
end
