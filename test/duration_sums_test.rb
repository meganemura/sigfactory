# frozen_string_literal: true

require "test_helper"

# Which defs a sum with a length of time holds, and which refusals of the
# checker stand only on such a sum.
class DurationSumsTest < Minitest::Test
  Sums = Sigfactory::DurationSums
  LENGTH = "::ActiveSupport::Duration"

  def call(name, on, type, reached: [], line: 2) = Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: "typed", receiver: "v", receiver_type: on, reached:, arguments: type ? [["w", type]] : [], keywords: {}, spread: nil)

  def held?(calls, body: "v + w", dated: Set.new, timed: true, read: nil)
    found = Sums.scan("def ask(v, w)\n  #{body}\nend\n\ndef other = 1\n", calls, dated, timed:, library: ->(name) { %w[Integer Date Range Array Net::HTTP].include?(name) }, read:)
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

  # A reader of the name would give the Duration where the signature says a number.
  def test_a_write_and_a_call_with_no_type
    write = call("open_timeout=", "::Net::HTTP", LENGTH, reached: ["::Net::HTTP#open_timeout="])
    refute held?([write], body: "v.open_timeout = w", read: Set["open_timeout="])
    assert held?([write], body: "v.open_timeout = w", read: Set["open_timeout"])
    assert held?([write], body: "v.open_timeout = w")
    refute held?([call("write", "untyped", LENGTH)], body: "v.write(w)")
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
