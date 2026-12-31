# frozen_string_literal: true

# What LiteralConstants gives for the texts alone. Each text of the second
# table runs as written: some code in it makes a read of the constant give
# a value of another type, so the constant has none.
require "test_helper"
require "hegel"
require "sigfactory/literal_constants"

class LiteralConstantsTest < Minitest::Test
  include Hegel::Syntax::Methods

  def types(*texts, unread: [], others: [], **) = Sigfactory::LiteralConstants.types(texts.each_with_index.to_h { |text, index| ["lib/#{index}.rb", text] }, unread, others, **)

  VALUES = {
    "90" => "::Integer", "-1" => "::Integer", "1.5" => "::Float", "60 * 60 + 1" => "::Integer", "(2 - 1)" => "::Integer",
    '"a"' => "::String", '"a#{1}"' => "::String", '"a".freeze' => "::String", ":a" => "::Symbol", "/a/" => "::Regexp", "true" => "bool",
    "1..2" => "::Range[::Integer]", "[1]" => "::Array[::Integer]", "[1].freeze" => "::Array[::Integer]",
    '[1, "a"].freeze' => "::Array[(::Integer | ::String)]", "[].freeze" => "::Array[untyped]", "[1, *LIST].freeze" => "::Array[untyped]",
    "[build].freeze" => "::Array[untyped]", "[[1].freeze].freeze" => "::Array[::Array[untyped]]", "[[1]].freeze" => "::Array[::Array[untyped]]",
    "{ a: 1 }" => "::Hash[untyped, ::Integer]", "{ a: 1 }.freeze" => "::Hash[untyped, ::Integer]", '{ a: "b", c: nil }' => "::Hash[untyped, ::String?]", "{ a: 1, **rest }.freeze" => "::Hash[untyped, untyped]"
  }.freeze

  def test_the_type_of_each_literal
    VALUES.each { |value, type| assert_equal({ "Shop::NAME" => type }, types("class Shop\n  NAME = #{value}\nend\n"), value) }
  end

  # The class that the booted app held for each value beside a literal, and
  # the type. A definition of the texts may answer each call.
  MADE = {

    '"<b>".html_safe' => ["ActiveSupport::SafeBuffer", "::ActiveSupport::SafeBuffer"],
    "Mutex.new" => ["Thread::Mutex", "::Thread::Mutex"], "new" => ["Shop", "::Shop"], "Rate.new(1)" => ["Shop::Rate", "::Shop::Rate"],
    "[1] + build" => ["Array", "::Array[untyped]"], "[1].index_by(&:name)" => ["Hash", "::Hash[untyped, ::Integer]"],
    "{ a: 1 }.invert" => ["Hash", "::Hash[untyped, untyped]"], "{ a: 1 }.map { |k, v| k }" => ["Array", "::Array[untyped]"], '("a".."c").to_a' => ["Array", "::Array[untyped]"]
  }.freeze

  def held(value, kind, *texts, answered: ->(*) { false }, **) = types("class Shop\n  NAME = #{value}\nend\n", *texts, held: { "Shop::NAME" => kind }, answered:, **)["Shop::NAME"]

  def test_compact_drops_nil_elements_and_values_but_keeps_false
    assert_equal "::Array[::Integer]", held("[1, nil].compact", "Array")
    assert_equal "::Array[bool]", held("[false, nil].compact.freeze", "Array")
    assert_equal "::Hash[untyped, ::Integer]", held("{a: 1, b: nil}.compact", "Hash")
    assert_equal "::Array[bool]", held("{a: false, b: nil}.compact.values", "Array")
    assert_equal "::Hash[untyped, untyped]", held("{a: nil}.compact", "Hash")
    assert_equal "::Array[untyped]", held("[unknown, nil].compact", "Array")
    assert_equal "::Array[untyped]", held("[1, nil].compact", "Array", "Shop::NAME << nil")
    assert_equal "::Hash[untyped, untyped]", held("{a: 1, b: nil}.compact", "Hash", "Shop::NAME[:b] = nil")
    assert_nil held("{a: 1}.compact", "Hash", answered: ->(name, owners, _) { name == "compact" && owners.include?("Hash") })
  end

  def test_a_value_whose_class_the_text_and_the_booted_app_settle
    MADE.each do |value, (kind, type)|
      assert_equal type, held(value, kind), value
      assert_nil held(value, "Other"), value if type.end_with?(kind) && value.end_with?("new", "new(1)")
      assert_nil held(value, kind, "Shop::NAME = :other\n"), value
    end
  end

  # The booted app says which class a constant held there, and another run may
  # give it another.
  def test_a_class_that_the_run_chooses_has_no_type
    ["class Shop::Rate\nend\n", "Shop::Rate = Struct.new(:one)\n", "Shop::Rate = ::Data.define\n"].each { assert_equal "::Shop::Rate", held("Rate.new(1)", "Shop::Rate", _1), _1 }
    ["Shop::Rate = ENV[\"A\"] ? One : Two\n", "Shop::Rate = Two\n", "Shop::Rate = Struct.new(:one).then { Two }\n", "class Shop::Rate\nend\nShop::Rate = Struct.new(:one) if late\n"].each { assert_nil held("Rate.new(1)", "Shop::Rate", _1), _1 }
  end

  # A method that the texts define may answer in place of Ruby's own.
  def test_a_value_that_a_method_of_the_app_may_give_has_no_type
    MADE.each { |value, (kind, _)| assert_nil held(value, kind, answered: ->(*) { true }), value }
  end

  def test_a_value_that_turns_on_more_than_the_text_has_no_type
    { "[1].map { break 7 }" => "Array", "[1].first" => "Integer", "[1].map" => "Enumerator", "Rate&.new" => "Shop::Rate", "build.new" => "Shop::Rate",
      "[1]&.to_set" => "Set", "name.html_safe" => "ActiveSupport::SafeBuffer", "OTHER.to_set" => "Set" }.each do |value, kind|
      assert_nil held(value, kind), value
    end
  end

  def test_a_list_of_constants_and_their_reads
    text = "class Shop\n  SMALL = 1\n  LARGE = SMALL * 2\n  EITHER = [ONE = \"a\", TWO = \"b\"]\n  LOOP = LOOP\n  NONE = BUILT\n  BUILT = build\nend\n"
    readable = %w[SMALL LARGE EITHER ONE TWO LOOP NONE BUILT].map { "Shop::#{_1}" }
    assert_equal({ "Shop::SMALL" => "::Integer", "Shop::LARGE" => "::Integer", "Shop::EITHER" => "::Array[untyped]", "Shop::ONE" => "::String", "Shop::TWO" => "::String" }, types(text, readable:))
  end

  # A send of a name that the text gives is the call of it, and a command
  # that starts Ruby may hold the write in pieces.
  def test_a_write_through_a_sent_name_or_a_command_takes_every_type
    shop = "class Shop\n  LIMIT = 3\nend\n"
    ["Shop.public_send(:to_enum, ARGV[0].to_sym, ARGV[1], 1).each { nil }", "Shop.singleton_class.send(:alias_method, :small, ARGV[0])",
     "Shop.singleton_class.send(:def_delegator, :itself, ARGV[0])", "puts `rails runner 'Shop.const_\#{:set}(:A, 1)'`", "system(\"ruby\", \"-e\", \"Shop.const_\#{:set}(ARGV[0], 1)\")",
     "puts `ruby -e 'Shop.\#{ARGV[0]}(1)'`"].each do |line|
      assert_empty types(shop, line), line
    end
    ["Shop.public_send(:to_enum, :each).each { nil }", "Shop.singleton_class.send(:alias_method, :small, :name)", "puts `rails runner 'Shop.name'`", "puts \"shop.\#{ARGV[0]}\"",
     "puts \"https://shop.\#{ARGV[0]}/x\""].each do |line|
      assert_equal({ "Shop::LIMIT" => "::Integer" }, types(shop, line), line)
    end
  end

  # A script that the app loads runs with it, however the load spells it.
  def test_a_script_of_its_own_that_the_app_loads_counts
    texts = { "app/shop.rb" => "class Shop\n  LIMIT = 3\nend\n", "bin/bench" => "#!/usr/bin/env ruby\nrunner = Kernel\nputs runner\n" }
    assert_equal({ "Shop::LIMIT" => "::Integer" }, Sigfactory::LiteralConstants.types(texts, [], []))
    ["load(Rails.root.join(\"bin/be\" \"nch\"))", "def go\n  start = \"bin/be\"\n  load(Rails.root.join(\"\#{start}nch\"))\nend"].each do |line|
      assert_empty Sigfactory::LiteralConstants.types(texts.merge("app/late.rb" => "#{line}\n"), [], []), line
    end
  end

  def test_other_values_have_no_type
    ["nil", "build", "60 / 7", "60 / 7.0", "5.minutes(1)", "1.5.months", "5.minutes * 2.minutes", "5.minutes / 2", "5.minutes.ago", "[1] * 2", "{}.merge(build)", "root.join(\"a\")", "Rails.root", "{}.merge({}) { 1 }", "ENV[\"A\"]", "[1].map { _1 }", "[1].sort.freeze", "OTHER", "1..nil", "[1]&.freeze"].each do |value|
      assert_empty types("class Shop\n  NAME = #{value}\nend\n"), value
    end
  end

  DURATION = "::ActiveSupport::Duration"
  CALLS = {
    "60.5 * 2" => "::Float", "5.minutes" => DURATION, "(-1).day" => DURATION, "1.5.hours.freeze" => DURATION, "2.months" => DURATION, "1.day + 5.minutes" => DURATION,
    "60 * 5.minutes" => DURATION, "5.minutes * 2.0" => DURATION, "5 - 1.minute" => DURATION, "5.minutes.to_i" => "::Integer", "10.megabytes" => "::Integer",
    "1.5.megabytes" => "::Float", "[1] + [2]" => "::Array[::Integer]", "%w[a].to_set.freeze" => "::Set[untyped]", "{ a: 1 }.merge(b: 2)" => "::Hash[untyped, ::Integer]",
    "{ a: 1 }.merge({ b: 2 }).keys" => "::Array[untyped]", "Rails.root.join(\"a\", \"b\")" => "::Pathname", "Rails.public_path.join(\"a\").freeze" => "::Pathname"
  }.freeze

  def test_a_block_argument_can_be_nil_after_boot
    callback = "class Shop\n  def self.callback = ENV['EMPTY'] ? nil : :to_s\nend"
    block = "(&callback&.method(:==))"
    ["[1].map", "{}.map", "(1..2).map"].each do |call|
      assert_nil held(call + block, "Array", callback), call
      assert_equal "::Array[untyped]", held(call + "(&:to_s)", "Array"), call
    end
    ["[1].index_with", "{}.transform_keys"].each do |call|
      assert_nil held(call + block, "Hash", callback), call
      assert_nil held(call + "(*args, &callback&.method(:==))", "Hash", callback), call
      assert_equal "::Hash[untyped, untyped]", held(call + "({}, &callback&.method(:==))", "Hash", callback), call
    end
    assert_equal "::Array[::Integer]", held("[1].sort" + block, "Array", callback)
  end

  def test_parentheses_around_a_literal_do_not_change_what_a_splat_supplies
    ["[1].index_with", "{}.transform_keys"].each do |call|
      ["*([{}])", "**({a: 1})", "*(([{}]))", "**({**({a: 1})})"].each do |arg|
        assert_equal "::Hash[untyped, untyped]", held("#{call}(#{arg})", "Hash"), arg
      end
      ["*([])", "**({})", "*([*(args)])", "**({**(options)})", "*([{}]; [])"].each do |arg|
        assert_nil held("#{call}(#{arg})", "Hash"), arg
      end
    end
  end

  def test_a_splat_can_leave_a_call_without_the_argument_that_made_it_a_hash_at_boot
    ["[1].index_with", "{}.transform_keys"].each do |call|
      ["", "(*args)", "(**options)", "(**{})", "(**{**options})", "(*[*args])", "(*[{}].take(rand(2)))"].each do |args|
        assert_nil held(call + args, "Hash"), call + args
      end
      ["({})", "(a: 1)", "(**{a: 1})", "(**{**{a: 1}})", "(*[{}])", " { 1 }"].each do |args|
        assert_equal "::Hash[untyped, untyped]", held(call + args, "Hash"), call + args
      end
    end
  end

  # The booted app holds a value of the class under the name (Workspace).
  def test_calls_on_a_literal
    CALLS.each { |value, type| assert_equal({ "Shop::NAME" => type }, types("class Shop\n  NAME = #{value}\nend\n"), value) }
  end

  # Each may put another method in the place of the one the type stands on.
  def test_another_method_of_the_name_takes_the_type
    shop = "class Shop\n  WAIT = 5.minutes\n  ALL = { a: 1 }.merge(b: 2)\n  LIMIT = 3\nend\n"
    all = { "Shop::WAIT" => DURATION, "Shop::ALL" => "::Hash[untyped, ::Integer]", "Shop::LIMIT" => "::Integer" }
    assert_equal all, types(shop, "go(minutes: 5, merge: 1)", "[{}].map(&:merge)")
    ["class Integer\n  def minutes = 1\nend", "Integer.define_method(:minutes) { 1 }", "class Integer\n  attr_reader :minutes\nend", "Integer.alias_method(:minutes, :to_s)",
     "class Integer\n  alias minutes to_s\nend", "Integer.class_eval(\"def minutes = 1\")"].each { assert_equal all.except("Shop::WAIT"), types(shop, _1), _1 }
    ["Hash.prepend(Odd)\nmodule Odd\n  def merge(*) = 1\nend", "Hash.define_method(\"merge\") { 1 }"].each { assert_equal all.except("Shop::ALL"), types(shop, _1), _1 }
    assert_equal({ "Shop::LIMIT" => "::Integer" }, types(shop, "using Odd"))
  end

  READS = "class Shop\n  SMALL = 3\n  BIG = SMALL * 2\n  KINDS = %w[a].freeze\n  MORE = KINDS + [\"b\"]\n  SAME = KINDS\nend\n"

  # A value may read a constant that no library holds and that the booted
  # app showed.
  def test_a_value_that_reads_a_constant
    small = { "Shop::SMALL" => "::Integer", "Shop::KINDS" => "::Array[untyped]" }
    every = %w[Shop::SMALL Shop::KINDS]
    assert_equal small, types(READS)
    assert_equal({ **small, "Shop::BIG" => "::Integer", "Shop::MORE" => "::Array[untyped]", "Shop::SAME" => "::Array[untyped]" }, types(READS, readable: every))
    assert_equal({ **small, "Shop::BIG" => "::Integer" }, types(READS, readable: %w[Shop::SMALL]))
    # Another class writes the name, which the booted app did not show.
    assert_equal small.merge("Late::SMALL" => "::Integer", "Shop::MORE" => "::Array[untyped]", "Shop::SAME" => "::Array[untyped]"), types(READS, "class Late\n  SMALL = 4\nend\n", readable: every)
    assert_empty types("class Shop\n  ONE = TWO\n  TWO = ONE\nend\n", readable: %w[Shop::ONE Shop::TWO])
  end

  # Both names give one object.
  def test_a_method_on_an_alias_is_on_the_value
    found = types(READS, "def SAME.first = 1\n", readable: %w[Shop::SMALL Shop::KINDS])
    assert_equal({ "Shop::SMALL" => "::Integer", "Shop::BIG" => "::Integer" }, found)
  end

  def test_the_path_is_the_nesting
    assert_equal({ "A::B::ONE" => "::Integer", "C::D::TWO" => "::Integer" }, types("module A\n  class B\n    ONE = 1\n  end\nend\nclass C::D\n  TWO = 2\nend\n"))
    ["class A\n  class << self\n    ONE = 1\n  end\nend", "module A\n  class B::C\n    ONE = 1\n  end\nend", "Class.new { ONE = 1 }", "ONE = 1",
     "class A\n  build { ONE = 1 }\nend"].each { assert_empty types(_1), _1 }
  end

  HELD = "class Shop\n  LIMIT = 90\nend\n"

  # Each writes the name with another type somewhere.
  WRITES = [
    "class Late < Shop\n  LIMIT = :late\nend", "LIMIT = :top", "Shop::LIMIT = :late", "class Shop\n  LIMIT ||= build\nend", "class Shop\n  LIMIT, B = :a, 1\nend",
    "Shop.const_set(:LIMIT, :late)", 'Shop.const_set("LIMIT", build)', "Shop.send(:const_set, :LIMIT, :late)", 'stub_const("Shop::LIMIT", :late)',
    "stub_const(Shop, :LIMIT, :late)", "stub_const(\"\#{described_class}::LIMIT\", :late)", "class_double(\"Shop::LIMIT\").as_stubbed_const", "name = :LIMIT\nShop.public_send(:remove_const, name)", "write(LIMIT: :late)", "run(\"Shop::LIMIT = :late\")", "Shop.stub_const(:LIMIT, :late) { }", "class Shop\n  autoload :LIMIT, \"x\"\nend",
    "Shop.autoload(:LIMIT, \"x\")", "class LIMIT\nend", "Struct.new(\"LIMIT\")", "S = Struct\nS.new(\"LIMIT\", :a)", "module Other\n  class LIMIT\n  end\nend",
    "Shop.class_eval(\"LIMIT = :late\")", "Shop.class_eval { const_set(:LIMIT, :late) }", "def Shop.write = const_set(:LIMIT, build)"
  ].freeze

  # Each may write a name the text does not give, or run code it hides.
  HIDDEN = [
    "Shop.const_set(name, :late)", "Shop.public_send(name, :LIMIT, :late)", "Shop.send(*args)", "Shop.method(:const_set).call(:LIMIT, :late)",
    "Shop.instance_method(name)", "eval(code)", "Shop.class_eval(code)", 'Shop.class_eval("#{name} = 1")', "ERB.new(code).result", "RubyVM::InstructionSequence.compile(code)",
    "Object.const_get(:ERB).new(code)", "names.each(&:eval)", "alias put const_set", "class Shop\n  alias_method :put, :const_set\nend", "[Shop, :LIMIT].inject(:const_set)", "[:LIMIT].inject(Shop, :const_set) { nil }", "[Shop, :LIMIT].inject(:const_set, &nil)",
    "load path", "load \"/etc/limits.rb\"", "load \"tmp/override\"", "file = Rails.root.join(\"config\", \"limits.rules\")\nload file", "file = \"lib/1.rb\"\nfile << \"x\"\nload file",
    "def run(file) = load(file)", "names.each { load _1 }",
    "method(:load).call(\"public/limits.rules\")", "%w[config/limits.rules].each(&method(:load))", "Kernel.instance_method(:load).bind_call(self, \"config/limits.rules\")",
    "method(\"lo\#{\"ad\"}\").call(\"public/limits.rules\")", "alias run load", "loader = Kernel\nloader.load(\"public/limits.rules\")", "Loader = Kernel\nLoader.load(\"public/limits.rules\")",
    "Object.const_get(\"Kernel\").load(\"public/limits.rules\")", "class Box\n  def load(path) = super\nend\nBox.new.load(\"public/limits.rules\")", "class Box\n  def self.load(path) = super\nend\nBox.load(\"public/limits.rules\")",
    "[Kernel].each { |k| k.load(\"public/limits.rules\") }", "[Kernel, \"public/limits.rules\"].inject(:load)", "execute :docker, :load, \"image.tar\"", "import \"public/limits.rules\"", "Rake.load_rakefile(\"public/limits.rules\")",
    "def put(name) = Shop.send(name, 1)\nput(:other)", "def make(name) = Shop.class_eval(\"def \#{name} = 1\")\nmake(:other)", "names.each(&name.to_sym)", "names.each(&NAME)",
    "run = name.to_sym\nrows.inject(&run)", "delegate(*names, to: :shop)", "def_delegator :Shop, name, :put", "name.to_sym.to_proc.call(Shop, :LIMIT, 1.0)", "load \"\#{dir}/1.rb\"", "send(:load, \"tmp/override.rb\")", ":const_set.to_proc.call(Shop, :LIMIT, :late)", "run = :const_set\n[Shop, :LIMIT].inject(&run)",
    "Shop.enum_for(:const_set, :LIMIT, :late).size", "def self.const_set(name, value) = super", "def_delegator :Shop, :const_set", "delegate :const_set, to: :Shop", "Shop.define_method(:const_set) { }",
    "class Shop\n  def self.const_set(name, value) = 1\n  def self.method_added(name) = public_send(name, :LIMIT, :late)\nend", "\"ERB\".constantize.new(code)", "Struct.new(name)", "Struct.new(*[name, :a])", "k = Struct\nk.new(name, :a)", "build(Struct)",
    "send(:alias_method, :put, :const_set)", "options = { inline: code }\nrender(**options)", "def send(name, *rest) = super", "object_double(path).as_stubbed_const", "stub_const(path, :late)", "concerning(name) { }", "\"const_\#{kind}\".to_sym",
    "class Shop\n  def self.const_missing(name) = :early\nend", "class Module\n  def const_added(name) = super\nend", "class Module\n  define_method(name) { |*| 1 }\nend",
    "class Module\n  define_method(:const_missing) { |_| 1 }\nend", "class Module\n  alias_method :const_missing, :other\nend",
    "render(inline: code)", "load File.join(root, \"limits.conf\")", "Kernel.load(\"limits.conf\")", "class ??? broken",
    "def put(name) = Shop.send(name, :LIMIT, :late)\nput(:const_set)", "def put(name) = Shop.send(name, :LIMIT, :late)\nput(:other)\nput(given)",
    "def put(name) = Shop.send(name, :LIMIT, :late)\nput(:other)\nsend(:put, :const_set)", "def put(name) = Shop.send(name, :LIMIT, :late)\nput(\"other\".replace(\"const_set\"))",
    "def put(name)\n  name.replace(\"const_set\")\n  Shop.send(name, :LIMIT, :late)\nend\nput(\"other\")"
  ].freeze

  def test_a_write_of_another_type_takes_the_type_away
    assert_equal({ "Shop::LIMIT" => "::Integer" }, types(HELD))
    WRITES.each { |text| assert_nil types(HELD, text)["Shop::LIMIT"], text }
    HIDDEN.each { |text| assert_empty types(HELD, text), text }
  end

  # A string of code that a library runs, by whatever method takes it.
  STRINGS = [
    'def_delegator "Shop.const_set(:LIMIT, :late)", :to_s, :boom', 'def_single_delegator "Shop.const_set(:LIMIT, :late)", :to_s, :boom', 'delegate :to_s, to: "Shop.const_set(:LIMIT, :late)"',
    'delegate_missing_to "Shop.const_set(:LIMIT, :late)"', 'trap("USR1", "Shop.const_set(:LIMIT, :late)")', 'trace_var(:$x, "Shop.const_set(:LIMIT, :late)")',
    'system("bin/rails", "runner", "Shop.const_set(:LIMIT, :late)")', 'delegate :a, to: "Shop.constants.each { |c| Shop.public_send(Shop.public_methods.grep(/onst_s/).first, c, :late) }"',
    "delegate :a, to: \"\#{owner}.const_set(:LIMIT, :late)\"", "delegate :a, to: \"Shop.send(name, \#{given})\"", 'delegate :a, to: "eval(code)"', 'KEPT = "Shop.method(name).call(:A, 1)"'
  ].freeze
  # The parts of a string that name the constant and nothing that writes one.
  NAMING = ['delegate :a, to: "Shop::LIMIT = :late"', 'delegate :a, to: "class Shop::LIMIT; end"', "delegate :a, to: \"\#{owner}::LIMIT = :late\"", 'delegate :a, to: "Shop.put(:LIMIT, 1)"'].freeze

  def test_a_string_counts_as_the_code_it_may_be
    STRINGS.each { |text| assert_empty types(HELD, text), text }
    NAMING.each { |text| assert_equal %w[Other::A], types(HELD, "class Other\n  A = 1\nend", text).keys, text }
    ['delegate :a, to: "self.class"', 'delegate :a, to: "@user.profile"', 'delegate :a, to: "Rails.application.config"', 'puts "Send it (or not) to #{name}"', 'raise "LIMIT is #{Shop::LIMIT}"']
      .each { |text| refute_empty types(HELD, text), text }
  end

  # A name that a call runs, handed to a method that defines or forwards.
  def test_a_forwarder_or_a_definer_of_a_computed_name_counts
    ["def_single_delegator :Shop, name, :put", "def_single_delegators :Shop, *names", "single_delegate names => :Shop, name => :Shop\nsingle_delegate(name)", "watched.add_observer(Shop, name)"].each { |text| assert_empty types(HELD, text), text }
    assert_equal %w[Shop::LIMIT], types(HELD, "watched.add_observer(self)\nwatched.add_observer(Shop, :update)").keys
    held = "class Shop\n  LIST = [1].freeze\n  SUM = 1 + 1\n  ONE = 1\nend"
    ["send(:using, Money::Exact)", "method(:using).call(Money::Exact)"].each { |text| assert_equal %w[Shop::ONE], types(held, text).keys, text }
    ["class Array\n  attr_accessor :freeze\nend", "class Array\n  delegate :freeze, to: :first\nend", "class Array\n  delegate \"freeze\", to: :first\nend"].each { |text| assert_equal %w[Shop::ONE Shop::SUM], types(held, text).keys.sort, text }
    ["class Integer\n  class_attribute :+\nend", "Integer.attr_accessor(\"+\")", "class Integer\n  delegate \"+\", to: :a\nend"].each { |text| assert_equal %w[Shop::LIST Shop::ONE], types(held, text).keys.sort, text }
    ["[1, 2].inject(:+)", "list.map(&:freeze)", "a.send(:+, 1)", "title.split(\"-\")", "view.link_to(\"+\", path)"].each { |text| assert_equal %w[Shop::LIST Shop::ONE Shop::SUM], types(held, text).keys.sort, text }
  end

  # Ruby reads a text in the encoding it names, and refuses bytes that are
  # none of it. The byte 0x5C ends a character of Shift_JIS.
  def test_a_text_that_is_not_read_exactly_takes_every_type
    hidden = "# encoding: Shift_JIS\nA = \"\x95\\\"; Shop::LIMIT = 'x'; C = \".size # \"\n"
    assert_empty types(HELD, hidden)
    assert_empty types(HELD, "A = \"\xFF\"\n")
    assert_empty types(HELD, others: [hidden])
    assert_empty types(HELD, unread: ["<%# coding: Shift_JIS %>\n<%= a %>"])
    ["# encoding: utf-8\nA = 1", "# encoding: us-ascii\nA = 1", "# encoding: ascii-8bit\nA = 1", "# \xFF\nA = 1"].each { |text| assert_equal %w[Shop::LIMIT], types(HELD, text).keys, text }
    assert_equal %w[Shop::LIMIT], types(HELD, unread: ["<%# coding: UTF-8 %>\n<%= a %>", "<p>\xFF</p>"]).keys
  end

  def test_what_writes_no_other_type_keeps_it
    ["class Late < Shop\n  LIMIT = 3\nend", 'stub_const("Shop::LIMIT", 1)', "Shop.const_set(:OTHER, build)", "Shop.send(:limit)", "Shop.send(name)", "Shop.const_get(name)", "render inline: true", "CODES = %w[const_get]", "Page.load(where(\"a > ?\"), :last)", "YAML.load(text)", "Point = Struct.new(:x, :y)", "value.is_a?(Struct)", "case value\nwhen Struct then 1\nend", "class Point < Struct.new(:x)\nend", "orders.load.any?", "Order.import(rows)", "import \"\#{__dir__}/0.rb\"", "class Box\n  def self.load(path) = super\nend",
     "names.map(&:to_s)", "values.inject(:+)", "Shop.class_eval(\"def a = 1\")", "Shop.class_eval { attr_reader name }",
     "def each(&block) = names.each(&block)", "DONE = proc { 1 }\nnames.each(&DONE)", "names.each(&method(:puts))", "delegate :name, to: :shop"]
      .each { |text| assert_equal "::Integer", types(HELD, text)["Shop::LIMIT"], text }
  end

  # The text that loads is lib/1.rb, and lib/0.rb holds the constant.
  LOADS = [
    "load Rails.root.join(\"lib\", \"0.rb\")", "load Rails.root.join(\"lib/0.rb\").to_s", "load ::Rails.root.join(\"config\", \"../lib/0.rb\")", "load \"\#{Rails.root}/lib/0.rb\"",
    "load \"\#{__dir__}/0.rb\"", "load File.join(__dir__, \"0.rb\")", "load File.join(Rails.root, \"lib\", \"0.rb\")", "load File.expand_path(\"0.rb\", __dir__)",
    "load File.expand_path(\"../lib/0.rb\", __dir__)", "load File.expand_path(\"../0.rb\", __FILE__)", "load File.join(File.dirname(__FILE__), \"0.rb\")", "load File.expand_path(\"lib/0.rb\", File.dirname(__dir__))",
    "file = Rails.root.join(\"lib\", \"0.rb\")\nload file", "folder = \"\#{Rails.root}/lib\"\nputs folder\nload \"\#{folder}/0.rb\"", "Kernel.load(\"\#{__dir__}/0.rb\")", "send(:load, \"\#{__dir__}/0.rb\")",
    "file = File.expand_path(\"0.rb\", __dir__)\ndef read(path) = path\ndef self.load(path) = super\nload file if File.read(file, 300)", "load Gem.bin_path(\"rake\", \"rake\")", "Dir.glob(\"\#{Rails.root}/lib/**/*_override.rb\").sort.each { load _1 }", "Dir[Rails.root.join(\"lib/*.rb\")].each { |path| load path }",
    "Dir.glob(\"\#{__dir__}/*.rb\").each { load it }", "folder = \"\#{Rails.root}/lib\"\nDir.glob(\"\#{folder}/*.rb\").each { load _1 }"
  ].freeze

  # Each may run a file that is none of the texts.
  UNKNOWN_LOADS = [
    "load \"lib/0.rb\"", "load \"0.rb\"", "load \"./lib/0.rb\"", "load \"/lib/0.rb\"", "load \"~/lib/0.rb\"", "load Rails.root.join(\"0.rb\")", "load Rails.root.join(\"config\", \"lib/0.rb\")", "load Rails.root.join(\"..\", \"lib/0.rb\")",
    "load \"\#{Rails.root}/../lib/0.rb\"", "load \"\#{Rails.root}lib/0.rb\"", "load \"\#{__dir__}/../../lib/0.rb\"", "load File.expand_path(\"../../lib/0.rb\", __dir__)", "load File.expand_path(\"lib/0.rb\")", "load File.expand_path(\"0.rb\", base)",
    "load Rails.root.join(\"/lib/0.rb\")", "load Rails.root.join(folder, \"lib/0.rb\")", "load Engine.root.join(\"lib/0.rb\")", "load root.join(\"lib/0.rb\")", "load \"\#{folder}/0.rb\"", "Dir.chdir(\"/\")\nload File.expand_path(\"../0.rb\", __FILE__)",
    "Rails.application.config.root = \"/other\"\nload Rails.root.join(\"lib/0.rb\")", "class File\nend\nload File.join(__dir__, \"0.rb\")", "eval(\"load File.join(__dir__, '0.rb')\")",
    "file = \"\#{__dir__}/0.rb\"\nfile << \"x\"\nload file", "file = \"\#{__dir__}/0.rb\"\nfiles << file\nload file", "file = \"\#{__dir__}/0.rb\"\n[file].each { _1 << \"x\" }\nload file", "def turn(path) = path << \"x\"\nfile = \"\#{__dir__}/0.rb\"\nturn(file)\nload file",
    "file = \"\#{__dir__}/0.rb\"\neval(\"file = '/x.rb'\")\nload file", "file = \"\#{__dir__}/0.rb\"\nbinding.local_variable_set(:file, \"/x.rb\")\nload file", "load \"\#{__dir__}/\\xFF.rb\"",
    "file = \"\#{file}/0.rb\"\nload file", "Dir.glob(\"\#{__dir__}/\\xFF/*.rb\").each { load _1 }",
    "Dir.glob(\"lib/*.rb\").each { load _1 }", "Dir.glob(\"\#{Rails.root}/*.rb\").each { load _1 }", "Dir.glob(\"\#{Rails.root}/**/*.rb\").each { load _1 }", "Dir.glob(\"\#{Rails.root}/../shared/*.rb\").each { load _1 }", "Dir.glob(\"/opt/shared/*.rb\").each { load _1 }",
    "Dir.glob(\"\#{Rails.root}/lib/{a,../../b}/*.rb\").each { load _1 }", "Dir.glob(\"\#{Rails.root}/vendor/**/*.rb\").each { load _1 }", "Dir.glob(\"\#{Rails.root}/vendor/bundle/*.rb\").each { load _1 }", "Dir.glob(\"\#{Rails.root}/vendor/bundle/a/*.rb\").each { load _1 }",
    "Dir.glob(\"\#{__dir__}/*\").each { load _1 }", "Dir.glob(\"\#{__dir__}/*.{rb,txt}\").each { load _1 }", "Dir.glob(\"\#{__dir__}/*.rb\", \"/x/*.rb\").each { load _1 }", "Dir.glob(\"\#{folder}/*.rb\").each { load _1 }",
    "Dir.glob(\"\#{__dir__}/*.rb\").each { |path| load other }", "Dir.glob(\"\#{__dir__}/*.rb\").each { |path| path = other\nload path }"
  ].freeze

  def test_a_load_counts_by_the_very_file_it_names
    held = { skipped: %w[vendor/bundle] }
    LOADS.each { |text| assert_equal({ "Shop::LIMIT" => "::Integer" }, types(HELD, text, **held), text) }
    UNKNOWN_LOADS.each { |text| assert_empty types(HELD, text, **held), text }
  end

  def test_a_load_from_the_text_s_own_path_does_not_count_where_a_link_leads_to_it
    kept, hidden = LOADS.partition { |text| !text.match?(/__FILE__|\bDir\b/) }
    kept.each { |text| refute_empty types(HELD, text, linked: true), text }
    hidden.each { |text| assert_empty types(HELD, text, linked: true), text }
  end

  def test_a_template_that_may_write_takes_every_type_away
    assert_equal({ "Shop::LIMIT" => "::Integer" }, types(HELD, unread: ["<%= Shop::LIMIT %>"]))
    ["<% Shop.const_set(name, 1) %>", "<%= shop.send(name, :LIMIT, 1) %>", "<%= Shop.public_send name, :LIMIT, 1 %>", "<%= Shop.method(name).call(:LIMIT, 1) %>", "<%= Shop.send(*args) %>", "<% load \"config/limits.rules\" %>", "- load path", "<% method(:load).call(\"public/limits.rules\") %>", "<%= render(inline: code) %>"].each { assert_empty types(HELD, unread: [_1]), _1 }
    ["<%= shop.send(:total) %>", "<%= shop.public_send(\"#{name}?\") %>", "<% if request.method == 'GET' %>", "Click to send it.", "<p>load more</p>", "<%= link_to \"load more\", path %>", "<%= tag.div data: { on: \"turbo:load\" } %>"].each { refute_empty types(HELD, unread: [_1]), _1 }
  end

  def test_a_file_no_list_names_counts_by_what_it_assigns
    refute_empty types(HELD, others: ["limit = Shop::LIMIT", "OTHER = 1", "LIMIT == 1", "LIMIT = 1", "- LIMIT", "a: LIMIT\nb: 1", "{ \"limit\": 1 }", "%PDF-1.4 \xFF\n1 0 obj"])
    ["LIMIT = 'x'", "Shop::LIMIT ||= 1", "LIMIT = x y z:\n- 1", "name: \"LIMIT\"", "{ \"name\": \"LIMIT\" }", "[\"Shop::LIMIT\"]", "class LIMIT < :\n"].each { |text| assert_empty types(HELD, others: [text]), text }
  end

  # A file of any name runs as Ruby where a load, or a library that reads
  # its own kind of file, names it. The rest may hold code of an engine.
  def test_a_file_of_any_name_counts_as_the_code_it_may_be
    ["Shop.constants.each { |c| Shop.const_set(c, :late) }", "Shop.public_send(name, :A, 1)", "load path", "- a:\n- Shop.const_set(c, :late)", "{ \"run\": \"Shop.const_set(c, 1)\" }"].each { |text| assert_empty types(HELD, others: [text]), text }
    ["- a:\n- Shop.send(:limit)", "inline: {\n", "{ \"load\": \"a b\", \"inline\": true }"].each { |text| refute_empty types(HELD, others: [text]), text }
  end

  def test_a_string_that_is_no_text_stops_nothing
    assert_equal({ "Shop::LIMIT" => "::Integer" }, types(HELD, "BYTES = \"\\xFF\""))
  end

  def test_a_method_of_the_value_takes_the_type_away
    ["def (Shop::LIST).first = :own", "class << Shop::LIST\nend", "Shop::LIST.extend(Own)", "Shop::LIST.define_singleton_method(:first) { :own }"].each do |text|
      assert_empty types("class Shop\n  LIST = [1]\nend", text), text
    end
  end

  def test_another_freeze_or_arithmetic_takes_the_types_that_stand_on_it
    held = "class Shop\n  LIST = [1].freeze\n  SUM = 1 + 1\n  ONE = 1\nend"
    assert_equal %w[Shop::LIST Shop::ONE Shop::SUM], types(held).keys.sort
    ["module Own\n  refine(Array) { def freeze = 7 }\nend", "class Array\n  alias_method :freeze, :first\nend"].each { |text| assert_equal %w[Shop::ONE Shop::SUM], types(held, text).keys.sort, text }
    assert_equal %w[Shop::LIST Shop::ONE], types(held, "class Money\n  def +(other) = other\nend").keys.sort
    assert_equal %w[Shop::ONE], types(held, "using Money::Exact").keys
  end

  # Programs built from statements that write, remove, and read constants of
  # two names on three owners, then run: every read, whenever it runs,
  # gives a value of the type.
  OWNERS = %w[Base Kid Outer].freeze
  SAMPLES = ["1", "2", ":a", '"s"', "[1].freeze", '["x"].freeze', "[]", "nil", "3 * 4", "{ a: 1 }.freeze", '["y", nil]', '{ a: "z" }'].freeze

  def holds?(type, value)
    case type
    when "untyped" then true
    when "nil" then value.nil?
    when "bool" then [true, false].include?(value)
    when /\A::Array\[(.*)\]\z/ then value.is_a?(Array) && value.all? { holds?($1, _1) }
    when /\A::Hash\[untyped, (.*)\]\z/ then value.is_a?(Hash) && value.values.all? { holds?($1, _1) }
    when /\A\((.*)\)\z/ then $1.split(" | ").any? { holds?(_1, value) }
    when /\A(.*)\?\z/ then value.nil? || holds?($1, value)
    else value.is_a?(Object.const_get(type))
    end
  end

  def test_every_read_gives_the_type
    typed = 0
    Hegel.test(test_cases: 200) do |tc|
      statements = Array.new(tc.draw(integers(min_value: 1, max_value: 6))) do
        owner = tc.draw(sampled_from(OWNERS))
        name = tc.draw(sampled_from(%w[ONE TWO]))
        value = tc.draw(sampled_from(SAMPLES))
        kind = tc.draw(sampled_from(%i[body body body set path send remove change hand]))
        case kind
        when :body then "class #{owner}\n  #{name} = #{value}\nend"
        when :set then "#{owner}.const_set(:#{name}, #{value})"
        when :path then "#{owner}::#{name} = #{value}"
        when :change then "(#{owner}::#{name}.is_a?(Hash) ? #{owner}::#{name}.store(:late, :late) : #{owner}::#{name}.push(:late)) rescue nil"
        when :hand then "[#{owner}.const_get(:#{name})].each { |held| held.is_a?(Hash) ? held.store(:late, :late) : held.push(:late) } rescue nil"
        when :send then "#{owner}.send(:const_set, :#{name}, #{value})"
        else "#{owner}.send(:remove_const, :#{name}) if #{owner}.const_defined?(:#{name}, false)"
        end
      end
      written = types(statements.join("\n"))
      typed += written.size
      reads = statements.flat_map { |statement| [statement, "READS << [ONE_READ.call, TWO_READ.call]"] }.join("\n")
      room = Module.new
      seen = without_warnings do
        room.module_eval(<<~RUBY)
          READS = []
          class Base; end
          class Kid < Base; end
          class Outer; end
          read = ->(name) { [Base, Kid, Outer].to_h { |owner| [owner.name.split("::").last, owner.const_defined?(name) ? [owner.const_get(name)] : []] } }
          ONE_READ = -> { read.(:ONE) }
          TWO_READ = -> { read.(:TWO) }
          #{reads}
          READS
        RUBY
      end
      written.each do |path, type|
        owner, name = path.split("::")
        seen.each { |pair| pair[name == "ONE" ? 0 : 1].fetch(owner).each { |value| assert holds?(type, value), "#{path}: #{type} holds #{value.inspect}\n#{statements.join("\n")}" } }
      end
    end
    assert_operator typed, :>, 0
  end

  def without_warnings
    before, $VERBOSE = $VERBOSE, nil
    yield
  ensure
    $VERBOSE = before
  end
end
