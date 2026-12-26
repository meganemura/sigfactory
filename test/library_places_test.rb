# frozen_string_literal: true

require "test_helper"
require "sigfactory/any_value"
require "sigfactory/contracts"
require "sigfactory/interfaces"
require "sigfactory/library_places"

# What a method of Ruby or a library asks of a value goes to the parameter
# that a body hands to it.
class LibraryPlacesTest < Minitest::Test
  Places = Sigfactory::LibraryPlaces

  ROWS = [
    ["::Kernel#keep", 0, [], [], true], ["::Kernel#digest", 0, %w[bytesize], [], false], ["::Kernel#lines_of", 0, %w[each_line], %w[nil], false],
    ["::Kernel#tag", "label", [], [], true], ["::Kernel#either", 0, %w[bytesize size], [], false],
    ["::Kernel#shown", 0, %w[to_s], [], false], ["::Kernel#read_at", 0, ["::String | ::_ToPath"], [], false]
  ].map { |method, place, asks, passes, any| Places::Place.new(method:, place:, asks:, passes:, any:, calls: [], shapes: nil) }

  def places = @places ||= Places.new(ROWS)

  def reached = ->(_, call) { call.name == :both ? ["::Kernel#digest", "::Kernel#either"] : ["::Kernel##{call.name}"] }

  def needs(body) = Sigfactory::Needs.new({ "q.rb" => text(body) }, reached, library: ->(key, place, shapes) { places.at(key, place, shapes) })

  def text(body) = "class Q\n  def m(x, y = nil)\n#{body}\n  end\nend\n"

  def asked(body, reading = :value) = needs(body).of("::Q#m", 0).fetch(reading)

  def takes?(body)
    Sigfactory::AnyValue.new(needs(body).methods, reached, everyone: ->(name) { name == "to_s" }, library: ->(key, place, shapes) { places.at(key, place, shapes) }).takes?("::Q#m", 0)
  end

  # Something in the library may end the run first, so nothing it asks is
  # held to come first.
  def test_what_a_method_of_a_library_asks_is_asked_of_the_parameter
    assert_equal({ "bytesize" => false }, asked("digest(x)"))
    assert_equal({ "bytesize" => false }, asked("digest(x)", :null))
    assert_equal({ "each_line" => false }, asked("lines_of(x)"))
    assert_empty asked("lines_of(x)", :null)
    assert_empty asked("digest(x) if y")
    assert_empty asked("digest(y, x)")
    assert_empty asked("other(x)")
  end

  # A call with a splat or a keyword, or with another number of arguments
  # than the row was seen with, may take a value that the row refuses.
  def test_a_row_holds_for_the_shapes_it_was_seen_with
    row = Places::Place.new(method: "::Kernel#cut", place: 0, asks: %w[to_int], passes: [], any: false, calls: [], shapes: %w[1 2])
    @places = Places.new([row])
    ["cut(x)", "cut(x, 1)"].each { assert_equal ["to_int"], asked(_1).keys, _1 }
    ["cut(x) { 1 }", "cut(x, &y)", "cut(x, 1, 2)", "cut(x, *y)", "cut(x, by: 1)"].each { assert_empty asked(_1), _1 }
  end

  # A way on which the call does not come back, or does not run, asks nothing.
  def test_a_call_that_may_not_come_back
    ["y&.digest(x)", "begin\ndigest(x)\nrescue\nend", "digest(x) rescue nil", "[].each { digest(x) }"].each { assert_empty asked(_1), _1 }
  end

  # A type is said beside the methods that the body calls. With an interface
  # of the library's own in it, the parameter counts with the interfaces.
  def test_a_type_that_a_library_takes
    found = asked("read_at(x)\nx.upcase").keys
    assert_equal ["::String | ::_ToPath", "upcase"], found.sort
    assert_equal ["::String | ::_ToPath"], Sigfactory::Interfaces.taken(found)

    decision = Sigfactory::Interfaces::Decision.new(owner: "Q", method: "m", parameter: "x", asks: found, passes: [], body: "interface", given: [], block: false, path: "q.rb", line: 2, reason: nil, kept: false)
    refute Sigfactory::Interfaces.taken?(decision)
    refute Sigfactory::Interfaces.handed_on?(decision)
    assert Sigfactory::Interfaces.taken?(decision.with(asks: ["::Integer | ::String"]))
  end

  # A call that may reach two methods asks what both ask.
  def test_two_methods_that_may_answer
    assert_equal ["bytesize"], asked("both(x)").keys
  end

  def test_a_place_that_takes_any_value
    assert takes?("keep(x)")
    assert takes?("tag(label: x)")
    assert takes?("keep(x)\nx.to_s")
    # Every object answers all that this one asks for, and the type says it.
    assert takes?("shown(x)")
    assert_includes needs("shown(x)").some("::Q#m", 0).fetch(:value), "to_s"
    refute takes?("tag(name: x)")
    refute takes?("keep(1, x)")
    refute takes?("keep([x])")
    # As a key it is no value of the keyword's.
    refute takes?("tag(x => 1)")
    refute takes?("digest(x)")
    refute takes?("other(x)")
  end

  # A row of every method of a class, for the values of a keyword rest and
  # for a key that has no row of its own.
  def test_the_elements_of_a_class
    row = Places::Place.new(method: "::Builder#*", place: "**", asks: %w[to_s], passes: [], any: true, calls: [], shapes: nil)
    held = Places.new([row, row.with(place: "escape", asks: []), row.with(method: "::Builder#own", asks: %w[to_str], any: false)])
    assert_equal [%w[to_s], %w[to_s], [], %w[to_str]], [["div", "**"], %w[div title], %w[div escape], ["own", "**"]].map { |name, place| held.at("::Builder##{name}", place, nil).asks }
    assert_nil held.at("::Builder#div", 0, nil)
    assert_nil held.at("::Other#div", "**", nil)
  end

  # What some way calls is no need, and it says which interface a value that
  # every object fits has.
  def test_what_some_way_through_a_library_calls
    rows = Places.new([Places::Place.new(method: "::Kernel#show", place: 0, asks: %w[to_s], passes: [], any: true, calls: [], shapes: nil)])
    needs = Sigfactory::Needs.new({ "q.rb" => text("show(x)") }, reached, library: ->(key, place, shapes) { rows.at(key, place, shapes) })
    assert_empty needs.of("::Q#m", 0).fetch(:value)
    assert_equal Set["to_s"], needs.some("::Q#m", 0).fetch(:value)
  end

  def element(body, tag: ["::ActionView::Helpers::TagHelper#tag"], own: [], text: "")
    call = Prism.parse(body).value.statements.body.first
    texts = { "r.rb" => text }
    targets = ->(_, each) { each.name == :tag ? tag : own }
    Sigfactory::Interfaces.elements(targets, texts.merge("q.rb" => body), ->(name) { name == "to_query" }, Sigfactory::Redefined.definitions(texts), Shop.facts.namespaces).call("q.rb", call)
  end

  def test_the_element_that_a_call_on_tag_makes
    builder = "::ActionView::Helpers::TagHelper::TagBuilder"
    assert_equal ["#{builder}#div"], element("tag.div(id: 1)")
    assert_equal ["#{builder}#price_list"], element("tag.price_list")
    assert_equal ["::Own#div"], element("tag.div", own: ["::Own#div"])
    assert_empty element("tag.div", tag: ["::Order#tag"])
    assert_empty element("tag.div", tag: ["::ActionView::Helpers::TagHelper#tag", "::Order#tag"])
    ["tag(:br).div", "order.tag.div", "tag.to_query(1)", "tag.attributes(id: 1)", "tag.content_tag_string(1)", "tag.div(TagBuilder)", "label.div"].each { assert_empty element(_1), _1 }
  end

  # An element that the app's own text writes, and another body for what the
  # builder runs, may ask an attribute for more.
  def test_an_element_that_the_app_writes_itself
    ["view.tag.class.class_eval { def card(title:) = title.name }", "t = tag\ndef t.card(title:) = title.name", "tag.define_singleton_method(:card) { |title:| title.name }",
     "view.tag.class.class_eval { def content_tag_string(_, _, o, *) = o.first.last.name }", "module MoreEscape\n  def unwrapped_html_escape(s) = s.name\nend\nERB::Util.singleton_class.prepend(MoreEscape)"].each { assert_empty element("tag.card(title: 1)", text: _1), _1 }
    ["class Order\n  def card(title:) = title.name\nend", "view.tag.class.class_eval { def other(title:) = title.name }", "assert_select \"card\"", "belongs_to :tag"].each { refute_empty element("tag.card(title: 1)", text: _1), _1 }
  end

  # The helper of a named route hands each argument, and the anchor, to one
  # method of Rails. Its other options may do more, and a helper that the
  # caller does not name is one that something else may answer.
  def test_the_helper_of_a_named_route_takes_the_row_of_rails
    rows = [0, "anchor"].map { |place| Places::Place.new(method: Places::ROUTE, place:, asks: [], passes: [], any: true, calls: [], shapes: nil) }
    places = Places.new(rows, routes: ["::Kernel#order_path"])
    assert_equal [rows[0], rows[0], rows[1], nil, nil], [["order_path", 0], ["order_path", 3], %w[order_path anchor], %w[order_path page], ["brand_path", 0]].map { |name, place| places.at("::Kernel##{name}", place, nil) }
    assert_nil Places.new([], routes: ["::Kernel#order_path"]).at("::Kernel#order_path", 0, nil)
  end

  # Ruby's own rows that take any value, on the Ruby that runs this: an
  # object with no method but an object's own goes through each. The rows
  # that ask for something are held by verification/library_places/.
  def test_rubys_own_rows_that_take_any_value_hold_on_this_ruby
    receivers = { "Hash" => { a: 1 }, "Float" => 1.5, "Integer" => 1, "NilClass" => nil, "TrueClass" => true, "Range" => 1..2, "Regexp" => /a/, "String" => "a", "Symbol" => :a }
    Dir.mktmpdir do |dir|
      File.open(File.join(dir, "out"), "w") do |out|
        Places::RUBY.select(&:any).each do |row|
          asked = [] #: Array[Symbol]
          value = Object.new
          # puts asks whether the value is a list and Regexp#=== whether it is
          # a text, and each takes it where it is not.
          value.define_singleton_method(:respond_to_missing?) { |missing, _| asked << missing; false }
          owner, name = row.method.delete_prefix("::").split(/[#.]/)
          given = row.place == 1 ? [out.path, value] : [value]
          case owner
          when "IO" then row.method.include?(".") ? IO.public_send(name, *given) : out.public_send(name, *given)
          when "Kernel" then capture_io { Kernel.public_send(name, *given) }
          else receivers.fetch(owner).public_send(name, *given)
          end
          assert_empty asked - %i[to_ary to_open to_str], row.method
        end
      end
    end
  end

  # What the last argument of ioctl must be hangs on the command, which no
  # row can say. FIOCLEX takes any argument and closes the file on exec.
  def test_the_argument_of_ioctl_asks_for_nothing
    if RUBY_PLATFORM.include?("linux")
      File.open(__FILE__) { |file| [1, true, false, nil].each { assert_equal 0, file.ioctl(0x5451, _1) } }
    end
    assert_equal [0], Places::RUBY.select { _1.method == "::IO#ioctl" }.map(&:place)
  end

  # A row goes where something outside Ruby wrote the method again, and
  # every row goes where the app was asked about other methods.
  def test_rubys_rows_stand_where_the_app_holds_rubys_methods
    core = Sigfactory::Facts::CorePlaces.new(asked: Places::ASKED, replaced: { "::Hash#key?" => ["Rack::Headers"] })
    left = Places.standing(core, "4.0")
    assert_empty left.select { _1.method == "::Hash#key?" }
    assert_equal Places::RUBY.reject { _1.method == "::Hash#key?" }, left
    assert_empty Places.standing(core.with(asked: "other"), "4.0")
    assert_empty Places.standing(nil, "4.0")
    assert_empty Places.standing(core, "9.9")
  end

  def test_a_contract_says_what_its_gem_asks
    premise = Sigfactory::Contracts::Premise.new(gem: "digest", path: "lib/digest.rb", key: "Digest#of@0", bodies: ["b"], where_loaded: false, where_written: false)
    contract = Sigfactory::Contracts::Contract.new(name: "digest/places", premises: [premise], typed: [], guards: [], assumed: [], places: [ROWS[1]])
    body = Sigfactory::Facts::Body.new(gem: "digest", version: "1.0", path: "lib/digest.rb", key: "Digest#of@0", digest: "b", state: "active", detail: nil)
    assert_equal [ROWS[1]], Sigfactory::Contracts.places([contract], [body])
    assert_empty Sigfactory::Contracts.places([contract], [body.with(digest: "c")])
    assert_empty Sigfactory::Contracts.places([contract], nil)

    text = Sigfactory::Contracts.dump([contract])
    assert_equal [ROWS[1]], Sigfactory::Contracts.read(text).flat_map(&:places)
    broken = Sigfactory::Contracts.dump([contract.with(places: [ROWS[2].with(any: true)])])
    assert_match(/takes any value/, assert_raises(Sigfactory::Contracts::Invalid) { Sigfactory::Contracts.read(broken) }.message)
  end

  # Interfaces.taken tells a type among the asks by how it begins, and a
  # literal at the front (`0 | ::Integer`) made it the name of a method that
  # no value has.
  def test_each_ask_of_the_table_is_a_type_that_the_interfaces_read_or_a_name
    rows = JSON.parse(File.read(File.expand_path("../lib/sigfactory/ruby_places.json", __dir__), encoding: "UTF-8")).fetch("places")
    asks = rows.flat_map { _1.fetch("asks") }.uniq
    types = Sigfactory::Interfaces.taken(asks)
    refute_empty types
    types.each { assert RBS::Parser.parse_type(_1), _1 }
    assert_empty((asks - types).grep_v(/\A(?:[a-z_]\w*[?!=]?|[-+*\/%<>=~!&|^\[\]]+@?)\z/))
  end
end
