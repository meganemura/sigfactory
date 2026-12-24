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
    assert_equal [2, 3, 4, 6, 8, 9], lines_of(given, 3)
    kept = text.sub("cart.pack(user)", "at = now + 1.hour")
    assert_equal [2, 3, 4, 6, 8, 9], lines_of(kept, 6)
    written = text.sub("cart.pack(user)", "@at = Cart.at(\n      user,\n      now + 1.hour).then_ship(user)")
    assert_equal [2, 6, 7, 8], lines_of(written, 8)
    # A list keeps the value for a statement that comes later.
    ["@days << now + 1.hour", "days.push(now + 1.hour)", "DAYS[0] = now + 1.hour"].each { assert_equal [2, 3, 4, 6, 8, 9], lines_of(text.sub("cart.pack(user)", _1), 6), _1 }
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

  def runs?(message, calls, text: "\nv + w\n", column: 4)
    diagnostic = Sigfactory::Diagnostic.new(path: "a.rb", line: 2, column:, severity: "error", id: "Ruby::X", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sums.speaks?(diagnostic) && Sums.runs?(diagnostic, calls, text, library: ->(name) { %w[Net::HTTP Array Timeout Math].include?(name) })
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

  def test_a_read_of_the_app_s_own_method_shows_no_length_that_a_library_s_reader_is_given
    read = Set["port"]
    text = "def ask(v, w)\n  v.port + w.port\nend\n"
    lines = ->(calls, given: read, forwarded: Set.new) { Sums.scan(text, calls, Set.new, timed: true, library: ->(name) { name == "Net::HTTP" }, given:, forwarded:).lines.to_a }
    own = call("port", "::Line", nil, reached: ["::Line#port"], line: 2)
    theirs = call("port", "::Net::HTTP", nil, reached: ["::Net::HTTP#port"], line: 2)
    unknown = call("port", "untyped", nil, line: 2)

    assert_empty lines.([own])
    assert_empty lines.([own, unknown])
    refute_empty lines.([theirs])
    refute_empty lines.([own, theirs])
    # A receiver whose class is known and that answers no such name.
    refute_empty lines.([own, call("port", "::Line", nil, line: 2)])
    # No row, a method that hands a library's value on, or nobody who says.
    refute_empty lines.([])
    refute_empty lines.([own], forwarded: read)
    refute_empty lines.([own], forwarded: nil)
  end

  def test_the_readers_that_a_method_of_the_app_s_hands_on
    forwarded = ->(text) { Sums.forwarded(Set["port", "host"], { "a.rb" => text }).to_a }

    assert_equal ["port"], forwarded.("delegate :port, :name, to: :http")
    assert_equal ["port"], forwarded.("def_delegators :@http, :port")
    assert_equal ["port"], forwarded.("alias port open_timeout")
    assert_equal ["port"], forwarded.("alias_method :port, :open_timeout")
    assert_equal ["host"], forwarded.("delegate(*%w[host], to: :http)")
    assert_empty forwarded.("attr_accessor :port\nalias other port\ndelegate :name, to: :http")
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
    assert_equal %w[port host], given.([], "v.port, v.host = 1.hour, name")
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
    assert_empty given.([], "v.public_send(:port=, 1)\n1.hour")
    assert_equal %w[port], given.([call("bump", "::Line", LENGTH, reached: ["::Line#bump"])], "class Line\n  def bump(by)\n    v.port += by\n  end\nend")
    ["alias limit open_timeout\nalias wait limit", "alias_method :limit, :open_timeout\nalias_method \"wait\", \"limit\""].each { assert_equal %w[open_timeout limit wait], given.([write], _1) }
    assert_equal %w[open_timeout http_open_timeout], given.([write], "delegate :port, :open_timeout, to: :http, prefix: true")
    assert_equal %w[open_timeout net_open_timeout], given.([write], "delegate :open_timeout, to: :http, prefix: :net")
    assert_equal %w[open_timeout], given.([write], "delegate :open_timeout, to: :http")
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
