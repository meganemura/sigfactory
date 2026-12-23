# frozen_string_literal: true

require "test_helper"
require "sigfactory/any_value"
require "sigfactory/needs"
require "sigfactory/rests"

# What a body asks of each value of a rest: the loops over it, what a splat
# hands on, and the reads that leave nothing known.
class RestsTest < Minitest::Test
  Rests = Sigfactory::Rests
  EVERYONE = Object.new.public_methods.map(&:to_s)

  def read(source, reached, listed: ->(_) { false }, others: [])
    targets = ->(_, call) { reached.fetch(call.name, []) }
    needs = Sigfactory::Needs.new({ "q.rb" => source }, targets, listed:, others:)
    any = Sigfactory::AnyValue.new(needs.methods, targets, everyone: ->(name) { EVERYONE.include?(name) }, landed: ->(*spot) { needs.landed(*spot) }, listed:, uses: ->(*spot) { needs.uses(*spot) })
    [needs, any]
  end

  def asks(body, parameters: "y, *list", place: "*", reached: {}, more: "", **app)
    needs, = read("class Q\n  def m(#{parameters})\n#{body}\n  end\n#{more}\nend\n", reached, **app)
    needs.of("::Q#m", place).fetch(:value).keys.sort
  end

  def takes?(body, parameters: "y, *list", place: "*", reached: {}, more: "", **app)
    read("class Q\n  def m(#{parameters})\n#{body}\n  end\n#{more}\nend\n", reached, **app).last.takes?("::Q#m", place)
  end

  # Whether a value with no method but an object's own gets through.
  def runs?(body, value)
    Class.new { class_eval("def m(y, *list)\n#{body}\nend", __FILE__, __LINE__) }.new.m([1, 2], value)
    true
  rescue NoMethodError
    false
  end

  ASKED = [
    "list.each { |x| x.name }", "list.each { |x| x.name if x.name }\n1", "list.map { |x| x.name }", "list.map(&:name)", "list.each { _1.name }", "list.each_with_index { |x, i| x.name }", "list.sort_by { |x| x.name }",
    "list.select { |x| next 1 if x.name\n2 }", "z = list.map { |x| x.name }\nz", "list.size\nlist.each { |x| y.each { 1 }\nx.name }", "list.reject { |x| y ? x.name : x.name.to_s }",
    "if y\n  list.each { |x| x.name }\nelse\n  list.map(&:name)\nend"
  ].freeze

  # Each has a run that ends with a value that has no name.
  SILENT = [
    "list", "list.each { |x| x.name if y.nil? }", "list.each { |x, z| x.to_s }", "list.each { |x| break }", "list.each { |x| next if y\nx.name }", "list.each { |x| return if y\nx.name }", "list.uniq { |x| x.name }",
    "list.each { |x| x = \"\"\nx.size }", "list.shift\nlist.each { |x| x.name }", "list.clear\nlist.map(&:name)", "z = list\nz.clear\nlist.map(&:name)", "list = []\nlist.map(&:name)", "(z = list.each { 1 }).clear\nlist.map(&:name)",
    "list.map(&:name) if y.nil?", "list.map(&:name) rescue 1", "y.each { list.clear }\nlist.map(&:name)", "y.clear\ny.each { list.map(&:name) }", "-> { list.map(&:name) }", "list.find { |x| x.nil? || x.to_s }",
    "binding.local_variable_get(:list).clear\nlist.map(&:name)"
  ].freeze

  def test_what_a_loop_asks_is_asked_of_every_value
    assert_equal ASKED, ASKED.select { asks(_1) == ["name"] }
    assert_equal [], ASKED.select { |body| runs?(body, Object.new) }
  end

  def test_a_value_that_gets_through_is_asked_nothing
    assert_equal [], SILENT.select { asks(_1).include?("name") }
    assert_equal SILENT, SILENT.select { |body| runs?(body, Object.new) }
  end

  # The rule stands on what Ruby's own iterators do: each runs its block for
  # each element, for a list of any length, and leaves the list as it was.
  def test_the_iterators_run_the_block_for_every_element
    Rests::EACH.each do |name|
      [[], [3], [3, 1, 2], [2, 2]].each do |list|
        seen = []
        held = list.dup
        answer = held.public_send(name) { |x| (seen << x) && x }
        assert_equal list.sort, seen.sort, "#{name} #{list}"
        assert_equal list, held
        assert_equal Rests::SAME.include?(name), answer.equal?(held), name.to_s
      end
    end
  end

  def test_a_rest_that_is_never_read_takes_any_value
    [["1", "*"], ["1", "**"], ["raise y", "*list"], ["y.name", "y, *"], ["y.name", "y, **opts"]].each do |body, parameters|
      place = parameters.include?("**") ? "**" : "*"
      assert takes?(body, parameters:, place:), "#{parameters} #{body}"
    end
    # Each of them reads it, with no name to see in most.
    [["super", "*"], ["super", "*list"], ["foo(*)", "*"], ["foo(**)", "**"], ["foo(...)", "..."], ["super", "..."], ["eval('list')", "*list"], ["[*]", "*"], ["binding", "**opts"]].each do |body, parameters|
      place = parameters.start_with?("**") ? "**" : "*"
      refute takes?(body, parameters:, place:), "#{parameters} #{body}"
    end
  end

  def test_a_loop_that_asks_nothing
    fine = ["list.each { |x| x.to_s }", "list.map(&:to_s)", "list.inspect", "list.size", "list.map { |x| x.nil? }", "return 1 if list.empty?\nlist.map { |x| \"\#{x}\" }"]
    assert_equal fine, fine.select { takes?(_1) }
    keeps = ["list.map { |x| x }", "list.select { |x| x.nil? }", "list.select(&:nil?)", "list.each { |x| x.name }", "list.map(&:name)", "list.each { |x| @x = x }", "list.each { |x| z = x\nz.name }", "list.join", "@x = list", "y.name(list)"]
    assert_equal [], keeps.select { takes?(_1) }
  end

  def test_a_splat_hands_the_values_on
    reached = { go: ["::Q#go"] }
    [
      ["go(*list)", "def go(*xs) = xs.each { |x| x.name }", ["name"]], ["go(1, *list)", "def go(a, *xs) = xs.map(&:name)", ["name"]], ["go(1, 2, *list)", "def go(a, *xs) = xs.map(&:name)", ["name"]],
      ["go(*list)", "def go(a, *xs) = xs.map(&:name)", []], ["go(*list)", "def go(*xs, a) = xs.map(&:name)", []], ["go(*y, *list)", "def go(a, *xs) = xs.map(&:name)", []],
      ["go(*list) { return 1 }", "def go(*xs) = xs.map(&:name)", []], ["go(*list) if y", "def go(*xs) = xs.map(&:name)", []], ["super(*list)", "def go(*xs) = xs.map(&:name)", []]
    ].each { |body, more, expected| assert_equal expected, asks(body, more:, reached:), "#{body} #{more}" }
    assert takes?("go(*list)", more: "def go(*xs) = xs.size", reached:)
    refute takes?("go(*list)", more: "def go(a, *xs) = a.name", reached:)
    refute takes?("go(*list)", more: "def go(*xs) = xs.map(&:name)", reached:)
    refute takes?("gone(*list)", more: "def go(*xs) = xs.size", reached:)
  end

  # A value under a key may get to any keyword of the callee, and one that a
  # later argument takes the place of gets nowhere.
  def test_a_keyword_splat_hands_the_values_on
    reached = { go: ["::Q#go"] }
    parameters, place = "y, **opts", "**"
    ask = ->(body, more) { asks(body, parameters:, place:, more:, reached:) }
    assert_equal ["name"], ask.("go(**opts)", "def go(a: 1, b: 2) = a.name + b.name")
    assert_equal ["name"], ask.("go(c: 1, **opts)", "def go(a: 1) = a.name")
    assert_equal [], ask.("go(**opts, a: 1)", "def go(a: 1) = a.name")
    assert_equal [], ask.("go(**opts)", "def go(a: 1, b: 2) = a.name")
    assert_equal [], ask.("go(**opts)", "def go(a: 1, **rest) = a.name")
    assert_equal [], ask.("go(**opts)", "def go(a) = a.name")
    assert takes?("go(1, **opts)", parameters:, place:, more: "def go(b, a: 1, **rest) = a.to_s", reached:)
    refute takes?("go(1, **opts)", parameters:, place:, more: "def go(b, a: 1, **rest) = a.name", reached:)
    refute takes?("go(1, **opts)", parameters:, place:, more: "def go(b, a = 1) = a.name", reached:)
  end

  # The caller may change the list it was given before a lambda reads it.
  def test_a_list_that_goes_out_and_is_read_later
    lines = ->(body) { Rests.uses(Prism.parse("def m(*list)\n#{body}\nend").value.statements.body.first, "*").lost }
    assert_equal 3, lines.("@later = -> { list.map { |x| x } }\nlist.each { |x| x.name }")
    assert_equal 3, lines.("later { go(*list) }\nlist.each { |x| x.name }")
    assert_nil lines.("@later = -> { list.map { |x| x } }\nlist.each { |x| x.name }\nnil")
    assert_nil lines.("list.each { |x| x.name }\nlist.each { |x| x.name }")
  end

  # A `break` in the caller's block ends the def, and so does code it calls.
  def test_a_run_that_the_caller_may_end_asks_nothing
    body = "list.each { |x| x.name }"
    assert_equal ["name"], asks(body)
    ["list.each { |x| yield x\nx.name }", "list.each { |x| y.each(&) }\n#{body}", "super(y)\n#{body}", "list.each { |x| throw :done\nx.name }", "list.each { |x| Fiber.yield\nx.name }"].each { |each| assert_equal [], asks(each, parameters: "y, *list, &"), each }
    assert_equal [], asks("list.each { |x| block.call\nx.name }", parameters: "y, *list, &block")
    assert_equal [], asks("list.each { |x| stop\nx.name }", more: "def stop = leave\ndef leave = throw(:done)")
    assert_equal ["name"], asks("list.each { |x| stop\nx.name }", more: "def stop = 1")
  end

  # With ruby2_keywords, the last value is the Hash of the keywords, which a
  # splat takes apart again. A binding of a block reads the list by its name.
  def test_a_text_of_the_app_that_reaches_the_list
    body = "list.each { |x| x.name }"
    assert_equal [], asks(body, more: "ruby2_keywords :m")
    assert_equal [], asks(body, others: ["Q.send(:ruby2_keywords, :m)"])
    keys = { parameters: "y, **list", place: "**", more: "def go(a: 1) = a.name", reached: { go: ["::Q#go"] } }
    assert_equal ["name"], asks("go(**list)", **keys, others: ["Q.send(:ruby2_keywords, :m)"])
    assert_equal [], asks(body, others: ["def open(block) = block.binding"])
    assert_equal ["name"], asks(body, others: ["# the binding of a book\nx = 1"])
    refute takes?("list.each { |x| x.to_s }", others: ["blocks.map(&:binding)"])
    assert takes?("list.size", others: ["blocks.map(&:binding)"])
  end

  def test_a_method_of_a_list_that_the_app_replaces
    replaced = ->(*names) { ->(name) { names.include?(name) } }
    assert_equal [], asks("list.map(&:name)", listed: replaced.(:to_proc))
    assert_equal ["name"], asks("list.map { |x| x.name }", listed: replaced.(:to_proc))
    { "list.size" => :size, "list.each { |x| x.to_s }" => :each, "list.map(&:to_s)" => :to_proc }.each do |body, name|
      assert takes?(body), body
      refute takes?(body, listed: replaced.(name)), body
    end
  end

  # What gives a value back leaves it to code that no reading of the rest sees.
  def test_an_answer_that_may_hold_a_value
    ["list.map(&:itself)", "list.map(&:dup)", "z = list.map(&:then)\nz"].each { |body| refute takes?(body), body }
    ["list.map(&:to_s)", "list.map(&:class)", "list.each(&:itself)\n1"].each { |body| assert takes?(body), body }
    reached = { go: ["::Q#go"] }
    more = "def go(*xs) = xs.each { |x| x.to_s }"
    refute takes?("go(*list).first.name", more:, reached:)
    assert takes?("go(*list)\n1", more:, reached:)
  end

  def test_the_reason_names_the_read_that_is_not_followed
    needs, = read("class Q\n  def m(*list)\n    1\n    list.shift\n  end\nend\n", {})
    assert_match(/the read of it at q\.rb:4 /, needs.unfollowed("::Q#m", "*"))
    assert_nil needs.unfollowed("::Q#m", "**")
  end
end
