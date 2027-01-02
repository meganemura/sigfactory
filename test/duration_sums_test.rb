# frozen_string_literal: true

require "test_helper"

# Which defs a sum with a length of time holds, and which refusals of the
# checker stand only on such a sum.
class DurationSumsTest < Minitest::Test
  Sums = Sigfactory::DurationSums
  LENGTH = "::ActiveSupport::Duration"

  def call(name, on, type, reached: [], line: 2) = Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: "typed", receiver: "v", receiver_type: on, reached:, arguments: type ? [["w", type]] : [], keywords: {}, spread: nil)

  def held?(calls, body: "v + w", dated: Set.new, timed: true, given: Set.new)
    found = Sums.scan("def ask(v, w)\n  #{body}\nend\n\ndef other = 1\n", calls, dated, timed:, library: ->(name) { %w[Integer Date Range Array Net::HTTP].include?(name) }, given:)
    refute found.defs.key?(5)
    found.defs.key?(1)
  end

  def test_a_length_handed_to_ruby
    assert held?([call("*", "::Integer", LENGTH, reached: ["::Integer#*"])], body: "v * w")
    assert held?([call("*", "::Integer", "(::Integer | #{LENGTH})")], body: "v * w")
    refute held?([call("pack", "::Crate", LENGTH, reached: ["::Crate#pack"])], body: "v.pack(w)")
    refute held?([call("<", "::Integer", LENGTH, reached: ["::Integer#<"])], body: "v < w")
    refute held?([call("+", "::Integer", "::Integer", reached: ["::Integer#+"])])
  end

  def test_a_value_with_no_type_added_to_a_date
    assert held?([call("+", "::Date", "untyped", reached: ["::Date#+"])])
    refute held?([call("+", "::Date", "untyped", reached: ["::Date#+"])], timed: false)
    refute held?([call("+", "::Date", "::Integer", reached: ["::Date#+"])])
    refute held?([call("+", "::Time", "untyped", reached: ["::Time#+"])])
    assert held?([call("step", "::Range[::Date]", "untyped", reached: ["::Range#step"])], body: "v.step(w)")
    refute held?([call("step", "::Range[::Integer]", "untyped", reached: ["::Range#step"])], body: "v.step(w)")
    assert held?([call("sum", "::Array[untyped]", "::Date", reached: ["::Enumerable#sum"])], body: "v.sum(w)")
  end

  # The lines that hold a value where `now + 1.hour` stands on the line.
  def lines_of(text, line)
    Sums.scan(text, [call("+", "::Time", LENGTH, reached: ["::Time#+"], line:)], Set.new, timed: true, library: ->(name) { name == "Time" }).lines.sort
  end

  def test_a_statement_of_a_class_body_hands_a_value_to_what_stands_around_it
    text = "class CartTest\n  test \"a\" do\n    Clock.stub(:now, now + 1.hour) do\n      cart.ship(user)\n    end\n    cart.pack(user)\n  end\n  test \"b\" do\n    cart.ship(user)\n  end\nend\n"
    assert_equal [2, 3], lines_of(text, 3)
    given = text.sub("Clock.stub(:now, now + 1.hour) do", "Clock.at(now + 1.hour) do |time|")
    assert_equal [2, 3, 4, 6], lines_of(given, 3)
    kept = text.sub("cart.pack(user)", "at = now + 1.hour")
    assert_equal [2, 3, 4, 6], lines_of(kept, 6)
    written = text.sub("cart.pack(user)", "@at = Cart.at(\n      user,\n      now + 1.hour).then_ship(user)")
    assert_equal [2, 6, 7, 8], lines_of(written, 8)
    # A list keeps the value for a statement that comes later.
    ["@days << now + 1.hour", "days.push(now + 1.hour)", "DAYS[0] = now + 1.hour"].each { assert_equal [2, 3, 4, 6, 8, 9], lines_of(text.sub("cart.pack(user)", _1), 6), _1 }
    assert_equal [2, 6], lines_of(text.sub("cart.pack(user)", "@cart.update!(at: now + 1.hour)"), 6)
  end

  # A local that ends with the test takes the value nowhere else, unless the
  # test hands it to an object that stays.
  def test_a_local_of_a_block_holds_the_statement_alone
    text = "class CartTest\n  setup do\n    @cart = Cart.new\n  end\n  test \"a\" do\n    day = now + 1.hour\n    cart.pack(user)\n  end\n  test \"b\" do\n    cart.ship(user)\n  end\nend\n"
    ["assert_equal day, cart.day", "@cart.update!(day: day)", "@day = day", "user.name.start_with?(\"a\")", "cart.pack(user)",
     "body = cart.pack(user); Order.find_by(note: body[:note])", "Cart.ship(day)", "Cart.find_by(day: day).ship(day)", "[day].map(&:to_s)", "Cart.find(1).public_send(:ship, day)", "one, two = day, 1", "[1, 2].each { |each| days.push(each) }"].each do |line|
      assert_empty lines_of(text.sub("cart.pack(user)", line), 6) & [2, 3, 9, 10], line
    end
    ["@days << day", "days.push(day)", "DAYS[0] = day", "@days.concat([day])", "one = @days; one << day", "@days.each { |each| each << day }", "@days.each { _1 << day }",
     "@days.each { it << day }", "@cart.day += day", "@days[0] ||= day", "@cart&.add(day: day)", "@days.first[0] = day",
     "one = { at: day }; two = one.to_a; @days.concat(two)", "one, two = [1, day]; days.push(two)", "[day].each { |each| days.push(each) }", "[day].each { days.push(_1) }", "[day].each { days.push(it) }",
     "for one in [day] do days.push(one) end", "case { at: day }; in { at: one } then days.push(one) end", "one ||= day; days.push(one)", "day.then { |one| two = one }; days.push(day)",
     "keep = ->(one) { @days << one }; keep.call(day)", "HOLD.day, _ = day, 1", "DAYS[0], _ = day, 1", "DAYS.map! { day }", "@days.map! { day }", "@days.fill { day }", "@rows.merge!(other) { day }",
     "@rows.transform_values! { day }", "@days.sort_by! { day }", "[day].each(&DAYS.method(:<<))", "day.then(&@days.method(:push))", "Cart.days << day", "Shop::Cart.list.push(day)", "Cart.const_get(:DAYS) << day",
     "Cart.days.public_send(:<<, day)", "Cart.days.method(:push).call(day)", "Cart.find(1).days.replace([day])", "Cart.day = day", "Cart.rows[:at] = day", "Cart.rows.store(:at, day)"].each do |line|
      assert_operator Set[2, 3], :subset?, lines_of(text.sub("cart.pack(user)", line), 6).to_set, line
    end
    assert_operator Set[2, 3], :subset?, lines_of(text.sub("cart.pack(user)", "one = @days; one << now + 1.hour"), 7).to_set
    outer = text.sub("  setup do\n", "  day = nil; setup do\n")
    assert_operator Set[2, 3], :subset?, lines_of(outer, 6).to_set
  end

  # A name that stands as a key is the name of a reader, and not its value.
  def test_a_key_hands_nothing_to_what_it_is_looked_up_in
    text = "class CartTest\n  setup do\n    @cart = Cart.new\n  end\n  test \"a\" do\n    LINE\n  end\nend\n"
    lines = ->(line) { Sums.scan(text.sub("LINE", line), [], Set.new, timed: true, library: ->(_) { true }, given: Set["wait"]).lines.to_a }
    ["assert_equal 1, response.body[\"wait\"]", "one = response.body; assert_equal 1, one[\"wait\"]", "@cart.fetch(:wait)", "ROWS.dig(\"wait\")"].each { assert_empty lines.(_1) & [2, 3], _1 }
    ["@cart.add(row[\"wait\"])", "@cart.fetch(:wait) { 1 }", "@cart[:at] = row[\"wait\"]", "@rows.map!(&:wait)", "@cart.push(:wait)", "@cart[row[:wait]]"].each { assert_includes lines.(_1), 3, _1 }
  end

  # The checker gives no call for `v += w`.
  def test_a_write_that_adds
    assert held?([], body: "v += w", dated: Set[2])
    refute held?([], body: "v += w")
    refute held?([], body: "v += 1", dated: Set[2])
    refute held?([], body: "v -= w", dated: Set[2])
    refute held?([], body: "v += w", dated: Set[2], timed: false)
    assert held?([call("today", "singleton(::Date)", nil, line: 9)], body: "v[:at] += w")
    refute held?([], body: "v[:at] += w")
  end

  def runs?(message, calls, text: "\nv + w\n", column: 4, times: true)
    diagnostic = Sigfactory::Diagnostic.new(path: "a.rb", line: 2, column:, severity: "error", id: "Ruby::X", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sums.speaks?(diagnostic) && Sums.runs?(diagnostic, calls, text, library: ->(name) { %w[Net::HTTP Array Timeout Math].include?(name) }, times:)
  end

  def passed(type, as = "::Numeric") = "Cannot pass a value of type `#{type}` as an argument of type `#{as}`"
  def refused(name, on) = "Cannot find compatible overloading of method `#{name}` of type `#{on}`"

  def test_a_block_that_a_length_bounds
    refute held?([call("timeout", "singleton(::Timeout)", LENGTH, reached: ["::Timeout.timeout"])], body: "Timeout.timeout(w) { v }")
    assert held?([call("timeout", "::Net::HTTP", LENGTH, reached: ["::Net::HTTP#timeout"])], body: "v.timeout(w)")
  end

  # The write is the Duration, as the checker says. The reader is what gives
  # one where the signature says a number, wherever it is written.
  def test_a_write_and_a_call_with_no_type
    refute held?([call("open_timeout=", "::Net::HTTP", LENGTH, reached: ["::Net::HTTP#open_timeout="])], body: "v.open_timeout = w")
    refute held?([call("clamp", "untyped", LENGTH)], body: "v.clamp(w)")
    read = Set["open_timeout"]
    ["v.open_timeout", "[v].map(&:open_timeout).first", "v.then(&:open_timeout)", "v.open_timeout ||= 1", "v.select(:open_timeout)", "v.method(\"open_timeout\").call"].each { assert held?([], body: _1, given: read), _1 }
    ["v.open_timeout = w", "v.start(open_timeout: w)", "v.read_timeout"].each { refute held?([], body: _1, given: read), _1 }
    assert_equal({ 2 => true }, Sums.scan("class Line\n def open_timeout = super\nend\n", [], Set.new, timed: true, library: ->(_) { true }, given: read).defs.transform_values { true })
  end

  def test_a_column_that_casts_what_it_is_given_gives_no_length
    row = ->(reached, on: "::Line") { call("port", on, nil, reached:, line: 2) }
    held = ->(rows, body = "v.port", columns: Set["::Line#port"]) do
      Sums.scan("def ask(v, w)\n  #{body}\nend\n", rows, Set.new, timed: true, library: ->(_) { false }, given: Set["port"], columns:).defs.any?
    end
    refute held.([row.(["::Line#port"])])
    assert held.([row.(["::Line#port"])], columns: Set.new)
    assert held.([row.(["::Net::HTTP#port"])])
    # A value of either class, two calls on one line, and one that no row shows.
    assert held.([row.(["::Line#port", "::Net::HTTP#port"])])
    assert held.([row.(["::Line#port"]), row.(["::Net::HTTP#port"])], "v.port + w.port")
    assert held.([])
    assert held.([row.(["::Line#port"])], "v.port; w.map(&:port)")

    attribute = ->(name, type, reads) { Sigfactory::Facts::Attribute.new(name:, null: true, reads:, writes: nil, type:, untyped: nil) }
    model = Shop.facts.models.find { _1.name == "Order" }
    text = "ActiveModel::Type::String"
    one = model.with(attributes: [attribute.("port", text, "::String"), attribute.("size", "ActiveModel::Type::Integer", "::Integer"), attribute.("moved", text, "::String"), attribute.("total_cents", text, nil),
                                  attribute.("due", "ActiveRecord::Type::Date", "::Date"), attribute.("kind", "ActiveRecord::Enum::EnumType", "\"a\" | \"b\""), attribute.("wait", "ActiveRecord::Type::Interval", "::String")],
                     virtual_attributes: [], replaced: { "moved" => "Moves" })
    assert_equal Set[*["", "::_Record", "::_Unsaved"].flat_map { ["::Order#{_1}#port", "::Order#{_1}#size"] }], Sums.columns(Shop.facts.with(models: [one]))
    # A method of the app's by the same name may stand ahead.
    own = Shop.facts.namespaces.flat_map(&:defined_methods).reject(&:singleton).first.name
    assert_empty Sums.columns(Shop.facts.with(models: [one.with(attributes: [attribute.(own, text, "::String")])]))
  end

  def test_the_readers_that_give_a_length
    given = ->(calls, text = "") { Sums.given(calls, { "a.rb" => text }, library: ->(name) { name == "Net::HTTP" }).to_a }
    write = call("open_timeout=", "::Net::HTTP", LENGTH, reached: ["::Net::HTTP#open_timeout="])
    assert_equal ["open_timeout"], given.([write])
    assert_equal ["open_timeout"], given.([call("open_timeout=", "untyped", LENGTH)])
    assert_empty given.([call("open_timeout=", "::Net::HTTP", "::Integer", reached: ["::Net::HTTP#open_timeout="])])
    assert_empty given.([call("open_timeout=", "::Crate", LENGTH, reached: ["::Crate#open_timeout="])])
    assert_equal %w[port], given.([], "v.port, rest = 1.hour, 2")
    assert_equal %w[port], given.([], "v.port, v.host = 1.hour, 2")
    assert_equal %w[port], given.([], "v.port, v.host = 1.hour, name")
    assert_equal %w[port host], given.([], "name = 1.hour\nv.port, v.host = 1.hour, name")
    assert_equal %w[port host], given.([], "v.port, v.host = *lengths, 1.hour")
    assert_empty given.([], "v.version, v.start = 2, 1.minute.ago")
    assert_empty given.([], "v.port, rest = 1, 2")
    # The value may stand on another line, or under a name.
    assert_equal %w[port], given.([], "v.port, rest =\n  1.hour,\n  2")
    assert_equal %w[port], given.([], "wait = 1.hour\nother = wait\nv.port, rest = other, 2")
    assert_equal %w[port], given.([], "def wait = 1.hour\nv.port, rest = wait, 2")
    assert_empty given.([], "1.hour\nself.port, self.host = name.split(\":\")")
    # An addition, a loop, and a send give the checker no call of the writer.
    assert_equal %w[port], given.([], "v.port += 1.hour")
    assert_equal %w[port], given.([], "v.port ||= 1.hour")
    assert_empty given.([], "1.hour\nv.port += 1")
    assert_empty given.([], "1.hour\nv.port += other")
    assert_equal %w[port], given.([], "for v.port in [1.hour] do v.start end")
    assert_equal %w[port], given.([], "v.public_send(:port=, 1.hour)")
    # The value, not what stands in it.
    [
      "x ? 1.hour : 2", "x && 1.hour", "x || 1.hour", "(x; 1.hour)", "[1, 1.hour].max", "x.fetch(:a, 1.hour)", "x.fetch(:a) { 1.hour }", "x.then { next 1.hour if _1; 2 }", "[1.hour].first",
      "case x when 1 then 1.hour end", "begin; x; rescue; 1.hour end", "[5].map(&:minutes).first", "Time.now - 1.hour", "OpenStruct.new(a: 1.hour).a", "ActiveSupport::Duration.build(1)", "wait * 2"
    ].each { assert_equal %w[port], given.([], "def wait\n  return 1.hour if a\n  2\nend\nv.port ||= #{_1}"), _1 }
    [
      "1.hour ? 1 : 2", "1.hour && 2", "(1.hour; 2)", "1.hour > x", '"#{1.hour}"', "1.hour.to_i", "1.hour.ago", "Crate.new(name)", "x.fetch(:a, expires_in: 1.hour) { 2 }", "list[wait]", "waits", "x.wait?",
      "if 1.hour then 2 end", "begin; 2; ensure 1.hour end"
    ].each { assert_empty given.([], "def wait\n  return 1.hour if a\n  2\nend\nv.port ||= #{_1}"), _1 }
    assert_equal %w[port], given.([], "[1.hour].each { |wait| v.port ||= wait }")
    assert_equal %w[port], given.([], "1.hour.then { v.port ||= _1 }")
    # A local is that of its def.
    assert_empty given.([], "def a\n  wait = 1.hour\nend\ndef b(wait) = v.port ||= wait")
    assert_equal %w[port], given.([], "def a\n  wait = 1.hour\n  tap { v.port ||= wait }\nend")
    assert_equal %w[port], given.([], "a, wait = 2, 1.hour\nv.port ||= wait")
    assert_equal %w[port], Sums.given([], { "a.rb" => "WAIT = 1.hour", "b.rb" => "def wait = Line::WAIT", "c.rb" => "v.port ||= wait" }, library: ->(_) { false }).to_a
    assert_empty given.([], "v.public_send(:port=, 1)\n1.hour")
    assert_equal %w[port], given.([call("bump", "::Line", LENGTH, reached: ["::Line#bump"])], "class Line\n  def bump(by)\n    v.port += by\n  end\nend")
    ["alias limit open_timeout\nalias wait limit", "alias_method :limit, :open_timeout\nalias_method \"wait\", \"limit\""].each { assert_equal %w[open_timeout limit wait], given.([write], _1) }
    assert_equal %w[open_timeout http_open_timeout], given.([write], "delegate :port, :open_timeout, to: :http, prefix: true")
    assert_equal %w[open_timeout net_open_timeout], given.([write], "delegate :open_timeout, to: :http, prefix: :net")
    assert_equal %w[open_timeout], given.([write], "delegate :open_timeout, to: :http")
  end

  # What the text does not show to be a length may still be one: only a
  # number, a string, or nothing at all shows that the value is none.
  def test_a_write_that_no_call_shows_counts_for_the_numbers_of_a_library
    given = ->(text) { Sums.given([], { "a.rb" => text }, library: ->(_) { true }, numbers: Set["port"]).to_a }
    ["span.length", "span.until", "list.first", "wait", "@wait", "yield", "send(:wait)", "opts[:wait]", "Wait::LONG", "wait || 2", "b.call"].each do |value|
      assert_equal %w[port], given.("v.port, rest = #{value}, 2"), value
      assert_equal %w[port], given.("v.port ||= #{value}"), value
      assert_equal %w[port], given.("v.public_send(:port=, #{value})"), value
      assert_equal %w[port], given.("v&.port += #{value}"), value
      assert_empty given.("v.host, rest = #{value}, 2"), value
    end
    ["untyped", "::Array[untyped]", "::Object", "top", "(::Integer | untyped)"].each do |type|
      asked = ->(on, reached, name = "port") { Sums.given([call("#{name}=", on, type, reached:)], {}, library: ->(owner) { owner == "Net::HTTP" }, numbers: Set["port"]).to_a }
      assert_equal %w[port], asked.("::Net::HTTP", ["::Net::HTTP#port="]), type
      assert_equal %w[port], asked.("untyped", []), type
      assert_empty asked.("::Crate", ["::Crate#port="]), type
      assert_empty asked.("::Net::HTTP", ["::Net::HTTP#host="], "host"), type
    end
    assert_empty Sums.given([call("port=", "untyped", "::Integer", reached: [])], {}, library: ->(_) { true }, numbers: Set["port"])
    ["rest, v.port = pair", "v.port, rest = *pair", "for v.port in list do v.start end", "(v.port, a), b = pair", "a, *v.port = pair"].each { assert_equal %w[port], given.(_1), _1 }
    ["v.port, rest = 1, wait", "v.port ||= 2", "v.port, rest = nil, wait", "v.port", "v.port == wait", "rest, v.port = [wait]"].each { assert_empty given.(_1), _1 }
  end

  def test_a_refused_number_that_a_length_gives
    number = "(::Float | ::Integer)"
    assert runs?(passed(LENGTH, number), [call("open_timeout=", "::Net::HTTP", LENGTH)])
    assert runs?(passed(LENGTH, "::int"), [call("first", "::Array[::Integer]", LENGTH)])
    assert runs?(passed(LENGTH, "S(76)"), [call("timeout", "singleton(::Timeout)", LENGTH)])
    refute runs?(passed(LENGTH, "S(76)"), [call("other", "singleton(::Timeout)", LENGTH)])
    refute runs?(passed(LENGTH, "::Float"), [call("sqrt", "singleton(::Math)", LENGTH)])
    refute runs?(passed(LENGTH, "(::Integer | ::String)"), [call("first", "::Array[::Integer]", LENGTH)])
    refute runs?(passed(LENGTH, "::Integer"), [call("gcd", "::Integer", LENGTH)])
    refute runs?(passed(LENGTH, "::Integer"), [call("wait", "::Crate", LENGTH)])
    refute runs?(passed(LENGTH, number), [])
  end

  def test_a_refused_sum_that_runs
    assert runs?(passed(LENGTH), [call("+", "::Time", LENGTH)])
    assert runs?(passed("(::Integer | #{LENGTH})", "(::Numeric & ::_ToR)"), [call("+", "::Date", "(::Integer | #{LENGTH})")])
    assert runs?(refused("*", "::Integer"), [call("*", "::Integer", LENGTH)])
    assert runs?(refused("-", "::Time"), [call("-", "::Time", LENGTH), call("-", "untyped", "::Integer")])
    assert runs?(refused("/", "(::Integer | ::Float)"), [call("/", "(::Integer | ::Float)", LENGTH)])
  end

  ZONED = "::ActiveSupport::TimeWithZone"

  def test_a_time_beside_a_time_of_another_class
    assert runs?(refused("-", "::Time"), [call("-", "::Time", ZONED)])
    assert runs?(refused("-", "::Time"), [call("-", "::Time", LENGTH), call("-", "::Time", "(::DateTime | ::Time)")])
    %w[< <= > >=].each { assert runs?(passed(ZONED, "::Time"), [call(_1, "::Time", ZONED)]), _1 }
    assert runs?(passed("::DateTime", "::Time"), [call("<", "::Time", "::DateTime")])
    assert runs?(passed(LENGTH), [call("<", "::Integer", LENGTH)])
    assert runs?(passed(LENGTH), [call(">", "(::Float | ::Rational)", LENGTH)])
    assert runs?(passed(LENGTH, "(::real | ::BigDecimal)"), [call("<=", "::BigDecimal", LENGTH)])
  end

  def test_a_time_beside_another_value
    refute runs?(refused("-", "::Time"), [call("-", "::Time", ZONED)], times: false)
    refute runs?(refused("-", "::Time"), [call("-", "::Time", "(#{ZONED} | nil)")])
    refute runs?(refused("-", "::Time"), [call("-", "::Time", "::Date")])
    refute runs?(refused("-", "::Time"), [call("-", "::Time", ZONED), call("-", "::Time", "::String")])
    refute runs?(refused("+", "::Time"), [call("+", "::Time", ZONED)])
    refute runs?(passed(ZONED, "::Time"), [call("wait", "::Crate", ZONED)])
    refute runs?(passed("::Date", "::Time"), [call("<", "::Time", "::Date")])
    refute runs?(passed("(#{ZONED} | nil)", "::Time"), [call("<", "::Time", "(#{ZONED} | nil)")])
    refute runs?(passed(ZONED, "::Time"), [])
    refute runs?(passed(LENGTH), [call("<", "::String", LENGTH)])
    refute runs?(passed("::String", "(::real | ::BigDecimal)"), [call("<=", "::BigDecimal", "::String")])
  end

  def test_a_refused_call_that_raises
    refute runs?(passed("(#{LENGTH} | nil)"), [call("+", "::Date", "(#{LENGTH} | nil)")])
    refute runs?(passed("::String"), [call("+", "::Date", "::String")])
    refute runs?(passed(LENGTH), [call("sqrt", "singleton(::Math)", LENGTH)])
    refute runs?(passed(LENGTH, "::Integer"), [call("+", "::Time", LENGTH)])
    refute runs?(passed(LENGTH), [])
    refute runs?(refused("divmod", "::Integer"), [call("divmod", "::Integer", LENGTH)])
    refute runs?(refused("-", "::Time"), [call("-", "::Time", "::String")])
    refute runs?(refused("-", "::Time"), [call("-", "::Time", LENGTH), call("-", "::Time", "::String")])
    refute runs?(refused("+", "::String"), [call("+", "::String", LENGTH)])
  end

  def test_a_refused_write
    minutes = call("minutes", "::Integer", nil, reached: ["::Numeric#minutes"])
    assert runs?(refused("*", "::Integer"), [minutes], text: "\nv *= 5.minutes\n", column: 5)
    assert runs?(passed(LENGTH), [minutes], text: "\nv += 5.minutes\n", column: 5)
    refute runs?(refused("*", "::Integer"), [call("minutes", "::Crate", nil, reached: ["::Crate#minutes"])], text: "\nv *= w.minutes\n", column: 5)
    refute runs?(refused("*", "::Integer"), [], text: "\nv *= w\n", column: 5)
    refute runs?(passed("::String"), [], text: "\nv += w\n", column: 5)
  end
end
