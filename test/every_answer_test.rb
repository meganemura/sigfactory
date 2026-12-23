# frozen_string_literal: true

require "test_helper"
require "delegate"
require "tmpdir"
require "sigfactory/every_answer"

# What the bodies that answer a name in a process give.
class EveryAnswerTest < Minitest::Test
  # A body of `nil?` with the kinds it gives and the names it asks.
  BODIES = {
    "true" => [[:bool], []],
    "nil" => [[:nil], []],
    "" => [[:nil], []],
    "@value.nil?" => [[], ["nil?"]],
    "!@value" => [[], ["!"]],
    "@value != 1" => [[], ["!="]],
    "super" => [[], ["nil?"]],
    "@value ? true : @other.blank?" => [[:bool], ["blank?"]],
    "true if @value" => [%i[bool nil], []],
    "true unless @value" => [%i[bool nil], []],
    "@value && true" => [%i[bool nil], []],
    "@value.nil? && true" => [[:bool], ["nil?"]],
    "@value.nil? || false" => [[:bool], ["nil?"]],
    "return nil if @value\ntrue" => [%i[bool nil], []],
    "[1].each { |x| return if x }\ntrue" => [%i[bool nil], []],
    "begin\n  true\nrescue ArgumentError\n  nil\nelse\n  false\nensure\n  1\nend" => [%i[bool nil], []],
    "raise 'no'" => [[], []]
  }.freeze

  # The forms that do not show what they give.
  UNREAD = [
    "@value", "1", "@value.size", "@value || true", "@value&.nil?", "@value.nil?(1)", "@value.present? { 1 }", "@value.is_a?(*@list)",
    "return @value if @other\ntrue", "case @value\nwhen 1 then true\nend", "x = true", "yield", "@value.send(:nil?)", "return true, false", "while @value\n  break 1\nend"
  ].freeze

  # A method_missing with whether it hands the call on.
  MISSING = {
    "def method_missing(name, *args, &block) = @held.__send__(name, *args, &block)" => true,
    "def method_missing(name, *args) = @held.public_send(name, *args)" => true,
    "def method_missing(...) = @held.send(...)" => true,
    "def method_missing(name, *) = super" => :raises,
    "def method_missing(name, *args) = @held.send(:other, name)" => false,
    "def method_missing(name, *args)\n  name = :other\n  @held.send(name)\nend" => false,
    "def method_missing(name, *args) = send(name)" => false,
    "def method_missing(name, *args) = name" => false
  }.freeze

  def test_a_body_gives_what_each_way_out_of_it_gives
    BODIES.each do |body, (kinds, asks)|
      read = Sigfactory::EveryAnswer.read(node("def nil?\n#{body}\nend"), "nil?")

      assert_equal [kinds.sort, asks], [read.kinds.sort, read.asks.sort], body
    end
  end

  def test_a_form_that_does_not_show_its_value_is_not_read
    UNREAD.each do |body|
      assert_raises(Sigfactory::EveryAnswer::Unread, body) { Sigfactory::EveryAnswer.read(node("def nil?\n#{body}\nend"), "nil?") }
    end
  end

  def test_a_method_missing_is_read_where_it_hands_the_call_on
    MISSING.each do |text, handed|
      given = begin
        read = Sigfactory::EveryAnswer.read(node(text), "nil?", missing: true)
        read.asks.any? || :raises
      rescue Sigfactory::EveryAnswer::Unread
        false
      end

      assert_equal handed, given, text
    end
  end

  def test_ruby_itself_gives_true_or_false
    given = answers([BasicObject, Kernel, NilClass, Object, Delegator, SimpleDelegator, *Delegator.ancestors])

    assert_equal({ "!" => "bool", "!=" => "bool", "equal?" => "bool", "is_a?" => "bool", "kind_of?" => "bool", "instance_of?" => "bool", "nil?" => "bool" },
                 given.transform_values(&:gives).except("present?", "blank?"))
  end

  # Each class of a library with the names it takes away or makes wider.
  CLASSES = {
    "class Plain\n  def size = 1\nend" => {},
    "class Own\n  def nil? = true\nend" => {},
    "class Some\n  def nil?\n    true if @value\n  end\nend" => { "nil?" => "bool?" },
    "class Odd\n  def nil? = 1\nend" => { "nil?" => nil },
    "class Odd\n  define_method(:nil?) { 1 }\nend" => { "nil?" => nil },
    "class Odd\n  attr_reader :held\n  alias nil? held\nend" => { "nil?" => nil },
    "class Odd\n  class << self\n    def nil? = 1\n  end\nend" => { "nil?" => nil },
    "module Odd\n  refine(String) { def nil? = 1 }\nend" => { "nil?" => nil },
    # A call with no argument raises.
    "class Other\n  def nil?(value) = value\nend" => {},
    # The one asked by another is held with it.
    "class Odd\n  def equal?(other) = other.nil?\n  def nil? = 1\nend" => { "nil?" => nil, "equal?" => nil },
    "class Bare < BasicObject\n  def method_missing(name, *) = [name]\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil },
    "class Bare < BasicObject\nend" => {},
    "class Proxy < BasicObject\n  def method_missing(...) = @held.__send__(...)\nend" => {},
    "class Bare\n  undef_method :nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Bare\n  private :nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Top < BasicObject\n  def method_missing(name, *) = name\nend\nclass Bare < Top\n  def method_missing(name, *) = super\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil }
  }.freeze

  def test_one_body_of_a_library_is_enough
    base = answers([BasicObject, Kernel, NilClass]).transform_values(&:gives)
    CLASSES.each do |text, changed|
      assert_equal base.merge(changed), answers([BasicObject, Kernel, NilClass, *loaded(text)]).transform_values(&:gives), text
    end
  end

  # A file that the process has not loaded, with what it makes of the names.
  LATER = {
    "class Plain\n  def size = 1\n  def save = delete(:nil?)\nend" => {},
    "class Own\n  def nil? = true\n  alias_method :is_a?, :nil?\nend" => {},
    "class Odd\n  def nil? = 1\nend" => { "nil?" => nil },
    "class Odd\n  def held = 1\n  alias nil? held\nend" => { "nil?" => nil },
    "class Odd\n  alias nil? held\nend" => { "nil?" => nil },
    "class Odd\n  define_method(:nil?) { 1 }\nend" => { "nil?" => nil },
    "class Odd\n  define_method(\"nil?\") { 1 }\nend" => { "nil?" => nil },
    "class Odd\n  macro :nil?\nend" => { "nil?" => nil },
    "class Odd\n  attr_reader :nil?\nend" => { "nil?" => nil },
    "def self.included(base) = base.define_method(:nil?) { 1 }" => { "nil?" => nil },
    "class Bare < BasicObject\n  def method_missing(name, *) = [name]\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil },
    "class Bare < ::BasicObject\n  include Odd\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil },
    "class Bare < BasicObject\n  include ::Kernel\nend" => {},
    "class Proxy < BasicObject\n  def method_missing(...) = @held.__send__(...)\nend" => {},
    "class Bare\n  undef_method :nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Bare\n  undef nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Dsl < Other\n  [:gem].each { |x| undef_method x }\n  def method_missing(name, *) = [name]\nend" => {},
    "class Dsl < Other\n  [:gem, :nil?].each { |x| undef_method x }\n  def method_missing(name, *) = [name]\nend" => { "!" => nil, "!=" => nil, "equal?" => nil, "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil },
    "class Below < Lib::Top\n  def method_missing(name, *) = [name]\nend\nclass Top < BasicObject\n  def method_missing(name, *) = @held.send(name)\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil },
    "class Fine\n  def method_missing(name, *) = [name]\nend" => {}
  }.freeze

  def test_a_file_that_is_not_loaded_counts_by_its_text
    base = answers([BasicObject, Kernel, NilClass]).transform_values(&:gives)
    Dir.mktmpdir do |dir|
      LATER.each_with_index do |(text, changed), index|
        File.write(file = File.join(dir, "later#{index}.rb"), text)

        assert_equal base.merge(changed), answers([BasicObject, Kernel, NilClass], files: [file]).transform_values(&:gives), text
      end
    end
  end

  def test_a_column_takes_the_name_of_its_question_away
    given = answers([BasicObject, Kernel, NilClass], columns: { "nil" => "Order" })

    assert_equal "the column nil of Order", given.fetch("nil?").held
    assert_equal "bool", given.fetch("is_a?").gives
  end

  def test_the_body_that_holds_a_name_is_named
    found = loaded("class Odd\n  def nil? = 1\nend")

    assert_match(/\AOdd#nil\? \(.+:\d+\)\z/, answers([Kernel, *found]).fetch("nil?").held.sub(/#<Module:\w+>::/, ""))
  end

  private

  def node(text) = Prism.parse(text).value.statements.body.first

  def answers(modules, columns: {}, files: []) = Sigfactory::EveryAnswer.new(modules.uniq, columns: columns, files: files) { File.basename(_1) }.answers

  # The classes and modules that a text makes, in a namespace of its own.
  def loaded(text)
    space = Module.new
    file = File.join(@dir ||= Dir.mktmpdir, "case#{@count = @count.to_i + 1}.rb")
    File.write(file, text)
    before = ObjectSpace.each_object(Module).to_set(&:object_id)
    space.module_eval(text, file, 1)
    @kept = [@kept, space]
    ObjectSpace.each_object(Module).reject { before.include?(_1.object_id) }
  end

  def teardown
    FileUtils.remove_entry(@dir) if @dir
  end
end
