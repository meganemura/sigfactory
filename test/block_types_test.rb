# frozen_string_literal: true

require "test_helper"
require "sigfactory/block_types"
require "sigfactory/parameters"
require "json"
require "tmpdir"
require "fileutils"

# What a method hands its block, and which defs show all of it.
class BlockTypesTest < Minitest::Test
  B = Sigfactory::BlockTypes

  def found(body, parameters = "") = B.read("class Cart\n  def each#{parameters}\n#{body}\n  end\nend\n").first

  def forwarded(body)
    text = "def wrap; #{body}; end"
    rule = B.read(text).first.first
    B.forwarded(text, rule)&.name if rule
  end

  def test_forwarding_the_only_value_of_a_block
    assert_equal :open, forwarded("Store.open { yield it }")
    assert_equal :open, forwarded("temp { |path| ::Shop::Store.open(path) { yield it } }")
    ["Store.open { yield other }", "Store.open { yield it.name }", "Store.open { yield it, it }",
     "Store.open { yield it }; yield 1", "Store.open { yield it }; super",
     "Store.open { setup; yield it }", "Store.open { |item| yield item }",
     "store.open { yield it }", "make::Store.open { yield it }", "Store&.open { yield it }",
     "Store.open { each { yield it } }", "Store.open { yield it }; send(:other)"].each do |body|
      assert_nil forwarded(body), body
    end
  end

  def test_forwarding_needs_one_resolved_call
    text = "def wrap; Store.open { yield it }; end"
    site = B.forwarded(text, B.read(text).first.fetch(0))
    call = Sigfactory::Parameters::Call.new(path: "test/sample.rb", line: 1, name: "open", kind: "typed",
      receiver: "const", receiver_type: "singleton(::Store)", reached: ["::Store.open"], arguments: [],
      keywords: {}, spread: nil)
    target = ->(*calls) { B.forwarded_target(site, "test/sample.rb", calls) }
    assert_equal "::Store.open", target.call(call)
    assert_nil target.call
    assert_nil target.call(call, call)
    assert_nil target.call(call.with(kind: "error"))
    assert_nil target.call(call.with(receiver_type: "singleton(::Other::Store)"))
    assert_nil target.call(call.with(reached: ["::Store.open", "::Other.open"]))
    assert_nil target.call(call.with(reached: ["::Base.open"]))
    assert_nil target.call(call.with(path: "test/elsewhere.rb"))
    assert_nil target.call(call.with(line: 2))

    direct = lambda do |body, *entries|
      B.wrapped_call?(body, ["::Store.open"], 1, body.index("missing"), source: ["test/sample.rb", entries])
    end
    valid = "Store.open { |item| item.missing }"
    assert direct.call(valid, call)
    refute direct.call("assert_raises(NoMethodError) { Store.open { |item| item.missing } }", call)
    refute direct.call(valid, call, call)
    refute direct.call(valid, call.with(kind: "error"))
    refute direct.call(valid, call.with(reached: ["::Other.open"]))
    refute direct.call("Other.open { |item| item.missing }", call)
    refute direct.call("Store.open { |item| other.missing }", call)
    refute direct.call("Store.open { |item| item = other; item.missing }", call)
  end

  def test_a_wrapper_passes_one_known_class
    source = Sigfactory::Results::Block.new(owner: "::Store", name: "open", singleton: true, types: ["::Shop::Box"])
    given = ->(*blocks) { B.forwarded_class("::Store.open", blocks) }
    assert_equal "::Shop::Box", given.call(source)
    assert_nil given.call
    assert_nil given.call(source, source)
    assert_nil given.call(source.with(singleton: false))
    assert_nil given.call(source.with(owner: "::Other"))
    [[], ["self"], ["untyped"], ["::Box | nil"], ["::Box", "::Box"]].each do |types|
      assert_nil given.call(source.with(types: types))
    end
  end

  def test_only_a_call_on_the_wrapped_parameter_explains_a_new_error
    match = lambda do |text, at|
      B.wrapped_call?(text, ["with_box"], 1, text.index(at))
    end
    assert match.call("with_box { |box| box.label }", "label")
    assert match.call("with_box { |box| assert_equal 1, box.size }", "box.size")
    assert match.call("with_box { |box| assert_raises(Shop::Invalid) { box.read(1) } }", "read")
    refute match.call("assert_raises(NoMethodError) { with_box { |box| box.label } }", "label")
    refute match.call("begin; with_box { |box| box.read }; rescue ArgumentError; end", "read")
    refute match.call("with_box { |box| box.read } rescue nil", "read")
    refute match.call("def test_read; with_box { |box| box.read }; rescue; end", "read")
    assert match.call("assert_raises(NoMethodError) { other }; with_box { |box| box.label }", "label")
    refute match.call("with_box { |box| assert_raises { box.read } }", "read")
    refute match.call("with_box { |box| assert_raise(::NoMethodError) { box.label } }", "label")
    refute match.call("with_box { |box| assert_raises(Error, ArgumentError) { box.read } }", "read")
    refute match.call("with_box { |box| assert_raises(expected) { box.read } }", "read")
    refute match.call("with_box { |box| box.read rescue nil }", "read")
    refute match.call("with_box { |box| begin; box.read; rescue ArgumentError; end }", "read")
    refute match.call("with_box { |box| other.label }", "label")
    refute match.call("with_box { |box| box.size; other.label }", "label")
    refute match.call("other { |box| box.label }", "label")
    refute match.call("with_box { |box| box = other; box.label }", "label")
    refute match.call("with_box { |box| binding.local_variable_set(:box, other); box.label }", "label")
    refute match.call("with_box { |box| eval('box = other'); box.label }", "label")
    refute match.call("with_box { |box| send(:eval, 'box = other'); box.label }", "label")
    refute match.call("with_box { |box| each { |box| box.label } }", "label")
    refute match.call("with_box { |box| box.label }; other.label", "other")
    refute match.call("with_box { |box, second| box.label }", "label")
  end

  def test_a_def_that_only_yields_plain_values
    { "yield" => [0], "yield 1" => [1], "yield self, 1" => [2], "yield 1\nyield 2" => [1, 1], "list.map { yield _1 }" => [1], "return enum_for(:each) unless block_given?\nyield 1" => [1], "-> { yield 1 }.call" => [1] }
      .each { |body, sizes| assert_equal [sizes], found(body).map { |each| each.yields.map(&:size) }, body }
    assert_equal 1, found("yield 1", "(&block)").size, "a block with a name that nothing reads"
  end

  def test_a_block_that_other_code_may_get
    [
      "yield\nyield 1", "yield(*list)", "yield 1, 2\nyield 1", "yield(a: 1)", "yield 1, **row", "yield 1\nsuper", "yield 1\nsuper()", "yield 1\nbinding", "yield 1\nProc.new", "yield 1\nproc", "yield 1\nsend(:each)",
      "yield 1\ninstance_eval(text)", "yield <<~A\n  a\nA", "1"
    ].each { assert_empty found(_1), _1 }
    assert_empty found("yield 1\nkeep(&block)", "(&block)")
    assert_empty found("yield 1\nblock.call(2)", "(&block)")
    assert_empty found("yield 1\nkeep(&)", "(&)")
    assert_empty found("yield 1\nkeep(...)", "(...)")
    assert_empty B.read("def each = (yield 1").first, "a text that does not parse"
  end

  # The checker reads the text with each value in a local of its own.
  def test_the_text_with_the_values_in_locals
    [["def go\n  yield size, \"é\"\n  yield(list[0], 2)\nend\n", [[3, "é"], [7, 2]]], ["def go = yield((yield 1, 2), 3)\n", [[1, 2], [nil, 3]]]].each do |text, given|
      read, written = B.read(text)
      assert_equal text.lines.size, written.lines.size
      assert_equal [2, 2], read.first.yields.map(&:size)
      read.first.yields.flatten.each { assert_includes written, "(#{_1} = (" }
      object = Struct.new(:size, :list).new(3, [7])
      object.instance_eval(written)
      assert_equal given, [].tap { |all| object.go { |a, b| all << [a, b]; nil } }
    end
  end

  def types(yields, whole: true)
    names = yields.each_with_index.map { |places, index| places.each_index.map { "#{index}_#{_1}" } }
    given = yields.each_with_index.flat_map { |places, index| places.each_with_index.map { |types, place| ["#{index}_#{place}", [types].flatten] } }.to_h
    B.types(B::Found.new(lines: 1..2, name: "each", yields: names, bound: {}), given) { whole }
  end

  def test_the_type_of_each_place
    assert_equal ["::Integer"], types([["::Integer"]])
    assert_equal ["::Integer | ::String", "self"], types([["::Integer", "self"], ["::String", "self"]])
    assert_equal ["::Order | nil"], types([["(::Order | nil)"]])
    assert_equal ["::Order | nil"], types([["::Order?"]])
    assert_equal %w[untyped ::Integer], types([["untyped", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([["::String", "::Integer"], ["untyped", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([[[], "::Integer"]]), "a value that the checker never read"
    assert_equal %w[untyped ::Integer], types([["{ id: ::Integer }", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([["^(::Integer) -> ::String", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([["top", "::Integer"]])
    assert_nil types([["untyped"]])
    assert_empty types([[], []])
  end

  # The block may put anything into a list it is handed.
  def test_a_list_says_nothing_of_its_elements
    assert_equal ["::Array[untyped]", "::Hash[untyped, untyped]"], types([["::Array[::Integer]", "::Hash[::Symbol, ::Array[[::Integer, ::String]]]"]])
  end

  # Ruby takes a lone value apart for a block with two parameters.
  def test_a_lone_value_that_may_be_a_list_has_no_type
    assert_nil types([["::Pair"]], whole: false)
    assert_equal ["::Pair", "::Integer"], types([["::Pair", "::Integer"]], whole: false)
    %w[nil bool ::String ::Hash[::Symbol,\ ::Integer]].each { assert B.whole?(_1), _1 }
    %w[self ::Array[::Integer] ::Order singleton(::Order)].each { refute B.whole?(_1), _1 }
  end

  # The blocks sigfactory writes for a project with this text, by method.
  # The parameters of each block, whether or not the method gives back what the
  # block gives.
  def blocks_of(text)
    in_project(text) do |root|
      blocks = lambda do
        written(root).scan(/def (\w+[?!]?): .*?\{ \((.*?)\) -> (?:untyped|Given) \}/).reject { _2 == "?" }.to_h
      end
      found = blocks.call
      assert_equal found, blocks.call, "from the decisions on disk"
      found
    end
  end

  def written(root)
    status, out, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, out + err
    Dir[File.join(root, "sig/sigfactory/**/*.rbs")].sort.map { File.read(_1) }.join
  end

  def in_project(text)
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      File.write(File.join(root, "lib/desk.rb"), text)
      Shop.sigfactory(root, "init")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      yield root
    end
  end

  # What stays `(?)` has the reason in its comment.
  def test_a_project
    found = { "bare" => "", "own" => "::Desk", "each" => "self, ::Integer", "two" => "::String | ::Symbol, ::Array[untyped]", "in_a_loop" => "", "written_again" => "::Integer | ::String" }
    assert_equal found, blocks_of(<<~APP)
      class Desk
        def initialize = @n = 1
        def own = yield(Desk.new)
        def bare = yield
        def each
          return enum_for(:each) unless block_given?
          yield self, 1
        end
        def two
          yield "a", [1]
          yield :b, [2]
        end

        # Ruby takes it apart for `|a, b|`.
        def list = yield([1, 2])

        # Another block may run with other values.
        def handed(&block)
          [1].each(&block)
          yield 1
        end

        # The checker alone keeps the local at its first type.
        def written_again
          x = 1
          2.times { yield x; x = "a" }
        end

        # What it yields does not hang on the local.
        def in_a_loop
          x = 1
          2.times { yield; x = "a" }
          x
        end

        # A caller with a parameter of its own that has a default.
        def with_default = yield(@n)
        def calls = with_default { |n, m = 3| n + m }
      end
    APP
  end

  # An object that may answer `to_ary` is taken apart as a list is.
  def test_an_object_that_may_be_a_list
    [
      "class Pair\n  def to_ary = [\"a\", :b]\nend\n",
      "class Pair\n  def method_missing(name, *) = name == :to_ary ? [1, 2] : super\n  def respond_to_missing?(*) = true\nend\n",
      "class Pair\n  define_method(:to_ary) { [1, 2] }\nend\n",
      "class Pair < Array\nend\n",
      "Pair = Struct.new(:to_ary)\n",
      "class Pair\n  attr_reader :to_ary\nend\n"
    ].each do |pair|
      found = blocks_of("#{pair}class Desk\n  def one = yield(Pair.new)\n  def two = yield(Pair.new, 1)\nend\n")
      assert_equal({ "two" => "::Pair, ::Integer" }, found, pair)
    end
  end

  # A module that the text does not show may answer it on the class it goes
  # into, and on any where the text does not say the class.
  def test_an_object_whose_class_takes_a_module
    desk = "class Pair\nend\nclass Desk\n  def one = yield(Pair.new)\nend\n"
    { "Other::Box.prepend(Other::Odd)\n" => { "one" => "::Pair" }, "Pair.prepend(Other::Odd)\n" => {}, "def mix(any) = any.prepend(Other::Odd)\n" => {} }.each do |text, found|
      assert_equal found, blocks_of(desk + text), text
    end
  end

  # A block may run on another object, where self and what it gives are that
  # object's. Ruby's own iterators run it on the def's.
  def test_a_value_that_hangs_on_self_in_a_block
    found = { "by_exec" => "untyped, ::Integer", "by_class" => "untyped, ::Integer", "by_own" => "untyped, ::String", "by_local" => "untyped, ::Integer", "by_times" => "self, ::Integer" }
    assert_equal found, blocks_of(<<~APP)
      class Order
      end
      class Desk
        def name = "desk"
        def by_exec = Order.new.instance_exec { yield self, 1 }
        def by_class
          Class.new { yield self, 1 }
        end
        def by_own = Order.new.instance_exec { yield name, "a" }
        def by_local = Order.new.instance_exec { me = self; yield me, 1 }
        def by_times = 2.times { yield self, 1 }
      end
    APP
  end

  # The code of a block knows what the block is handed, and so does what
  # stands on it: a second block's value, a result, and a parameter.
  def test_what_a_block_is_handed_settles_more
    text = <<~APP
      class Archive
        def self.open
          yield new
        end
        def names = ["a"]
        def head = yield(names.size)
      end
      class Import
        def total = Archive.open { |archive| @total = add(archive.names.size) }
        def first = Archive.open { |archive| archive.head { |size| @first = size } }
        private def add(size) = size + 1
      end
    APP
    sig = in_project(text) { written(_1) }
    ["def self.open: () ?{ (::Archive) -> untyped }", "private def add: (::Integer size) ?{ (?) -> untyped } -> ::Integer", "@total: ::Integer", "@first: ::Integer"].each { assert_includes sig, _1 }
  end
end
