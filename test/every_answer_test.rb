# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/object/blank"
require "delegate"
require "tmpdir"
require "open3"
require "sigfactory/every_answer"

# What the bodies that answer a name in a process give.
class EveryAnswerTest < Minitest::Test
  def test_the_owner_and_its_ancestors_may_replace_equal
    mod = Class.new do
      def self.equal? = true
      def empty? = false
    end
    front = Module.new do
      def self.equal?(*) = raise
      def empty? = super
    end
    reader = Sigfactory::EveryAnswer.new([mod]) { _1 }
    assert_equal [mod], reader.send(:own, mod, mod.instance_method(:empty?)).map(&:owner)
    mod.prepend(front)
    reader = Sigfactory::EveryAnswer.new([mod]) { _1 }
    assert_equal [mod], reader.send(:own, mod, mod.instance_method(:empty?)).map(&:owner)
  end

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
    "false || @value.nil?" => [[:bool], ["nil?"]],
    "return nil if @value\ntrue" => [%i[bool nil], []],
    "[1].each { |x| return if x }\ntrue" => [%i[bool nil], []],
    "begin\n  true\nrescue ArgumentError\n  nil\nelse\n  false\nensure\n  1\nend" => [%i[bool nil], []],
    "@value == 1" => [[], ["=="]],
    "case @value\nwhen 1 then true\nelse @value.eql?(2)\nend" => [[:bool], ["eql?"]],
    "case @value\nwhen 1 then true\nend" => [%i[bool nil], []],
    "raise 'no'" => [[], []]
  }.freeze

  # A body that gives only a true value of another on, or ends in a method
  # with another name, with the names of each kind.
  LEANING = {
    "@value == 1 || super" => [["nil?"], ["=="], []],
    "raise 'no'" => [[], [], ["raise"]],
    "@value.nil? && true" => [["nil?"], [], []]
  }.freeze

  # The forms that do not show what they give.
  UNREAD = [
    "@value", "1", "@value.size", "@value || true", "@value&.nil?", "@value.nil?(1)", "@value.present? { 1 }", "@value.is_a?(*@list)",
    "return @value if @other\ntrue", "case @value\nwhen 1 then 1\nelse true\nend", "case @value\nin 1 then true\nend", "x = true", "yield", "@value.send(:nil?)", "return true, false", "while @value\n  break 1\nend"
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

  def test_a_body_names_what_it_stands_on
    LEANING.each do |body, expected|
      read = Sigfactory::EveryAnswer.read(node("def nil?\n#{body}\nend"), "nil?")

      assert_equal expected, [read.asks.sort, read.truths.sort, read.leans.sort], body
    end
  end

  # The classes that answer a method that a body ends with, each with it.
  LEANED = {
    "class Crate < String\n  def empty? = 3\nend" => "empty?",
    "class Crate\n  def self.==(other) = 3\nend" => "==",
    "class Crate\n  def raise(*) = 3\nend" => "raise",
    "class Crate\n  def send(*) = 3\nend" => "send",
    "module Front\n  def send(...) = super\nend\nclass Crate\n  def send(*) = 3\n  prepend Front\nend" => "send"
  }.freeze

  def test_no_method_is_a_delegator_copy_without_delegator
    script = <<~'RUBY'
      require "sigfactory/every_answer"
      Object.send(:remove_const, :Delegator) if defined?(::Delegator)
      answers = Sigfactory::EveryAnswer.new([]) { File.basename(_1) }
      p answers.send(:copied?, Kernel.instance_method(:puts))
    RUBY
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), "-e", script)
    assert status.success?, err
    assert_equal "false", out.strip
  end

  def test_a_replacement_of_nil_equality_cannot_make_a_body_look_like_nil
    # Keep the replacement out of the process that runs the other tests.
    Dir.mktmpdir do |dir|
      script = File.join(dir, "comparison.rb")
      File.write(script, <<~'RUBY')
        require "sigfactory/every_answer"
        classes = [BasicObject, Kernel, NilClass, TrueClass, FalseClass, Object]
        answers = -> { Sigfactory::EveryAnswer.new(classes) { File.basename(_1) }.answers }
        puts answers.call.fetch("==").gives
        class NilClass
          def ==(other) = :unexpected
        end
        class Other
          def blank? = unknown(1)
        end
        classes << Other
        result = answers.call
        puts result.fetch("==").held
        puts result.fetch("blank?").held
        puts result.fetch("equal?").gives
      RUBY
      out, err, status = Open3.capture3(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), script)
      assert status.success?, err
      before, equality, unknown, identity = out.lines.map(&:strip)
      assert_equal "bool", before
      assert_match(/NilClass#==/, equality)
      assert_match(/Other#blank\?/, unknown)
      assert_equal "bool", identity
    end
  end

  def test_a_body_is_held_by_another_class_that_answers_what_it_ends_with
    base = [BasicObject, Kernel, Object, Module, Class, String, Array]
    LEANED.each do |text, name|
      own = ->(path) { File.basename(path).start_with?("case") }

      assert_nil Sigfactory::EveryAnswer.new(base, own: own) { _1 }.send(:leaning, name), name
      refute_nil Sigfactory::EveryAnswer.new(base + loaded(text), own: own) { _1 }.send(:leaning, name), text
    end
    assert_nil Sigfactory::EveryAnswer.new(base + loaded("class Crate\n  def empty? = 3\nend")) { _1 }.send(:leaning, "empty?")
  end

  def test_the_copy_of_resolv_in_rubygems_counts_as_resolv
    require "resolv"
    # RubyGems of Ruby 4.1 holds no copy any more.
    begin
      require "rubygems/vendor/resolv/lib/resolv"
    rescue LoadError
      nil
    end
    senders = [Resolv, *(Gem::Resolv if Gem.const_defined?(:Resolv, false))].map { _1::DNS::Requester::TCP::Sender }

    assert_nil Sigfactory::EveryAnswer.new([BasicObject, Kernel, Object, *senders]) { _1 }.send(:leaning, "send")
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
    given = answers([BasicObject, Kernel, NilClass, TrueClass, FalseClass, IO::Buffer, Comparable, Object, Delegator, SimpleDelegator, *Delegator.ancestors])

    assert_equal({ "!" => "bool", "!=" => "bool", "equal?" => "bool", "is_a?" => "bool", "kind_of?" => "bool", "instance_of?" => "bool", "nil?" => "bool", "==" => "bool", "eql?" => "bool" },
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
    "class Some\n  def ==(other)\n    case other\n    when Some then true\n    end\n  end\nend" => { "==" => "bool?" },
    "class Alike\n  def ==(other) = eql?(other)\n  def eql?(other) = 1\nend" => { "==" => nil, "eql?" => nil },
    "class Proc2\n  %i[nil? ==].each { |name| define_method(name) { |*a, &b| @held.__send__(name, *a, &b) } }\nend" => {},
    "class Odd\n  %i[nil? ==].each { |name| define_method(name) { |*a, &b| @held.__send__(:size, *a, &b) } }\nend" => { "nil?" => nil, "==" => nil },
    "module Front
  def nil? = super
end
class Odd
  prepend Front
  def nil? = 3
end" => { "nil?" => nil },
    # A call with no argument raises.
    "class Other\n  def nil?(value) = value\nend" => {},
    # The one asked by another is held with it.
    "class Odd\n  def equal?(other) = other.nil?\n  def nil? = 1\nend" => { "nil?" => nil, "equal?" => nil },
    "class Bare < BasicObject\n  def method_missing(name, *) = [name]\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil, "present?" => nil, "blank?" => nil, "eql?" => nil },
    "class Bare < BasicObject\nend" => {},
    "class Proxy < BasicObject\n  def method_missing(...) = @held.__send__(...)\nend" => {},
    "class Bare\n  undef_method :nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Bare\n  private :nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Top < BasicObject\n  def method_missing(name, *) = name\nend\nclass Bare < Top\n  def method_missing(name, *) = super\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil, "present?" => nil, "blank?" => nil, "eql?" => nil }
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
    "class Odd\n  def ==(other) = 1\n  alias_method :same, :==\n  alias eql? same\nend" => { "==" => nil, "eql?" => nil },
    "class Own\n  alias eql? ==\nend" => {},
    "class Odd\n  alias nil? held\nend" => { "nil?" => nil },
    "class Odd\n  define_method(:nil?) { 1 }\nend" => { "nil?" => nil },
    "class Odd\n  define_method(\"nil?\") { 1 }\nend" => { "nil?" => nil },
    "class Odd\n  macro :nil?\nend" => { "nil?" => nil },
    "class Odd\n  attr_reader :nil?\nend" => { "nil?" => nil },
    "def self.included(base) = base.define_method(:nil?) { 1 }" => { "nil?" => nil },
    "class Bare < BasicObject\n  def method_missing(name, *) = [name]\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil, "present?" => nil, "blank?" => nil, "eql?" => nil },
    "class Bare < ::BasicObject\n  include Odd\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil, "present?" => nil, "blank?" => nil, "eql?" => nil },
    "class Bare < BasicObject\n  include ::Kernel\nend" => {},
    "class Proxy < BasicObject\n  def method_missing(...) = @held.__send__(...)\nend" => {},
    "class Bare\n  undef_method :nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Bare\n  undef nil?\n  def method_missing(name, *) = [name]\nend" => { "nil?" => nil },
    "class Dsl < Other\n  [:gem].each { |x| undef_method x }\n  def method_missing(name, *) = [name]\nend" => {},
    "class Dsl < Other\n  [:gem, :nil?].each { |x| undef_method x }\n  def method_missing(name, *) = [name]\nend" => { "!" => nil, "!=" => nil, "equal?" => nil, "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil, "present?" => nil, "blank?" => nil, "==" => nil, "eql?" => nil },
    "class Below < Lib::Top\n  def method_missing(name, *) = [name]\nend\nclass Top < BasicObject\n  def method_missing(name, *) = @held.send(name)\nend" => { "is_a?" => nil, "kind_of?" => nil, "instance_of?" => nil, "nil?" => nil, "present?" => nil, "blank?" => nil, "eql?" => nil },
    "class Odd\n  [:==, :<].each do |name|\n    define_method(name) { |other| [name, other] }\n  end\nend" => { "==" => nil },
    "class Odd\n  [:==, :<].each { |name| puts name }\nend" => {},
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

  # Asked twice, so each case also shows that what the first boot kept of the
  # files changes no answer of the next one.
  def answers(modules, columns: {}, files: [])
    path = File.join(@dir ||= Dir.mktmpdir, "cache/#{@caches = @caches.to_i + 1}.json")
    cold, warm = Array.new(2) { Sigfactory::EveryAnswer.new(modules.uniq, columns: columns, files: files, cache: Sigfactory::LibraryCache.new(path)) { File.basename(_1) }.answers }
    assert_equal cold, warm
    cold
  end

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
