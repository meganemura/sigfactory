# frozen_string_literal: true

require "test_helper"
require "sigfactory/interfaces"
require "sigfactory/parameters"

# The pure half of the parameters with an interface: how one is named and
# written, and which lines of the checker take an interface away.
class InterfacesTest < Minitest::Test
  Interfaces = Sigfactory::Interfaces

  def decision(asks, passes: [], line: 1, body: "interface", given: [], block: false)
    Interfaces::Decision.new(owner: "::Q", method: "m", parameter: "x", asks:, passes:, body:, given:, block:, path: "q.rb", line:, reason: nil, kept: false)
  end

  # What a place takes is asked of the callers as the callee asks it: a
  # value of which no part fits stays refused, wherever the body hands it on.
  def test_a_value_that_no_part_of_a_places_type_takes
    writer = Sigfactory::Signatures::Writer.new(Shop.facts, Shop.declarations, Shop.outlines, [])
    fits = ->(type, wanted) { writer.may_fit?(type, "=#{wanted}") }
    [["::Symbol", "::String"], [":aki", "::String"], ["7", "::String | ::Symbol"], ["nil", "::String"], ["::Order", "::String"], ["::Coupon", "::Customer"], ["::Array[::Integer]", "::Integer"],
     ["\"a\"", "\"b\" | \"c\""], ["::Integer", "\"b\" | :b"], ["bool", "::String"]].each { |type, wanted| refute fits.(type, wanted), "#{type} #{wanted}" }
    # An alias, an interface, a module, and a class of a library may hold it.
    [["::Symbol", "::string"], ["::Integer", "::_ToStr"], ["::Order", "::Comparable"], ["::Pathname", "::String"], ["::String", "\"b\""], ["::Array[::Symbol]", "::Array[::String]"],
     ["::Object", "::String"], ["true", "bool"], ["::Tracking::Shipment", "::Pathname"], ["::GiftCoupon", "::Coupon"]].each { |type, wanted| assert fits.(type, wanted), "#{type} #{wanted}" }
    refuses = ->(type) { Sigfactory::Interfaces.refuses?(["=::String"], [], type, fits_of(writer)) }
    assert refuses.("::Symbol")
    assert refuses.("::Symbol | nil")
    refute refuses.("::String | nil")
    refute refuses.("::Symbol | ::Object")
  end

  def fits_of(writer) = ->(arm, name) { writer.may_fit?(arm, name) }

  # A library's row may name the interface of one method.
  def test_an_interface_that_a_type_names_is_written_too
    asks = ["::Class | ::Sigfactory::_Needs_to_key"]
    assert_equal({ ["to_key"] => "_Needs_to_key" }, Interfaces.names([decision(asks)]))
  end

  def test_an_interface_is_named_after_its_methods
    sets = [["name"], %w[[] name], ["save!"], ["valid?"], ["total="], %w[a b c d e f], %w[a b c d g h], ["valid_p"]]
    assert_equal({ ["name"] => "_Needs_name", %w[[] name] => "_Needs_index_and_name", ["save!"] => "_Needs_save_bang", ["valid?"] => "_Needs_valid_p", ["total="] => "_Needs_total_set",
                   %w[a b c d e f] => "_Needs_a_and_b_and_c_and_d_and_2_more", %w[a b c d g h] => "_Needs_a_and_b_and_c_and_d_and_2_more_2", ["valid_p"] => "_Needs_valid_p_2" },
                 Interfaces.names([*sets, []].map { decision(_1) }))
  end

  def test_what_the_body_takes_beside_the_methods_is_in_the_type
    names = { ["name"] => "_Needs_name" }
    types = [[], ["nil"], ["false"], %w[nil false]].map { Interfaces.type(decision(["name"], passes: _1), names) }
    assert_equal ["::Sigfactory::_Needs_name", "::Sigfactory::_Needs_name?", "(::Sigfactory::_Needs_name | false)", "(::Sigfactory::_Needs_name | false)?"], types
    # The body also calls what every object answers.
    assert_equal "(::Sigfactory::_Needs_name & ::Object)?", Interfaces.type(decision(["name"], passes: ["nil"], body: "object"), names)
    assert_nil Interfaces.type(decision([]), names)
  end

  # A class that a library raises without is among the asks by its name, and
  # stands in the type in place of an interface, or beside one.
  def test_the_class_that_a_library_takes_is_in_the_type
    names = Interfaces.names([decision(["::Card"]), decision(["::Card", "size"])])
    assert_equal({ ["size"] => "_Needs_size" }, names)
    assert_equal "::Card", Interfaces.type(decision(["::Card"]), names)
    assert_equal "(::Card | false)?", Interfaces.type(decision(["::Card"], passes: %w[nil false], body: "object"), names)
    assert_equal "(::Card & ::Sigfactory::_Needs_size)", Interfaces.type(decision(["::Card", "size"]), names)
    mark = Interfaces.mark(["::Card"], names)
    assert_equal [true, true, false, false], ["(::Card | false | nil)", "::Card", "::Card::Row", "::CardRow"].map { _1.match?(mark) }
    assert_match Interfaces.mark(["::Card", "size"], names), "(::Card & ::Sigfactory::_Needs_size)"
    # A parameter with a class at each value of a flag is counted with a class.
    given = ->(truth, asks) { Interfaces::Given.new(flag: "full", truth:, omitted: truth == "false", asks:, passes: []) }
    assert Interfaces.taken?(decision(["::Card", "size"]))
    refute Interfaces.taken?(decision(["size"]))
    refute Interfaces.taken?(decision(["::Card", "size"], given: [given.("false", ["size"]), given.("true", ["::Card"])]))
  end

  # What the body asks as a value of the class, and of the methods that its
  # signature does not show. The methods alone are asked about again where a
  # caller takes the class away.
  def test_a_class_says_the_methods_that_its_signature_shows
    source = "class Q\n  def m(card)\n    card.name\n    card.size\n    Order.new(card: card)\n  end\n  def n(card) = Order.new(card: card)\nend\n"
    needs = Sigfactory::Needs.new({ "q.rb" => source }, ->(_, call) { call.name == :new ? ["::Order#initialize"] : [] }, takes: ->(call, _) { call.name == :new ? { "card" => ["::Card", true] } : {} })
    known = Interfaces::Known.new(open: {}, families: { "::Q#m" => [], "::Q#n" => [] }, typed: Set.new, everyone: ->(name) { name == "nil?" }, null: ->(_) { false }, falsy: ->(_) { false }, later: Set.new, makes: Set.new)
    rows, = Interfaces.candidates(needs, known, answers: ->(type, name) { type == "::Card" && name == "name" })
    assert_equal [%w[::Card size], %w[name size], []], [rows.first.decision.asks, rows.first.always.decision.asks, rows.first.decision.passes]
    assert_equal [["::Card"], nil, %w[nil false]], [rows.last.decision.asks, rows.last.always, rows.last.decision.passes]
    left, gone = Interfaces.settle(rows, { rows.first => "why", rows.last => "why" }, {})
    assert_equal [[%w[name size]], [[]]], [left.map { _1.decision.asks }, gone.map(&:asks)]
  end

  # The type of a place that the body hands the value on to. The others say
  # nothing where one place takes less than all of them.
  def test_the_type_of_the_places_that_a_value_is_handed_on_to
    asks = ->(value, null = value, only: true) { Interfaces.agreed([{ value: value.to_h { [_1, false] }, null: null.to_h { [_1, false] } }]) { only }.first.transform_values(&:keys) }
    assert_equal({ value: ["=::String"], null: ["=::String"] }, asks.call(["=::String"]))
    assert_equal({ value: ["=::String", "size"], null: [] }, asks.call(["=::String | ::Symbol", "=::String", "size"], ["=::String | ::Symbol"]))
    assert_equal({ value: ["size"], null: [] }, asks.call(["=::String", "=::Integer", "size"], ["=::String"]))
    assert_equal({ value: ["size"], null: [] }, asks.call(["=::String", "size"], ["=::String"], only: false))
    # A library raises without the class, and the place says that it does
    # not take nil.
    assert_equal({ value: ["::User"], null: ["=::User"] }, asks.call(["::User", "=::User"], ["=::User"]))
    assert_equal({ value: ["::User"], null: [] }, asks.call(["::User", "=::User | ::Guest"], ["=::User | ::Guest"]))

    handed = decision(["=::Integer | ::String"]).with(passes: ["nil"])
    names = Interfaces.names([handed])
    assert_empty names
    assert_equal "(::Integer | ::String)?", Interfaces.type(handed, names)
    assert_equal "(::String & ::Sigfactory::_Needs_x)", Interfaces.type(decision(["=::String", "x"]), { ["x"] => "_Needs_x" })
    assert Interfaces.handed_on?(handed)
    refute Interfaces.taken?(handed)
    refute Interfaces.handed_on?(decision(["::User"]))
    refute Interfaces.handed_on?(decision(["==", "=~"]))
    assert_match Interfaces.mark(["=::Integer | ::String"], {}), "(::Integer | ::String | nil)"
    refute_match Interfaces.mark(["=::String"], {}), "::StringScanner"
  end

  # What a call leaves out is a value that no checker reads against the type.
  def test_a_default_is_a_literal_of_the_type
    fits = ->(default, wanted, passes = []) { Interfaces.fits?(default && Prism.parse(default).value.statements.body.first, "=#{wanted}", passes) }
    [[nil, "::String"], ['"a"', "::String"], ['"a"', '"a" | "b"'], [":a", "::Symbol | ::String"], [":a", ":a | :b"], ["1", "::Integer"], ["1", "1 | 2"], ["1.5", "::Float"],
     ["true", "bool"], ["false", "bool"], ["false", "false | ::String"], ["nil", "::String", ["nil"]], ["false", "::String", ["false"]]].each { |each| assert fits.call(*each), each.inspect }
    [["nil", "::String"], [":a", "::String"], ['"a"', "::Symbol"], ['"c"', '"a" | "b"'], [":c", ":a | :b"], ["3", "1 | 2"], ["1", "::Float"], ["1.5", "::Integer"], ["true", "false"], ["false", "::String", ["nil"]],
     ["other", "::String"], ["NAME", "::String"], ["[]", "::Array[::String]"], ['"a#{b}"', "::String"], ["1", "::Numeric"]].each { |each| refute fits.call(*each), each.inspect }
  end

  # The callee refuses the nil too, so the type goes in place of taking it.
  def test_a_value_that_may_be_nil_takes_the_type_of_a_place_away
    row = ->(asks) { Interfaces::Row.new(decision: decision(asks), key: "::Q#m", last: 3, first: [], later: false, place: 0, flag: nil, cases: {}, always: nil) }
    assert Interfaces.let(row.call(%w[name]), "(::String | nil)")
    refute Interfaces.let(row.call(["=::String"]), "(::String | nil)")
    refute Interfaces.let(row.call(["=::String", "name"]), "(::String | nil)")
  end

  # Whatever the methods are called, rbs reads the file.
  def test_every_name_is_written_as_rbs_reads_it
    asks = %w[[] []= + -@ =~ self class def name= empty? save! end !]
    text = Interfaces.declarations(Interfaces.names([decision(asks)]), opened: false)
    _, _, declarations = RBS::Parser.parse_signature(text)
    assert_equal asks, declarations.first.members.first.members.map { _1.name.to_s }
    assert_nil Interfaces.declarations({}, opened: false)
    _, _, declarations = RBS::Parser.parse_signature(Interfaces.declarations(Interfaces.names([decision(asks)]), opened: true))
    assert_equal ["for_the_body_alone", asks.size], declarations.first.members.then { |type, needs| [type.name.to_s, needs.members.size] }
  end

  CALLER = <<~RUBY
    def one
      m(7)
      begin
        m(7)
      rescue
        1
      end
      m(7) rescue 1
      assert_raises { m(7) }
      m(
        7
      )
      [1].each { m(7) }
      later { m(7) }
      m(rows.first)
      m(owner)
      row = nil
      m(row)
      rows.each { |each| m(each) }
    end
    def two(given)
      m(given)
      row = rows.first
      m(row)
      m(to: nil)
      [].step { m(7) }
    end
  RUBY

  def test_a_parameter_asked_for_nothing_at_some_calls_is_not_counted
    given = ->(truth, asks) { Interfaces::Given.new(flag: "full", truth:, omitted: truth == "false", asks:, passes: []) }

    assert Interfaces.at_every_call?(decision(["name"]))
    assert Interfaces.at_every_call?(decision(%w[author title], given: [given.("false", ["title"]), given.("true", %w[author title])]))
    refute Interfaces.at_every_call?(decision(["author"], given: [given.("false", []), given.("true", ["author"])]))
    refute Interfaces.at_every_call?(decision([]))
    assert Interfaces.at_every_call?(decision(["name"], block: true))
    assert Interfaces.at_every_call?(decision(["name"], body: "untyped"))
    refute Interfaces.at_every_call?(decision(["name"], body: "untyped", block: true))
  end

  def test_a_name_of_rubys_own_that_the_app_gives_a_method
    replaced = ->(text, held = []) { Interfaces.replaced(Sigfactory::Redefined.definitions({ "q.rb" => text }), { "q.rb" => text }, held.to_set) }
    of = ->(line) { replaced.("class Q\n  def title = 1\n  #{line}\nend") }

    refute of.("").call(:raise)
    ["def raise = :ok", "alias raise title", "alias_method :raise, :title", "define_method(:raise) { :ok }", "attr_reader :raise", "delegate :raise, to: :title", "define_method(NAME) { :ok }"].each do |line|
      assert of.(line).call(:raise), line
    end
    assert of.("alias nil? title").call(:nil?)
    refute of.("alias nil? title").call(:!)

    # A macro of a library may make a method of any name it is given.
    ["config_accessor :raise", "config_accessor NAME", "event :raise do\n  end", "store_accessor :settings, %w[raise name]", "NAMES = %i[name raise]",
     "store_accessor :settings, *names", "setting \"ra\" \"ise\"", "setting \"\\x72aise\"", "enum :status, raise: 0", "setting :a, raise: { default: 1 }"].each do |line|
      assert_equal line != "store_accessor :settings, *names", of.(line).call(:raise), line
    end
    ["skip_before_action :a, raise: false", "config.on_error = :raise", "all.each(&:raise)", "send(:raise)", "puts \"\#{title} raise\"", "puts \"\#{title}raise\"", "translate \"a\", raise: true", "before(:raise) { sign_in }"].each do |line|
      refute of.(line).call(:raise), line
    end
    # The booted app holds what a name that no text spells gave.
    assert replaced.("class Q\n  store_accessor :settings, *names\nend", ["raise"]).call(:raise)
    refute replaced.("class Q\n  store_accessor :settings, *names\nend", ["title"]).call(:raise)
  end

  # A rest is an Array, which no class of the app's own stands in front of.
  def test_a_name_that_the_app_gives_a_list
    space = ->(name, kind) { Sigfactory::Facts::Namespace.new(name:, kind:, superclass: nil, includes: [], extends: [], self_type: nil, constants: [], defined_methods: [], generated_methods: [], record: nil, url_helpers: nil, mailer_actions: [], mailer_prefixes: [], prepends: [], gem_methods: []) }
    listed = lambda do |text|
      Interfaces.replaced_on_lists(Sigfactory::Redefined.definitions({ "q.rb" => text }), { "q.rb" => text }, [space.("Lines", "class"), space.("Loud", "module"), space.("Array", "class")]).call(:each)
    end
    refute listed.("class Lines\n  def each = yield(1)\nend")
    refute listed.("class Lines\n  def self.each = yield(1)\nend")
    assert listed.("module Loud\n  def each = yield(1)\nend")
    assert listed.("class Array\n  def each = yield(1)\nend")
    assert listed.("class Lines\n  Array.define_method(:each) { 1 }\nend")
    assert listed.("def Array(list) = list.define_singleton_method(:each) { 1 }")
  end

  # A hash of Ruby's own answers a name with another method only where a
  # line may give one to its class.
  def test_a_name_that_the_app_gives_a_hash
    space = ->(name, kind) { Sigfactory::Facts::Namespace.new(name:, kind:, superclass: nil, includes: [], extends: [], self_type: nil, constants: [], defined_methods: [], generated_methods: [], record: nil, url_helpers: nil, mailer_actions: [], mailer_prefixes: [], prepends: [], gem_methods: []) }
    given = lambda do |text|
      Interfaces.replaced_on_hashes(Sigfactory::Redefined.definitions({ "q.rb" => text }), { "q.rb" => text }, [space.("Cart", "class"), space.("Loud", "module")]).call(:fetch)
    end
    [
      "class Cart\n  def fetch(key) = key.size\nend", "class Cart\n  def self.fetch(key) = key.size\nend", "Upload = Data.define(:name, :fetch)", "class Cart\n  attr_reader :fetch\nend", "class Cart\n  attribute :fetch\nend",
      "allow(io).to receive(:fetch).and_return(1)", "with_zip(\"a\" => \"fetch\") { 1 }", "class Cart < Hash\n  attribute :fetch\nend", "case x\nwhen Hash then go(:fetch)\nend", "class Cart\n  include Enumerable\n  attribute :fetch\nend",
      "go(:fetch) if x.is_a?(Hash)", "Hash.new(0)\ngo(:fetch)", "x.send(:fetch)", "case x\nin Hash | Array then go(:fetch)\nend", "class Cart\n  def go = render(:fetch)\nend"
    ].each { |text| refute given.(text), text }
    [
      "class Hash\n  def fetch(key) = key.size\nend", "module Loud\n  def fetch(key) = key.size\nend", "class Hash\n  attribute :fetch\nend", "Hash.attribute :fetch", "module Loud\n  attribute :fetch\nend", "module Loud\n  included { attribute :fetch }\nend",
      "extend_all(Hash)\ngo(:fetch)", "all = [Hash, Array]\nall.each { |each| each.attribute(:fetch) }", "x.class.attribute(:fetch)", "klass.attribute(:fetch)", "klass.class_eval { attribute :fetch }", "Class.new(Hash) { attribute :fetch }",
      "Cart.include(Hash)\nclass Cart\n  attribute :fetch\nend", "class << klass\n  attribute :fetch\nend", "Object.define_method(:fetch) { |key| key.size }", "Kernel.attribute :fetch", "Object.attribute :fetch"
    ].each { |text| assert given.(text), text }
  end

  def test_a_def_that_takes_a_block
    takes = ->(text) { Interfaces.takes_block?(Prism.parse(text).value.statements.body.fetch(0)) }

    assert(%w[&block &].all? { takes.("def m(x, #{_1}) = x") })
    assert(["yield x", "super", "super(x)", "(x if block_given?)", "x.each { yield _1 }"].all? { takes.("def m(x) = #{_1}") })
    assert takes.("def m(x, ...) = n(...)")
    refute(["x", "x.each { _1 }", "def n = yield", "x.block_given?"].any? { takes.("def m(x) = #{_1}") })
  end

  def row(asks: ["name"], first: asks, later: false, body: "interface")
    Interfaces::Row.new(decision: decision(asks, line: 20, body:), key: "::Q#m", last: 25, first:, later:, place: 0, flag: nil, cases: {}, always: nil)
  end

  def call(line, name = "m", *reached)
    Sigfactory::Parameters::Call.new(path: "c.rb", line:, name:, kind: "typed", receiver: nil, receiver_type: nil, reached: reached.empty? ? ["::Q#m"] : reached, arguments: [], keywords: {}, spread: nil)
  end

  # The reason that a line of the checker gives to take the row away, or how
  # its body reads the parameter from then on.
  def refuted(line:, column: 4, message: refusal, row: self.row, gone: false, plain: false, path: "c.rb", doubted: Set.new, answers: [])
    calls = [2, 4, 8, 9, 10, 13, 14, 15, 16, 18, 19, 22, 24, 25, 26].flat_map { [call(_1), call(_1).with(path: "test/c.rb")] }
    calls += [call(13, "each", "::Array#each"), call(14, "later", "::Q#later"), call(15, "first", "::Array#first"), call(16, "owner", "::Q#owner"),
              call(19, "each", "::Array#each"), call(23, "first", "::Array#first"), call(26, "step", "::Gem#step")]
    lines = [Interfaces::Line.new(path:, line:, column:, message:, gone:, plain:)]
    gone, looser = Interfaces.refuted([row], lines, calls:, doubted:, texts: { "c.rb" => CALLER, "q.rb" => "", "test/c.rb" => CALLER }, makes: Set.new, everyone: ->(name) { name == "nil?" }, may: ->(arm, name) { answers.include?([arm, name]) }, own: ->(name) { name == "Q" })
    gone[row] || looser[row]
  end

  def refusal(type = "::Integer", taken = "::Sigfactory::_Needs_name") = "Cannot pass a value of type `#{type}` as an argument of type `#{taken}`"

  def test_an_empty_collection_in_a_test_does_not_refute_a_body_requirement
    workspace = Sigfactory::Workspace.new(Dir.pwd)
    warning = Sigfactory::Diagnostic.new(path: "test/order_test.rb", line: 1, column: 12, severity: "warning",
      id: "Ruby::UnannotatedEmptyCollection", message: "Empty hash doesn't have type annotation",
      model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    refusal = warning.with(id: "Ruby::ArgumentTypeMismatch", message: self.refusal, severity: "error")
    kept = [refusal, warning.with(path: "app/order.rb"), warning.with(severity: "error")]
    [warning, warning.with(path: "spec/order_spec.rb", message: "Empty array doesn't have type annotation")].each do |row|
      assert_empty workspace.send(:said, [row])
    end
    kept.each { |row| assert_equal 1, workspace.send(:said, [row]).size }
  end

  def test_a_line_stays_where_the_call_surely_ends_in_an_exception
    assert_nil refuted(line: 2)
    assert_nil refuted(line: 2, message: refusal("(bool | nil)", "(::Sigfactory::_Needs_name | false)"))
    # Which of the two is missing is not said, and both are asked first.
    assert_nil refuted(line: 2, message: refusal("::Card", "::Sigfactory::_Needs_name_and_size"), row: row(asks: %w[name size]))
    # For nil it is known, so one is enough.
    assert_nil refuted(line: 2, message: refusal("nil", "::Sigfactory::_Needs_name_and_size"), row: row(asks: %w[name size], first: %w[size]), answers: [%w[nil name]])
    # The argument stands on another line than the call that takes it.
    assert_nil refuted(line: 11)
    assert_nil refuted(line: 13, column: 15)
    # What a method of the app gives, a local that holds nothing else, the
    # parameter of another method, and a keyword.
    [[16, 4], [18, 4], [22, 4], [25, 4], [25, 8]].each { |line, column| assert_nil refuted(line:, column:), line }
  end

  # The checker reports a template's line at its start, so the calls on the
  # line say which method took the value, not every method with such asks.
  def test_a_line_with_no_place_takes_away_only_what_its_calls_reach
    other = row.with(key: "::Other#m")
    line = Interfaces::Line.new(path: "c.rb", line: 2, column: 0, message: refusal, gone: false, plain: false)
    gone, looser = Interfaces.refuted([row, other], [line], calls: [call(2), call(4, "m", "::Other#m")], doubted: Set.new, texts: { "c.rb" => CALLER, "q.rb" => "" }, makes: Set.new, everyone: ->(_) { false }, may: ->(_, _) { false }, own: ->(name) { name == "Q" })
    assert_equal [["::Q#m"], {}], [gone.keys.map(&:key), looser]
  end

  def test_only_a_direct_literal_in_a_test_body_can_show_the_mismatch
    example = lambda do |text|
      Interfaces::Around.of(text, 1, text.index("7")) { false }.example_literal?
    end
    ["def test_one; m(7); end", "test 'one' do; m(key: 7); end",
     "it('one') { Order.new.m(7) }", "specify { m(7) }", "RSpec.describe Q do; context 'nested' do; it { m(7) }; end; end"].each { |text| assert example.call(text), text }
    ["def test_skip; skip; m(7); end", "def self.test_one; m(7); end", "def helper; it { m(7) }; end",
     "def helper; m(7); end", "def test_one; m(7) rescue nil; end",
     "test 'one' do; assert_raises { m(7) }; end", "it { expect { m(7) }.to raise_error }",
     "it { m(7) if ready }", "it { n(m(7)) }", "test('x') { -> { m(7) } }",
     "it do; m(7); rescue; nil; end", "def test_m; m(7); rescue; nil; end",
     "it { pending; m(7) }", "it(:skip) { m(7) }", "RSpec.describe Q, :pending do; it { m(7) }; end", "other.test { m(7) }", "it { m(7.to_s) }",
     "-> { it { m(7) } }", "begin; it { m(7) }; rescue; end", "def test_one; it { m(7) }; end"].each { |text| refute example.call(text), text }
  end

  def test_any_other_line_takes_the_interface_away
    may = "the value passed at c.rb:2 may have what the body asks for, though its type does not show it"
    assert_equal may, refuted(line: 2, answers: [["::Integer", "name"]])
    assert_equal may, refuted(line: 2, row: row(first: []))
    assert_equal may, refuted(line: 2, message: refusal("::Card", "::Sigfactory::_Needs_name_and_size"), row: row(asks: %w[name size], first: %w[name]))
    assert_equal may, refuted(line: 2, row: row(later: true))
    assert_equal may, refuted(line: 2, doubted: Set[["c.rb", 2]])
    # Plain Steep reads less of the code than sigfactory's check.
    assert_equal may, refuted(line: 2, plain: true)
    # In a test, such a line is there on purpose.
    assert_equal may.sub("c.rb", "test/c.rb"), refuted(path: "test/c.rb", line: 2)
    # An exception that the caller takes may be what it is after.
    [[4, 6], [8, 4], [9, 20], [14, 12]].each { |line, column| assert_match(/\Athe value passed at c.rb:#{line} /, refuted(line:, column:)) }
    assert_equal "the checker does not say what the call at c.rb:6 reaches", refuted(line: 6)
    # The checker keeps the type that an element was written with.
    [[15, 4], [19, 23], [24, 4]].each { |line, column| assert_match(/\Athe value passed at c.rb:#{line} /, refuted(line:, column:)) }
    # An iterator by its name alone, which a library's class may define.
    assert_match(/\Athe value passed at c.rb:26 /, refuted(line: 26, column: 14))
    # The caller is read in another way.
    other = "The method cannot be called"
    assert_equal "the checker reads c.rb:2 in another way with it", refuted(line: 2, message: other)
    assert_equal "the checker reads c.rb:2 in another way with it", refuted(line: 2, gone: true)
    # A call that the checker refused before for another reason, which it
    # says in other words now, takes the interfaces of the name it calls.
    words = [["Cannot find compatible overloading of method `m` of type `::Q`", 4, false], ["Unexpected positional argument", 6, true]].map { |message, column, gone| Interfaces::Line.new(path: "c.rb", line: 2, column:, message:, gone:, plain: false) }
    other_row = row.with(key: "::Q#n", decision: row.decision.with(method: "n"))
    gone, = Interfaces.refuted([row, other_row], words, calls: [], doubted: Set.new, texts: { "c.rb" => CALLER }, makes: Set.new, everyone: nil, may: nil, own: nil)
    assert_equal [row], gone.keys
    # A block made of a method is refused for the interface it names, and
    # says nothing of the others.
    block = [Interfaces::Line.new(path: "c.rb", line: 2, column: 4, message: "Cannot pass a value of type `^(::Sigfactory::_Needs_name) -> untyped` as a block-pass-argument of type `^(::Integer) -> void`", gone: false, plain: false)]
    sized = row.with(key: "::Q#n", decision: decision(["size"], line: 30).with(method: "n"))
    gone, = Interfaces.refuted([row, sized], block, calls: [], doubted: Set.new, texts: { "c.rb" => CALLER }, makes: Set.new, everyone: nil, may: nil, own: nil)
    assert_equal [row], gone.keys
    # A line about no name takes the methods that its text calls, then the
    # rows of its file, and all of them only where neither is there.
    apart = row.with(key: "::P#pack", decision: row.decision.with(method: "pack", path: "p.rb"))
    near = lambda do |rows, path, text|
      line = Interfaces::Line.new(path:, line: 1, column: 0, message: "More keyword arguments are required: size", gone: false, plain: false)
      Interfaces.refuted(rows, [line], calls: [], doubted: Set.new, texts: { path => text }, makes: Set.new, everyone: nil, may: nil, own: nil).first.keys
    end
    assert_equal [apart], near.call([row, apart], "q.rb", "pack(**sizes)\n")
    assert_equal [apart], near.call([row, apart], "p.rb", "hold(**sizes)\n")
    built = apart.with(key: "::P#initialize", decision: apart.decision.with(method: "initialize"))
    assert_equal [built], near.call([row, apart, built], "p.rb", "sizes.map { new(**_1) }\n")
    assert_equal [row, apart], near.call([row, apart], "c.rb", "hold(**sizes)\n")
    # A line in the file of a row speaks of that file first.
    away = row.with(key: "::R#m", decision: row.decision.with(path: "r.rb"))
    told = ->(path) { Interfaces.refuted([row, away], [Interfaces::Line.new(path:, line: 1, column: 4, message: other, gone: false, plain: false)], calls: [], doubted: Set.new, texts: { "q.rb" => "", "r.rb" => "", "s.rb" => "" }, makes: Set.new, everyone: nil, may: nil, own: nil).first.keys }
    assert_equal [[row], [away], [row, away]], %w[q.rb r.rb s.rb].map(&told)
    # A line that no row is near takes them all.
    assert_equal "the checker reads q.rb:1 in another way with it", refuted(path: "q.rb", line: 1, message: other)
  end

  # A caller that may pass nil is no reason to let the others pass anything:
  # the parameter takes nil from then on, and the callers are asked again.
  def test_a_value_that_may_be_nil_leaves_the_interface_to_the_others
    let = Interfaces::LET
    assert_equal let, refuted(line: 2, message: refusal("(::Card | nil)"))
    assert_equal let, refuted(line: 9, column: 20, message: refusal("(::Card | nil)"))
    taken = row.with(decision: row.decision.with(passes: ["nil"]))
    may = "the value passed at c.rb:2 may have what the body asks for, though its type does not show it"
    assert_equal may, refuted(line: 2, message: refusal("(::Card | nil)"), row: taken)
    assert_equal may, refuted(line: 2, message: refusal("(::Card | false)"))
    assert_equal may, refuted(line: 2, message: refusal("(bool | nil)"), row: row(later: true))

    left, gone = Interfaces.settle([row], {}, { row => let })
    assert_equal [[["nil"], "untyped"], []], [left.map { [_1.decision.passes, _1.decision.body] }.first, gone]
    assert_equal ["::Sigfactory::_Needs_name?"], left.map { |each| Interfaces.type(each.decision, Interfaces.names([each.decision])) }
  end

  # A call that no overload takes says no type, so the call is asked.
  def test_a_call_that_no_overload_takes_for_its_nil
    whole = call(2).with(arguments: [["send", "(::Card | nil)"]])
    row = self.row(body: "untyped")
    line = Interfaces::Line.new(path: "c.rb", line: 2, column: 2, message: "Cannot find compatible overloading of method `m` of type `::Q`", gone: false, plain: false)
    found = Interfaces.refuted([row], [line], calls: [whole], doubted: Set.new, texts: { "c.rb" => CALLER }, makes: Set.new, everyone: nil, may: ->(_, _) { false }, own: ->(name) { name == "Q" })
    assert_equal [{}, { row => Interfaces::LET }], found
  end

  # The body asks for more on some way, hands it to who asks for more, or is
  # read in another way: it reads the parameter with less said of it.
  def test_a_line_in_the_body_changes_how_the_body_reads
    size, null = %w[size nil?].map { "Type `::Sigfactory::_Needs_name` does not have method `#{_1}`" }
    handed = refusal("::Sigfactory::_Needs_name", "::Sigfactory::_Needs_size")
    assert_equal "object", refuted(path: "q.rb", line: 22, message: null)
    [size, handed, "The method cannot be called"].each { assert_equal "untyped", refuted(path: "q.rb", line: 22, message: _1), _1 }
    assert_equal "untyped", refuted(path: "q.rb", line: 22, message: size, row: row(body: "object"))
    # Nothing in the body comes from it once it is untyped there.
    assert_equal "the checker reads q.rb:22 in another way with it", refuted(path: "q.rb", line: 22, message: "The method cannot be called", row: row(body: "untyped"))
    lines = [size, null].map { Interfaces::Line.new(path: "q.rb", line: 22, column: 4, message: _1, gone: false, plain: false) }
    [lines, lines.reverse].each do |each|
      found = Interfaces.refuted([row], each, calls: [], doubted: Set.new, texts: { "q.rb" => "" }, makes: Set.new, everyone: ->(name) { name == "nil?" }, may: nil, own: nil)
      assert_equal [{}, { row => "untyped" }], found
    end
  end

  # A parameter that takes any value has `top`. Checkers let nothing be
  # called on it, and take the first of `top` and `untyped` for the two, so
  # the overload for such a body stands first.
  def test_a_parameter_that_takes_any_value
    top = decision([Interfaces::TOP])
    assert Interfaces.any?(top)
    refute Interfaces.at_every_call?(top)
    names = Interfaces.names([top])
    assert_empty names
    assert_equal "top", Interfaces.type(top, names)
    assert_empty Interfaces.overloads([top], names)
    assert_equal [[{}, true], [{ "x" => "top" }, false]], Interfaces.overloads([top.with(body: "untyped")], names).map { [_1.types, _1.alone] }
    assert_includes Interfaces.declarations(names, opened: true), "type for_the_body_alone = bot"
  end

  # Every object answers to_s, but a BasicObject does not.
  def test_a_parameter_whose_body_calls_what_every_object_answers
    said = decision([Interfaces::TOP, "nil?", "to_s"])
    assert Interfaces.any?(said)
    refute Interfaces.at_every_call?(said)
    names = Interfaces.names([said])
    assert_equal({ %w[nil? to_s] => "_Needs_nil_p_and_to_s" }, names)
    assert_equal "::Sigfactory::_Needs_nil_p_and_to_s", Interfaces.type(said, names)
    assert_equal "(::Sigfactory::_Needs_nil_p_and_to_s & ::Object)", Interfaces.type(said.with(body: "object"), names)
    assert_equal [false, true], Interfaces.overloads([said.with(body: "untyped")], names).map(&:alone)
  end

  # A name of RBS takes no signs, so every operator has a word of its own.
  def test_an_interface_of_operators
    signs = (Object.new.public_methods.map(&:to_s) + Interfaces::WORDS.keys).grep_v(/\A\w+[?!=]?\z/).uniq
    signs.each { |sign| assert_match(/\A[a-z_]+\z/, Interfaces.word(sign), sign) }
    assert_equal signs.size, signs.map { Interfaces.word(_1) }.uniq.size
    declared = Interfaces.declarations(signs.to_h { [[_1], "_Needs_#{Interfaces.word(_1)}"] }, opened: false)
    assert_includes declared, "interface _Needs_equal\n    def `==`: (?) -> untyped\n"
    assert RBS::Parser.parse_signature(RBS::Buffer.new(name: "needs.rbs", content: declared))
  end

  def test_a_short_path_does_not_require_to_s_of_a_basic_object
    choices = ["return unless @ready; x.to_s", "return false if @skip; x.to_s", "@ready && x.to_s", "@skip || x.to_s", "@ready ? x.to_s : nil", "x.to_s unless @skip", "on = @ready; return unless on; x.to_s", "@skip ? false : x.to_s"]
    choices += ["x.to_s if @ready; 9", "@ready && x.to_s; 9", "x.to_s unless @skip; 9", "@skip || x.to_s; 9"]
    bodies = choices + ["x.to_s if @ready; x.to_s", "x.to_s", "return unless x.to_s; x.to_s", "@skip ? x.to_s : x.to_s.size", "x.to_s; return if @skip; x.to_s"]
    source = "class Q\n" + bodies.each_with_index.map { |body, i| "  def m#{i}(x); #{body}; end\n" }.join + "end"
    targets = ->(_, _) { [] }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets)
    everyone = ->(name) { name == "to_s" }
    known = Interfaces::Known.new(open: {}, families: bodies.each_index.to_h { ["::Q#m#{_1}", []] }, typed: Set.new, later: Set.new, makes: Set.new, everyone:, null: everyone, falsy: everyone)
    rows, refused = Interfaces.candidates(needs, known, Sigfactory::AnyValue.new(needs.methods, targets, everyone:))
    assert_equal %w[m0 m1 m2 m3 m4 m5 m6 m7 m8 m9 m10 m11], refused.map(&:method)
    assert_equal %w[m12 m13 m14 m15 m16], rows.map { _1.decision.method }
    rows.each { assert_includes _1.decision.asks, "to_s" }
  end

  def test_the_methods_that_every_object_answers_are_asked_of_any_value
    source = "class Q\n  def m(x, y) = y ? x.to_s : other(x)\n  def other(x) = \"a \#{x.nil?} \#{x}\"\n  def n(x) = x\nend\n"
    targets = ->(_, call) { call.name == :other ? ["::Q#other"] : [] }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets)
    everyone = ->(name) { %w[nil? to_s].include?(name) }
    known = Interfaces::Known.new(open: {}, families: %w[m other n].to_h { ["::Q##{_1}", []] }, typed: Set.new, later: Set.new, makes: Set.new, everyone:, null: everyone, falsy: everyone)
    rows, refused = Interfaces.candidates(needs, known, Sigfactory::AnyValue.new(needs.methods, targets, everyone:))
    assert_empty refused
    found = rows.to_h { [[_1.decision.method, _1.decision.parameter], _1.decision.asks - [Interfaces::TOP]] }
    assert_equal({ %w[m x] => %w[nil? to_s], %w[m y] => [], %w[other x] => %w[nil? to_s], %w[n x] => [] }, found)
  end

  # Only a line in the body can come, since every value fits. It opens the
  # body, and one that stays takes `top` away.
  def test_a_line_that_speaks_of_top
    row = row(asks: [Interfaces::TOP], first: [])
    said = "Type `top` does not have method `to_s`"
    assert_equal "untyped", refuted(path: "q.rb", line: 22, message: said, row:)
    opened = row(asks: [Interfaces::TOP], first: [], body: "untyped")
    assert_equal "the checker reads q.rb:22 in another way with it", refuted(path: "q.rb", line: 22, message: said, row: opened)
    _rows, taken = Interfaces.settle([opened], { opened => "the checker reads q.rb:22 in another way with it" }, {})
    assert_equal [[[], Interfaces::ANY]], taken.map { [_1.asks, _1.reason] }
    refute Interfaces.top?(taken.fetch(0))
  end

  def test_the_rows_to_ask_about_next
    first = row
    assert_equal [[first.with(decision: first.decision.with(body: "object"))], []], Interfaces.settle([first], {}, { first => "object" })
    assert_equal [[], [first.decision.with(asks: [], reason: "why")]], Interfaces.settle([first], { first => "why" }, { first => "object" })
    assert_equal [[first], []], Interfaces.settle([first], {}, {})
  end

  def around(text, line, column) = Interfaces::Around.of(text, line, column) { false }.then { [_1.starts, _1.guarded] }

  # The checker counts a column in characters, and Prism in bytes.
  def test_the_guard_of_a_call_is_found_by_its_character
    text = "def one = (\"あああ\"; m(7); (m(8) rescue 1))\n"
    [["m(7)", false], ["m(8)", true]].each do |call, guarded|
      assert_equal [[1], guarded], around(text, 1, text.index(call) + 2), call
    end
  end

  # A call that raises ahead of its own block, on the block's line, is no
  # call inside it.
  def test_a_call_is_guarded_only_inside_the_block
    text = "m(7) { m(8) }\nn(1, 2) { 1 }.then(m(9)) { |x| m(x) }\n"
    { "m(7)" => false, "m(8)" => true, "n(1" => false, "m(9)" => false, "m(x)" => true }.each do |call, guarded|
      line = text[0...text.index(call)].count("\n")
      assert_equal guarded, around(text, line + 1, text.lines[line].index(call)).last, call
    end
  end

  def test_an_ensure_that_may_leave_is_a_guard
    { "x = 1" => false, "log" => true, "Kernel.throw :done" => true, "return 1" => true, "yield" => true }.each do |last, guarded|
      assert_equal [[2], guarded], around("def one\n  m(7)\nensure\n  #{last}\nend\n", 2, 4), last
    end
  end

  def test_a_new_that_the_class_writes_itself_makes_no_object
    calls = [call(2).with(name: "new", reached: ["::A.new"]), call(4).with(name: "new", reached: ["::B.new"])]
    known = Interfaces::Known.new(open: {}, families: {}, typed: Set.new, everyone: nil, null: nil, falsy: nil, later: Set.new, makes: Set["::A"])
    found = Interfaces.targets(calls, Set.new, Set.new, known)
    reached = Prism.parse("\nA.new(x)\n\nB.new(x)\n").value.statements.body.map { found.call("c.rb", _1) }
    assert_equal [["::A#initialize"], ["::B.new"]], reached
  end

  # A list, a hash, or a string may be changed on its way to the place, and
  # stays a list, a hash, or a string.
  def test_a_type_that_says_nothing_of_what_a_value_holds
    { "::String | nil" => "::String | nil", "::Array[(::String | nil)] | ::Set[::String]" => "::Array[untyped] | ::Set[untyped]",
      "::Hash[(::Symbol | ::String), ::Array[::Integer]]" => "::Hash[untyped, untyped]", "::Range[::Integer] | ::Integer" => "::Range[::Integer] | ::Integer",
      "\"a\" | \"b\" | :b" => "::String | :b", "[::Integer, ::String] | ::Array[::String]" => "::Array[untyped]" }.each do |type, open|
      assert_equal open, Interfaces.opened(type)
      assert_equal({ "=#{type}" => false, "each" => true }, Interfaces.standing({ "=#{type}" => true, "each" => true }))
      assert_equal({ "=#{open}" => false, "==" => false }, Interfaces.standing({ "=#{type}" => false, "==" => false }))
    end
  end

  # Where a def holds a value that the checker does not follow, only a call
  # on what no such value decides is read, and none where the call itself is
  # in doubt.
  def test_a_call_on_a_line_with_a_value_in_doubt
    known = Interfaces::Known.new(open: {}, families: {}, typed: Set.new, everyone: nil, null: nil, falsy: nil, later: Set.new, makes: Set.new)
    read = lambda do |text, moved: Set.new|
      node = Prism.parse("def m(list)\n  #{text}\nend\n").value.statements.body.first.body.body.first
      Interfaces.targets([call(2).with(name: "keep", reached: ["::A#keep"])], Set[["c.rb", 2]], moved, known).call("c.rb", node)
    end
    ["keep(x)", "self.keep(x)", "rows.keep(x)", "rows.recent&.keep(x)", "A.keep(x)", "A::B.keep(x)", "::A.all.keep(x)"].each do |text|
      assert_equal ["::A#keep"], read.call(text), text
      assert_empty read.call(text, moved: Set[["c.rb", 2]]), text
    end
    ["list.keep(x)", "@list.keep(x)", "list.first.keep(x)", "rows(list).keep(x)", "rows.map { _1 }.keep(x)", "[1].keep(x)", "(rows).keep(x)", "list::B.keep(x)"].each { |text| assert_empty read.call(text), text }
  end

  def test_a_call_on_an_interface_reaches_nothing_the_app_defines
    asked = call(2).with(receiver: "lvar", receiver_type: "::Sigfactory::_Needs_name", reached: ["::Sigfactory::_Needs_name#name"])
    handed = call(4).with(arguments: [["lvar", "(::Sigfactory::_Needs_name | nil)"], ["int", "::Integer"]], keywords: { "to" => "::Sigfactory::_Needs_name", "of" => "::String" })
    found = Interfaces.unsettled([asked, handed, call(8)])
    assert_equal [asked.with(kind: "untyped", receiver_type: "untyped", reached: []),
                  handed.with(arguments: [%w[lvar untyped], ["int", "::Integer"]], keywords: { "to" => "untyped", "of" => "::String" }), call(8)], found
  end

  # The checkers give a literal the type of the parameter that takes it.
  def test_a_literal_keeps_its_class_where_an_interface_takes_it
    given = call(2).with(arguments: [["str", "::Sigfactory::_Needs_name"], %w[int top], %w[lvar top], ["sym", ":big"]])
    assert_equal [%w[str ::String], %w[int ::Integer], %w[lvar top], %w[sym :big]], Interfaces.unsettled([given]).fetch(0).arguments
  end

  # Whether a call with a block, reached by this method, surely runs it once.
  def once?(name, reached, text = "")
    found = Interfaces.once([call(1, name, reached)], { "c.rb" => "row.#{name} { 1 }\n", "a.rb" => text })
    found.call("c.rb", Prism.parse("row.#{name} { 1 }\n").value.statements.body.fetch(0))
  end

  def test_a_block_runs_once_where_the_checker_names_ruby_or_rails
    { "tap" => "::Kernel#tap", "then" => "::Kernel#then", "synchronize" => "::Monitor#synchronize", "transaction" => "::ActiveRecord::Transactions::ClassMethods#transaction" }.each do |name, reached|
      assert once?(name, reached), name
      refute once?(name, "::Gem##{name}"), name
      refute once?(name, reached, "class A\n  def #{name} = 1\nend\n"), name
    end
    refute once?("each", "::Array#each")
  end

  # A transaction takes a Rollback from its block without a word, so each
  # one has to be raised where Needs reads it.
  def test_a_rollback_that_is_out_of_sight_takes_the_transaction_away
    transaction = ->(text) { once?("transaction", "::ActiveRecord::Transactions#transaction", text) }
    assert transaction.call("def a = Order.transaction { raise ActiveRecord::Rollback if b }\n")
    ["def b = raise(ActiveRecord::Rollback)\n", "def a\n  Order.transaction { b(ActiveRecord::Rollback) }\nend\n", "STOP = ActiveRecord::Rollback\n", "x = \"ActiveRecord::Rollback\"\n"].each { refute transaction.call(_1), _1 }
    # Another block or a lambda around it may run at a later call, and one
    # that runs once takes no Rollback itself.
    ["tap { ROLL }", "later = -> { ROLL }", "on(:done) { ROLL }", "super { ROLL }"].each { refute transaction.call("def a\n  Order.transaction { #{_1.sub("ROLL", "raise ActiveRecord::Rollback")} }\nend\n"), _1 }
    assert transaction.call("def a\n  list.each { Order.transaction { b if c; raise ActiveRecord::Rollback } }\nend\n")
  end

  def loose(text, names, lineage = []) = Interfaces.loose({ "a.rb" => text }).then { |given| names.select { given.call(_1, lineage) } }

  def test_a_name_that_an_object_may_answer_on_its_own_is_loose
    text = "class A\n  def plain = 1\n  attr_accessor :read\n  class << self\n    def opened = 1\n  end\nend\nmodule M\n  def mixed = 1\nend\nx = A.new\ndef x.single = 1\nclass << x\n  attr_writer :given\nend\nrefine(A) { def refined = 1 }\n"
    assert_equal %w[opened mixed single given= refined], loose(text, %w[plain read opened mixed single given= refined])
    # A name that no text shows may be any.
    ["x.define_singleton_method(name) { 1 }\n", "x.extend(M)\n", "eval(text)\n"].each { assert_equal %w[any], loose(_1, %w[any]), _1 }
    # A method_missing may answer any, on one object or in a module.
    ["def x.method_missing(name) = 1\n", "module M\n  def method_missing(name) = 1\nend\n"].each { assert_equal %w[any], loose(_1, %w[any]), _1 }
    # What a class gets after the boot, or delegates, no signature shows.
    late = "class A\n  def self.more = Row.define_method(:late) { 1 }\nend\nclass Held\n  delegate_missing_to :row\nend\n"
    assert_equal %w[late], loose(late, %w[late other], %w[Shop::Row Object])
    assert_empty loose(late, %w[late other], %w[Order Object])
    assert_equal %w[late other], loose(late, %w[late other], %w[Held Object])
    # A prepend brings what its module holds, which is read there.
    assert_empty loose("module M\n  def a = 1\nend\nthing.prepend(M)\n", %w[b])
  end
end
