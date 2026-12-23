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
  ].map { |method, place, asks, passes, any| Places::Place.new(method:, place:, asks:, passes:, any:, shapes: nil) }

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
    row = Places::Place.new(method: "::Kernel#cut", place: 0, asks: %w[to_int], passes: [], any: false, shapes: %w[1 2])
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

    decision = Sigfactory::Interfaces::Decision.new(owner: "Q", method: "m", parameter: "x", asks: found, passes: [], body: "interface", given: [], block: false, path: "q.rb", line: 2, reason: nil)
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
    refute takes?("digest(x)")
    refute takes?("other(x)")
  end

  # The helper of a named route hands each argument, and the anchor, to one
  # method of Rails. Its other options may do more, and a helper that the
  # caller does not name is one that something else may answer.
  def test_the_helper_of_a_named_route_takes_the_row_of_rails
    rows = [0, "anchor"].map { |place| Places::Place.new(method: Places::ROUTE, place:, asks: [], passes: [], any: true, shapes: nil) }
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
    broken = text.sub('"any": false', '"any": true')
    assert_match(/either takes any value or asks for something/, assert_raises(Sigfactory::Contracts::Invalid) { Sigfactory::Contracts.read(broken) }.message)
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
