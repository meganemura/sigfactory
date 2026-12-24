# frozen_string_literal: true

require "test_helper"
require "sigfactory/needs"

# What a body surely asks of a parameter: the methods that each run which
# ends without an exception has called on the value it was given, and which
# of them come before anything else may run. Where a table names a form,
# Ruby's own answer decides the row: the test runs the body too.
class NeedsTest < Minitest::Test
  Needs = Sigfactory::Needs

  # Answers every call, and keeps the names it was asked for.
  class Recorder < BasicObject
    def initialize(names) = @names = names

    def method_missing(name, *)
      @names << name.to_s
      ::Kernel.raise ::NoMethodError, "asked for #{name}"
    end

    def respond_to_missing?(*) = false
    def class = ::Object
    def ==(_other) = false
    def ! = false
  end

  # The needs of the parameter x of a def m with this body. once names the
  # calls that run their block one time before they return.
  def needs(body, head: "x, other = nil", reading: :value, place: 0, targets: nil, once: [])
    text = "class Q\n  def m(#{head})\n#{body.gsub(/^/, "    ")}\n  end\nend\n"
    assert Prism.parse(text).success?, text
    Needs.new({ "q.rb" => text }, targets || ->(_, _) { [] }, once: ->(_, call) { once.include?(call.name) }).of("::Q#m", place)&.fetch(reading)
  end

  # A `raise`, a `nil?` or a `!` that the app answers itself may do
  # anything: a run then goes on, or leaves, where Ruby's own would not.
  def test_a_name_that_the_app_may_answer_says_nothing_of_the_way
    { raise: "if other then raise else x.title end", nil?: "return 1 if x.nil?\nx.title", "!": "return 1 if !x\nx.title" }.each do |name, body|
      text = "class Q\n  def m(x, other)\n#{body}\n  end\nend\n"
      asked = ->(replaced) { Needs.new({ "q.rb" => text }, ->(_, _) { [] }, replaced: ->(each) { replaced.include?(each) }).of("::Q#m", 0).fetch(:value).keys }
      assert_includes asked.([]), "title", body
      refute_includes asked.([name]), "title", body
    end
  end

  # A missing method raises a NoMethodError, which a rescue of another class
  # lets through. So where the body opens with a call on the value, the clause
  # runs only after the value had the method.
  def test_a_rescue_that_takes_no_missing_method
    apart = %w[JSON::ParserError Late].to_set
    asked = lambda do |body|
      text = "class Q\n  def m(x, other)\n#{body}\n  end\nend\n"
      assert Prism.parse(text).success?, text
      Needs.new({ "q.rb" => text }, ->(_, _) { [] }, apart: ->(name) { apart.include?(name) }).of("::Q#m", 0).fetch(:value).keys
    end
    {
      "x.title\nx.pages\nrescue JSON::ParserError\nnil" => ["title"],
      "x.title\nrescue ::JSON::ParserError, Late => e\nnil" => ["title"],
      "if at = x.index(1)\n  other\nend\nrescue Late\nnil" => ["index"],
      "at = x.first.second\nrescue Late\nnil" => ["first"],
      "begin\n  x.title\nrescue Late\n  1\nend\nx.pages" => ["title", "pages"],
      # One clause of several takes it, or the class is not known.
      "x.title\nrescue Late\nnil\nrescue NoMethodError\n1" => [],
      "x.title\nrescue Late, StandardError\nnil" => [],
      "x.title\nrescue\nnil" => [],
      "x.title\nrescue *other\nnil" => [],
      "x.title\nrescue Later\nnil" => [],
      # What gets the value may raise anything for it.
      "Order.create!(customer: x)\nrescue Late\nnil" => [],
      "x.title(x)\nrescue Late\nnil" => [],
      # The exception may come from what runs ahead of the call.
      "other.go\nx.title\nrescue Late\nnil" => [],
      "x.title(other.go)\nrescue Late\nnil" => [],
      "x.title { other.go }\nrescue Late\nnil" => [],
      "other ? x.title : 1\nrescue Late\nnil" => [],
      "x&.title\nrescue Late\nnil" => [],
      "x = other.go\nx.title\nrescue Late\nnil" => []
    }.each { |body, names| assert_equal names, asked.(body), body }
  end

  # nil&.! gives nil, which is as false as nil is, and false&.! gives true.
  def test_a_safe_navigation_of_a_negation_leaves_nil_as_it_is
    asked = ->(body) { %i[value null falsy].to_h { [_1, needs(body, reading: _1).keys - ["!"]] } }

    assert_equal({ value: ["title"], null: ["title"], falsy: [] }, asked.("return 1 if x&.!\nx.title"))
    assert_equal({ value: [], null: [], falsy: ["title"] }, asked.("return 1 unless x&.!\nx.title"))
    assert_equal({ value: ["title"], null: [], falsy: ["title"] }, asked.("return 1 unless x&.! || x\nx.title"))
    assert_equal({ value: [], null: [], falsy: [] }, asked.("return 1 unless nil&.!\nx.title"))
    assert_equal({ value: ["title"], null: [], falsy: [] }, asked.("return 1 if !x\nx.title"))
    assert_equal [nil, true, false], [nil, false, true].map { _1&.! }
  end

  # "title" is asked on every way, and first where nothing else ran ahead.
  def test_a_call_that_every_run_makes_is_asked_first
    ["x.title", "x.title.to_s", "\"a \#{x.title}\"", "y = x\ny.title", "return x.title", "[x.title]", "if x.title then 1 end", "x.title && other",
     "begin\n  x.title\nensure\n  1\nend", "x&.title", "case x.title when 1 then 2 end", "while x.title\n  break\nend",
     "if other then x.title else x.title.size end", "other ? x.title : x.title", "if x then x.title else 1 end"].each do |body|
      assert_equal({ "title" => true }, needs(body), body)
    end
  end

  def test_a_call_after_something_else_is_asked_and_not_first
    ["other.call\nx.title", "@log\nother.call; x.title", "[other.size, x.title]", "raise ArgumentError if other\nx.title", "defined?(other.level)\nx.title", "case other when 1 then x.title else x.title end", "\"\#@log\"\nx.title"].each do |body|
      assert_equal({ "title" => false }, needs(body), body)
    end
  end

  # Each of these bodies ends well for a value that has no title.
  def test_a_call_that_some_run_leaves_out_is_not_asked
    ["x.title if other", "other && x.title", "other&.push(x.title)", "@old = true\n@old ||= x.title", "@old = nil\n@old &&= x.title", "$needs_old ||= 1\n$needs_old ||= x.title",
     "@@old = 1\n@@old ||= x.title", "[].each { x.title }", "-> { x.title }", "begin\n  x.title\nrescue NoMethodError\n  1\nend", "x.title rescue 1", "return 1 unless other\nx.title",
     "[1].each { break }\nother ? x.title : 1", "case other when nil then 1 else x.title end", "until true\n  x.title\nend", "begin\n  x.title\nensure\n  return 1\nend",
     "def self.late = x.title\n1", "defined?(x.title)"].each do |body|
      assert_empty needs(body), body
      ran = Object.new.tap { _1.instance_eval("def m(x, other = nil)\n#{body.gsub("@@old", "$needs_shared")}\nend", __FILE__, __LINE__) }
      ran.m(Recorder.new([]))
    end
  end

  def test_nil_and_false_take_their_own_ways
    body = "return 1 if x.nil?\nx.title"
    assert_equal %w[nil? title], needs(body).keys.sort
    assert_equal ["nil?"], needs(body, reading: :null).keys
    assert_equal({ "title" => true }, needs("x && x.title"))
    assert_empty needs("x && x.title", reading: :null)
    assert_empty needs("x && x.title", reading: :falsy)
    assert_empty needs("x&.title", reading: :null)
    assert_equal({ "title" => true }, needs("x&.title", reading: :falsy))
  end

  # `x || other` is x where x is neither nil nor false, and `x && other` is
  # x where it is one of them. Every other value there is not the caller's.
  def test_a_value_that_stands_in_for_nil_is_asked_nothing_of_the_parameter
    asked = ->(body) { %i[value null falsy].select { |reading| needs(body, reading:).key?("title") } }

    assert_equal %i[value], asked.("(x || other).title")
    assert_equal %i[value], asked.("y = x || other\ny.title")
    assert_equal %i[value], asked.("(x || other || 1).title")
    assert_equal %i[null falsy], asked.("(x && other).title")
    assert_empty asked.("(other || x).title")
    assert_empty asked.("(other && x).title")
    assert_empty asked.("(x || (y = x)).name")

    targets = ->(_, call) { call.name == :keep ? ["::Q#keep"] : [] }
    text = "class Q\n  def m(x) = keep(x || 1, a: x || 2)\n  def keep(one, a:) = [one.title, a.size]\nend\n"
    found = Needs.new({ "q.rb" => text }, targets).of("::Q#m", 0)
    assert_equal({ value: %w[size title], null: [], falsy: [] }, found.transform_values { _1.keys.sort })
  end

  # A write may put another value in the name, and code that runs later may
  # write it at any time.
  def test_a_name_that_may_hold_another_value_is_not_the_parameter
    ["x = 7\nx.title", "x ||= other\nx.title if other", "other.each { x = _1 }\nx.title", "change = -> { x = 7 }\nchange.call\nx.title", "x, y = other\nx.title"].each do |body|
      assert_empty needs(body), body
    end
  end

  # A node that Needs does not know may skip its parts and run anything.
  def test_a_node_that_may_not_run_its_parts_asks_nothing
    ["/\#{x.title}/o", "1 if (other)..(x.title)", "END { x.title }", "begin\n  break if other\nend while x.title"].each { assert_empty needs(_1), _1 }
  end

  CHAIN = <<~RUBY
    class Q
      def m(x) = one(x)
      def one(x) = two(1, name: x)
      def two(a, name:) = name.title
      def spread(x, rest) = two(1, name: x, **rest)
      def twice(x) = two(1, name: x, name: 7)
      def again(x) = two(x = 7, name: x)
      def blocked(x) = late(x) { return 1 }
      def late(x)
        yield
        x.title
      end
      def soon(x) = early(x) { return 1 }
      def early(x)
        x.title
        yield
      end
      def middle(x) = shifted(x)
      def shifted(x = 1, y)
        x.title
      end
    end
  RUBY

  # `each_part(x) { break }` ends the method where it runs the block.
  def test_the_block_of_the_caller_may_end_the_run
    ["yield\nx.name", "block.call\nx.name", "rows.each(&block)\nx.name", "return x.name unless block\nyield\nx.name", "super\nx.name", "super(1)\nx.name", "run(&block)\nx.name"].each { |body| assert_empty needs(body, head: "x, &block"), body }
    assert_empty needs("rows.each(&)\nx.name", head: "x, &")
    assert_empty needs("run(...)\nx.name", head: "x, ...")
    { "x.name\nyield" => %w[name], "yield(x.name)\nx.title" => %w[name], "rows.each { |row| row.go }\nx.name" => %w[name] }.each { |body, names| assert_equal names, needs(body, head: "x, &block").keys, body }
  end

  def test_a_need_goes_from_a_method_to_the_methods_that_hand_the_value_on
    needs = Needs.new({ "q.rb" => CHAIN }, ->(_, call) { call.receiver ? [] : ["::Q##{call.name}"] })
    asked = %w[m one spread twice again blocked soon middle].to_h { [_1, needs.of("::Q##{_1}", 0).fetch(:value)] }
    title = { "title" => true }
    assert_equal({ "m" => title, "one" => title, "spread" => {}, "twice" => {}, "again" => {}, "blocked" => {}, "soon" => title, "middle" => {} }, asked)
  end

  # The depth of a chain and the order of its defs do not decide it.
  def test_a_chain_of_any_depth_is_followed
    defs = (0...30).map { "def m#{_1}(x) = m#{_1 + 1}(x)" } + ["def m30(x) = x.title"]
    [defs, defs.reverse].each do |order|
      needs = Needs.new({ "q.rb" => "class Q\n#{order.join("\n")}\nend\n" }, ->(_, call) { ["::Q##{call.name}"] })
      assert_equal({ "title" => true }, needs.of("::Q#m0", 0).fetch(:value))
    end
  end

  # A run that raises by itself ends ahead of what another way asks.
  def test_a_way_that_raises_takes_the_first_place_from_the_others
    assert_equal({ "size" => true, "title" => false }, needs("return x&.title if x.size\nraise \"no\"", reading: :value).sort.to_h)
    assert_equal({ "title" => true }, needs("raise \"no\" if x.title\n1"))
    assert_equal({ "title" => true }, needs("return x.title if x.title\nraise \"no\""))
  end

  # A throw in an ensure takes the place of the exception, and a call there
  # may hold one.
  def test_an_ensure_that_may_leave_takes_the_first_place
    ["finish", "log.close", "yield"].each { assert_equal({ "title" => false }, needs("x.title\nensure\n  #{_1}"), _1) }
    ["throw :done", "Kernel.throw :done, 1", "return 1"].each { assert_empty needs("x.title\nensure\n  #{_1}"), _1 }
    ["throw :done unless other\nx.title", "Kernel.throw :done unless other\nx.title", "-> { throw :done }.call\nx.title"].each { assert_empty needs(_1), _1 }
  end

  # The block runs as the statements around it do, and what leaves it goes on
  # after the call.
  def test_a_block_that_runs_once_is_read
    { "other.tap { x.title }" => { "title" => false }, "x.tap { x.title }" => { "tap" => true, "title" => true }, "other.tap { |x| x.title }" => {}, "other.tap { next if other; x.title }" => {},
      "other.tap { x = 7 }\nx.title" => {}, "other.tap { break x.title }" => { "title" => false }, "other.tap { raise ActiveRecord::Rollback if other; x.title }" => {},
      "other.tap { raise ArgumentError if other; x.title }" => { "title" => false }, "other.tap { return 1 }\nx.title" => {}, "other.tap { [1].each { raise ActiveRecord::Rollback }; x.title }" => {},
      "other.tap { next }\nx.title" => { "title" => false }, "other&.tap { x.title }" => {} }.each do |body, asked|
      assert_equal asked, needs(body, once: %i[tap]), body
    end
    assert_empty needs("other.tap { x.title }")
  end

  # Ruby reads the arguments from the left, and the one of the block last.
  def test_an_argument_that_is_written_over_is_not_handed_on
    text = "class Q\n  def take(x, y = 1, k: 1) = x.title\n  def m(x, other = nil)\n    BODY\n  end\nend\n"
    { "take(x)" => { "title" => true }, "take(other, &(other = x))" => {}, "take(x, &(x = nil))" => {}, "take(x, (x = 1))" => {}, "take(x, &other)" => { "title" => false }, "take(x, &:size)" => { "title" => true } }.each do |body, asked|
      needs = Needs.new({ "q.rb" => text.sub("BODY", body) }, ->(_, call) { ["::Q##{call.name}"] })
      assert_equal asked, needs.of("::Q#m", 0).fetch(:value), body
    end
  end

  # Another parameter that is true or not says which way the body goes, as
  # long as its name holds nothing else.
  def test_a_flag_that_is_known_says_which_way_the_body_goes
    { "x.title if other" => [%w[title], []], "return if !other\nx.title" => [%w[title], []], "other ? x.title : x.size" => [%w[title], %w[size]],
      "x.size\nx.title unless other" => [%w[size], %w[size title]], "x.title if other && x.size" => [%w[size], []], "x.title if other || x.size" => [%w[title], %w[size]],
      "x.title if other.nil?" => [[], []], "x.title if other == 1" => [[], []], "case other when true then x.title end" => [[], []] }.each do |body, (on, off)|
      text = "class Q\n  def m(x, other)\n#{body}\n  end\nend\n"
      needs = Needs.new({ "q.rb" => text }, ->(_, _) { [] })
      assert_equal [on, off], [true, false].map { |truth| needs.given("::Q#m", 0, 1, truth).fetch(:value).keys.sort }, body
    end
    ["other = 1\nx.title if other", "[1].each { |other| x.title if other }\nx.title if other", "/(?<other>a)/ =~ @a\nx.title if other", "@a => { other: }\nx.title if other"].each do |body|
      assert_nil Needs.new({ "q.rb" => "class Q\n  def m(x, other)\n#{body}\n  end\nend\n" }, ->(_, _) { [] }).given("::Q#m", 0, 1, true), body
    end
  end

  def test_the_argument_that_a_place_gets
    call = ->(text) { Prism.parse(text).value.statements.body.fetch(0) }
    { ["m(1, 2)", 1] => "2", ["m(1, k: 3)", "k"] => "3", ["m(1, k: 3)", 1] => nil, ["m(*a, 2)", 1] => nil, ["m(1)", 1] => nil, ["m(1, **a)", "k"] => nil, ["m(k: 1, **a)", "k"] => nil, ["m(\"k\" => 1)", "k"] => nil, ["m", 0] => nil }.each do |(text, place), value|
      assert_equal [value], [Needs.argument(call.(text), place)&.slice], text
    end
  end

  def test_a_method_reached_by_two_defs_asks_what_both_ask
    text = "class Q\n  def m(x) = pick(x)\nend\nclass A\n  def pick(x)\n    x.title\n    x.size\n  end\nend\nclass B\n  def pick(x) = x.size\nend\n"
    needs = Needs.new({ "q.rb" => text }, ->(_, _) { ["::A#pick", "::B#pick"] })
    assert_equal ["size"], needs.of("::Q#m", 0).fetch(:value).keys
  end

  # The type of a place says what a list holds only where the list is as the
  # caller gave it, on every way there.
  def test_whether_something_runs_ahead_of_a_place_with_a_type
    reached = ->(_, call) { { where: ["::R.where"], named: ["::Q#named"] }.fetch(call.name, []) }
    wants = ->(_, call, _) { call.name == :where ? [["::Array[::String]", false]] : [] }
    first = lambda do |body, head|
      text = "class Q\n  def named(names) = where(names)\n  def m(#{head})\n#{body}\n  end\nend\n"
      Needs.new({ "q.rb" => text }, reached, wants:).of("::Q#m", 0).fetch(:value)["=::Array[::String]"]
    end
    ["where(x)", "R.where(x)", "@rows.where(x)", "where(x, 1)", "named(x)", "@seen = 1\nwhere(x)"].each { |body| assert_equal true, first.call(body, "x"), body }
    ["go\nwhere(x)", "tidy!(x)\nwhere(x)", "rows.where(x)", "where(go, x)", "where(x, go)", "where(x, k: go)", "go\nnamed(x)", "named(x.itself && x)\nwhere(x)", "[go, where(x)]"].each { |body| assert_equal false, first.call(body, "x"), body }
    assert_nil first.call("yield\nwhere(x)", "x"), "a break in the block ends the run"
    assert_equal false, first.call("where(x)", "x, log = tidy!(x)")
    # A block may leave the call before the place takes anything.
    assert_nil first.call("where(x) { go }", "x")
  end

  def test_a_parameter_that_gathers_or_is_taken_apart_has_no_place
    text = "class Q\n  def m((a, b), c = 1, *d, e:, f: 2, **g, &h) = a.title\n  def n(a = 1, b) = a.title\nend\n"
    needs = Needs.new({ "q.rb" => text }, ->(_, _) { [] })
    assert_empty needs.of("::Q#m", 0).fetch(:value)
    assert_equal [1, "e", "f"], Needs.places(needs.methods.fetch("::Q#m").last.node).keys
    assert_empty Needs.places(needs.methods.fetch("::Q#n").last.node)
  end
end
