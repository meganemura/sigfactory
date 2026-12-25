# frozen_string_literal: true

# `row.send(name + "=", value)` runs a method whose name ends with "=", so it opens no other. Each case has it run `weigh` all the
# same, whose parameter then holds a Symbol. The control calls `weigh` with a String alone.
MORE = {
  "right" => ["", "", "Desk.new.wipe([Desk.new], \"seat\")"],
  "alias" => ["alias seat= weigh", "", nil],
  "alias_method" => ["alias_method :seat=, :weigh", "", nil],
  "alias_method, a word" => ["alias_method \"seat=\", \"weigh\"", "", nil],
  "alias in another file" => ["", "class Desk\n  alias seat= weigh\nend", nil],
  "alias by a list" => ["{ \"seat=\" => \"weigh\" }.each { |to, from| alias_method to, from }", "", nil],
  "define_method, instance_method" => ["define_method(:seat=, instance_method(:weigh))", "", nil],
  "define_method, a call" => ["define_method(:seat=) { |one| weigh(one) }", "", nil],
  "method_missing" => ["def method_missing(name, one) = weigh(one)\n  def respond_to_missing?(*) = true", "", nil],
  "method_missing, a list" => ["def method_missing(name, *all) = weigh(*all)\n  def respond_to_missing?(*) = true", "", nil],
  "def_delegator" => ["extend Forwardable\n  def_delegator :itself, :weigh, :seat=", "", nil],
  "alias of an alias" => ["alias heft weigh\n  alias seat= heft", "", nil],
  "a module, alias" => ["", "module Seats\n  def self.included(on) = on.alias_method(:seat=, :weigh)\nend\nDesk.include(Seats)", nil],
  "another call on the line, method" => ["", "", "Desk.new.both(Desk.new, \"weigh\")", "def both(row, name) = [\"seat\"].each { |one| set(row, one) } && row.method(name).call(:late)"],
}.freeze
WIPE = "private def wipe(rows, name)\n    rows.each { |row| row.send(name + \"=\", :late) }\n  end\n  def go = wipe([Desk.new], \"seat\")"
SAME = lambda do |after|
  "private def wipe(rows, name, other)\n    rows.each { |row| row.send(name + \"=\", :late); #{after} }\n  end\n  def go(other) = wipe([Desk.new], \"seat\", other)"
end
LINES = {
  "method on the line" => "row.method(other).call(:late)",
  "public_method on the line" => "row.public_method(other).call(:late)",
  "instance_method on the line" => "Desk.instance_method(other).bind_call(row, :late)",
  "public_send on the line" => "row.public_send(other, :late)",
  "__send__ on the line" => "row.__send__(other, :late)",
  "then on the line" => "row.then { |one| one.send(other, :late) }",
  "each with a symbol on the line" => "[row].each { _1.send(other, :late) }",
  "safe send on the line" => "row&.send(other, :late)",
  "a splat on the line" => "row.send(*[other, :late])",
  "inject on the line" => "[row, :late].inject(other)",
  "reduce on the line" => "[row, :late].reduce(other.to_sym)",
  "to_proc on the line" => "other.to_sym.to_proc.call(row, :late)",
  "a block pass on the line" => "[row].each_with_object(:late, &other.to_sym)",
  "Kernel's send on the line" => "Kernel.instance_method(:send).bind_call(row, other, :late)"
}.freeze
TWO = {
  "the call over two lines" => "private def wipe(rows, name, other)\n    rows.each { |row| row\n      .send(name + \"=\", :late) }\n    rows.each { |row| row\n      .send(other, :late) }\n  end\n  def go(other) = wipe([Desk.new], \"seat\", other)",
  "arguments over two lines" => "private def wipe(rows, name, other)\n    rows.each { |row| row.send(name + \"=\",\n      row.send(other, :late)) }\n  end\n  def go(other) = wipe([Desk.new], \"seat\", other)",
  "a receiver on the line above" => "private def wipe(rows, name, other)\n    rows.each { |row| row.send(other, :late)\n      .to_s.send(name + \"=\", 1) rescue nil }\n  end\n  def go(other) = wipe([Desk.new], \"seat\", other)"
}.freeze
desk = lambda do |wipe, more, after|
  "class Desk\n  private def weigh(word) = @word = word\n  def word = @word\n  attr_writer :seat\n  def keep = weigh(\"a\")\n  #{more}\n  #{wipe}\nend\n#{after}\n"
end
RUN = "$got = nil; Desk.prepend(Module.new { def weigh(word) = ($got = word; super) }) if false; "
seen = ->(call) { "one = Desk.new; Desk.define_singleton_method(:new) { one }; (#{call}); one.word" }
CASES = MORE.reject { |_, row| row.size > 3 }.map { |name, (more, after, _)| [name, desk.(WIPE, more, after), name == "right" ? "one = Desk.new; one.keep; one.word" : seen.("Desk.new.go"), "Desk#word"] } +
        LINES.map { |name, after| [name, desk.(SAME.(after), "", ""), seen.("Desk.new.go(\"weigh\")"), "Desk#word"] } +
        TWO.map { |name, text| [name, desk.(text, "", ""), seen.("Desk.new.go(\"weigh\")"), "Desk#word"] }
