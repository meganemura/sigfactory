# frozen_string_literal: true

require "test_helper"

# The sends that take their name from a table in the text, as one send for
# each name, and the ones that have to stay.
class TableSendsTest < Minitest::Test
  def test_conversion_and_reflection_keep_the_original_dispatch
    send_line = "def go(q, how) = q.send({ a: :one }[how], 1)"
    ask = "def go(q, how) = q.instance_method(how).parameters"
    no_change = [
      "class NilClass; def to_str = 'one'; end\n#{send_line}",
      "class UnboundMethod; def parameters = []; end\n#{ask}",
      "class Box\n  def go(q, how) = q.send(TABLE[how], 1)\n  TABLE = { a: :one }.freeze\nend",
      "def go(q, how)\n  key = { a: :one }[how]\n  change(__send__(:binding))\n  q.send(key, 1)\nend",
      "def go(q, how) = { a: :one }.then { |t| change(send(:binding)); q.send(t[how], 1) }"
    ]
    no_change.each { |text| assert_empty Sigfactory::TableSends.of({ "a.rb" => text }), text }
    assert_includes one("class Note; def to_str = 'one'; end\n#{send_line}\n"), "q.send(:one, 1)"
    assert_includes one("class Note; def parameters = []; end\n#{ask}\n"), "instance_method(:itself)"
  end

  LESS = %({ "more" => :>, "less" => :< })

  def test_a_table_in_the_call
    assert_equal "def holds(a, how, b) = (case (#{LESS}[how]) when :> then a.send(:>, b) else a.send(:<, b) end)\n",
                 one("def holds(a, how, b) = a.send(#{LESS}[how], b)\n")
    assert_equal "def holds(a, how) = (case ({ x: :one, y: :two }.fetch(how)) when :one then a.public_send(:one) else a.public_send(:two) end)\n",
                 one("def holds(a, how) = a.public_send({ x: :one, y: :two }.fetch(how))\n")
    assert_equal "def holds(how) = ({ x: :one }[how]; send(:one, 1, *two, three: 3))\n", one("def holds(how) = send({ x: :one }[how], 1, *two, three: 3)\n")
  end

  def test_a_table_that_then_hands_its_block
    sends = "(case (%s[how]) when :> then a.send(:>, b) else a.send(:<, b) end)"
    { "_1" => "", "it" => "", "table" => "|table| " }.each do |name, head|
      assert_equal "def holds(a, how, b) = #{LESS}.then { #{head}#{format(sends, name)} }\n", one("def holds(a, how, b) = #{LESS}.then { #{head}a.send(#{name}[how], b) }\n")
    end
  end

  def test_a_constant_and_a_local
    head = "module Line\n  NAMES = { a: :one, b: :two }.freeze\n"
    assert_equal "#{head}  def self.show(how)\n    name = NAMES[how]\n    return unless name\n    (case (name) when :one then send(:one, 1) else send(:two, 1) end)\n  end\nend\n",
                 one("#{head}  def self.show(how)\n    name = NAMES[how]\n    return unless name\n    send(name, 1)\n  end\nend\n")
    assert_equal "#{head}  class << self\n    def show(how) = (case (NAMES[how]) when :one then send(:one, 1) else send(:two, 1) end)\n  end\nend\n",
                 one("#{head}  class << self\n    def show(how) = send(NAMES[how], 1)\n  end\nend\n")
  end

  def test_a_method_object_that_is_only_asked
    assert_equal "def line = (body; instance_method(:itself)).source_location&.last\n", one("def line = instance_method(body).source_location&.last\n")
    assert_equal "def takes(of) = (body; of.instance_method(:itself)).parameters.map(&:last)\n", one("def takes(of) = of.instance_method(body).parameters.map(&:last)\n")
  end

  # What a table cannot settle, or what a second copy of the call would change.
  def test_the_sends_that_stay
    head = "module Line\n  NAMES = { a: :one }.freeze\n  def self.show(how) = send(NAMES[how], 1)\nend\n"
    [
      "def go(a, how) = a.send({ x: \"one\" }[how])", "def go(a, how) = a.send({ x: :one, **more }[how])", "def go(a, how) = a.send({ x: pick }[how])",
      "def go(a, how) = a.send({ x: :one }.fetch(how) { how })", "def go(a, how) = a.send({ x: :one }.fetch(how, how))", "def go(a, how) = a.send({}[how])",
      "def go(a, how) = a&.send({ x: :one }[how])", "def go(how) = pick.send({ x: :one }[how])", "def go(how) = @a.send({ x: :one }[how])",
      "def go(a, how) = a.send({ x: :one }[how]) { 1 }", "def go(a, how) = a.send({ x: :one }[how], b = 1)", "def go(a, how) = a.send({ x: :one }[a = how])",
      "def go(a, how) = a.send({ x: :one }[how],\n  1)", "def go(a, table, how) = a.send(table[how])",
      "def go(a, how)\n  table = { x: :one }\n  a.send(table[how])\nend",
      "def go(a, how)\n  name = { x: :one }[how]\n  name = how if a\n  a.send(name)\nend", "def go(a, how, name = { x: :one }[how]) = a.send(name)",
      "def go(a, how)\n  name = { x: :one }[how]\n  a.each { name }\n  a.send(name)\nend", "def go(a, how)\n  name = { x: :one }[how]\n  hand(binding)\n  a.send(name)\nend",
      "def go(a, how) = { x: :one }.then { fill(_1); a.send(_1[how]) }", "def go(a, how) = { x: :one }.then { |t, u| a.send(t[how]) }", "def go(a, how) = { x: :one }.other { a.send(_1[how]) }",
      "NAMES = { a: :one }.freeze\ndef show(how) = send(NAMES[how], 1)", head.sub(".freeze", ""), head.sub("NAMES[how]", "Line::NAMES[how]"),
      "#{head}Line::NAMES = { a: :two }.freeze", "#{head}Line.const_set(name, 1)", "#{head}X = %w[NAMES]", "#{head}class Other\n  class NAMES; end\nend",
      "class Hash\n  def [](key) = :two\nend\ndef go(a, how) = a.send({ x: :one }[how])", "module Two\n  def [](key) = :two\nend\nHash.prepend(Two)\ndef go(a, how) = a.send({ x: :one }[how])",
      "Hash.define_method(name) { |key| :two }\ndef go(a, how) = a.send({ x: :one }[how])",
      "module Line\n  NAMES = { a: :one }.freeze\n  class << self\n    NAMES = { a: :two }\n    def show(how) = send(NAMES[how], 1)\n  end\nend",
      "class Hash\n  def freeze = { x: :two }\nend\nNAMES = { x: :one }.freeze\ndef go(a, how) = a.send(NAMES[how])", "class Hash\n  def default(key = nil) = :two\nend\ndef go(a, how) = a.send({ x: :one }[how])",
      "module Two\n  def [](key) = :two\nend\ndef go(a, how) = a.send({ x: :one }[how])", "module Two\n  def then = yield({})\nend\ndef go(a, how) = { x: :one }.then { a.send(_1[how]) }",
      "def go(a, how) = { x: :one }.then { |t| t = how; a.send(t[how]) }", "def go(a, how) = { x: :one }.then { fill(binding); a.send(_1[how]) }", "def go(a, how) = { x: :one }.then { |t = {}| a.send(t[how]) }",
      "def go(name) = instance_method(name) { 1 }.arity", "def go(name) = instance_method(name, 1).arity", "def go(name) = instance_method(name).arity { 1 }",
      "def go(name) = instance_method(name).bind(self)", "def go(name) = instance_method(name).owner", "def go(name) = method(name).arity", "def go = instance_method(*names).arity",
      "def self.instance_method(name) = Mine.new(name)\ndef go(name) = instance_method(name).arity"
    ].each { |text| assert_empty Sigfactory::TableSends.of({ "a.rb" => "#{text}\n" }), text }
  end

  def test_a_constant_that_another_text_may_write
    line = "module Line\n  NAMES = { a: :one }.freeze\n  def self.show(how) = send(NAMES[how], 1)\nend\n"
    assert_equal ["line.rb"], Sigfactory::TableSends.of({ "line.rb" => line, "other.rb" => "p Line::NAMES\n" }).keys
    ["Line::NAMES = {}.freeze\n", "module Line\n  NAMES ||= {}\nend\n", "<% Line::NAMES = 1 %>\n", "Line.send(way, :NAMES, 1)\n"].each do |other|
      assert_empty Sigfactory::TableSends.of({ "line.rb" => line, "other.rb" => other }), other
    end
  end

  def test_a_class_with_a_lookup_of_its_own_changes_nothing
    text = "class Shelf\n  def [](key) = key\n  def then = 1\nend\ndef go(a, how) = a.send({ x: :one }[how])\n"
    assert_includes one(text), "a.send(:one)"
  end

  # Each program gives what it gave, over the same calls.
  def test_the_programs_do_the_same
    text = "def note = @note ||= []\ndef pick(how) = note.push(how).last\ndef go(a, how, b) = [a.send(#{LESS}[pick(how)], b), #{LESS}.then { a.send(_1[pick(how)], b) }]\n"
    [text, one(text)].map do |code|
      Module.new.then { |place| [%w[more less].map { |how| place.module_eval("#{code}\nextend self\n[go(1, #{how.inspect}, 2), note]") }, code.lines.size] }
    end.then { |before, after| assert_equal before, after }
  end

  private

  def one(text) = Sigfactory::TableSends.of({ "a.rb" => text }).fetch("a.rb")
end
