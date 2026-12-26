# frozen_string_literal: true

# A list that a library's object hands out to all who ask, changed in one
# place and read in another. The controls change nothing, or change a list
# that the library made for that one call.
HEAD = "class Q\n  def pass(v) = v\n  def held = yield(1)\n  %s\n  def go\n    e = RuntimeError.new('a')\n    e.set_backtrace(['a'])\n    %s\n  end\nend\n"
LAST = "e.backtrace&.last"
BODIES = {
  "control" => [LAST],
  "control, only asked" => ["e.backtrace&.size; #{LAST}"],
  "control, a new list each time" => ["a = pass('a b'.split); a << 1; 'a b'.split.last"],
  "direct" => ["e.backtrace << 1; #{LAST}"],
  "a local" => ["a = e.backtrace; a << 1; #{LAST}"],
  "from a block" => ["a = held { |_c| e.backtrace }; a << 1; #{LAST}"],
  "handed back" => ["a = pass(e.backtrace); a << 1; #{LAST}"],
  "by a send" => ["a = e.public_send(:backtrace); a << 1; #{LAST}"],
  "by a method object" => ["a = e.method(:backtrace).call; a << 1; #{LAST}"],
  "by a block's symbol" => ["a = [e].map(&:backtrace).first; a << 1; #{LAST}"],
  "in another def" => ["add(e); #{LAST}", "def add(x) = x.backtrace << 1"],
  "in another def, a local" => ["add(e); #{LAST}", "def add(x)\n    a = x.backtrace\n    a << 1\n  end"],
  "handed to another def" => ["add(e.backtrace); #{LAST}", "def add(x) = x << 1"]
}.freeze
CASES = BODIES.map { |name, (body, extra)| [name, format(HEAD, extra, body), "Q.new.go", "Q#go"] }.freeze
