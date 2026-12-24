# frozen_string_literal: true

# What stands on such a method: the result of a caller, a variable it writes, a
# parameter it hands on. Each form has a caller whose block gives another value
# than the checker says. In the form of bin/probe.
body = lambda do |go, more = "", held: "def held = yield", top: "", after: ""|
  "#{top}class Desk\n  attr_reader :one\n  #{held}\n  #{more}\n  def go = #{go}\n  def fill = @one = #{go}\n  def hand = take(#{go})\n  private def take(it) = it\nend\n#{after}"
end
NEXT = "{ next \"x\" if @off.nil?; 1 }"
FORMS = {
  "right" => body.call("held { 1 }"),
  "right, a lock around it" => body.call("held { 1 }", held: "def held = LOCK.synchronize { yield }", top: "LOCK = Mutex.new\n"),
  "a next" => body.call("held #{NEXT}"),
  "an alias" => body.call("given #{NEXT}", "alias given held"),
  "alias_method" => body.call("given #{NEXT}", "alias_method :given, :held"),
  "a delegator" => body.call("given #{NEXT}", "extend Forwardable\n  def_delegator :itself, :held, :given", top: "require \"forwardable\"\n"),
  "a send" => body.call("send(:held) #{NEXT}"),
  "a public_send" => body.call("public_send(:held) #{NEXT}"),
  "a method object" => body.call("method(:held).call #{NEXT}"),
  "a method that yields through it" => body.call("outer #{NEXT}", "def outer = held { yield }"),
  "a def that a class below calls by super" => body.call("Low.new.held { 1 }", after: "class Low < Desk\n  def held = super { next \"x\" if @off.nil?; 1 }\nend\n"),
  "a def that a class below calls by a bare super" => body.call("Low.new.held #{NEXT}", after: "class Low < Desk\n  def held = super\nend\n"),
  "a break of a loop in the block" => body.call("held { [1].each { break \"x\" } }"),
  "a next in a branch" => body.call("held { if @off.nil? then next \"x\" end; 1 }"),
  "a next in a rescue" => body.call("held { begin; raise \"a\"; rescue StandardError; next \"x\"; end; 1 }"),
  "a local that a block writes" => body.call("(two = 1; [1].each { two = \"x\" }; held { two })"),
  "a local written later in the block" => body.call("held { two = 1; [1].each { two = \"x\" }; two }"),
  "a next in the block of a numbered parameter" => body.call("held { [1].map { next \"x\" if _1 == 1; 1 }.first }"),
  "a lambda" => body.call("held(&-> { return \"x\" if @off.nil?; 1 })"),
  "a proc in a local" => body.call("(two = proc #{NEXT}; held(&two))"),
  "a proc in a method" => body.call("held(&way)", "def way = proc #{NEXT}"),
  "a list that the def fills" => body.call("held { @all = [1] }.last", held: "def held\n    one = yield\n    add\n    one\n  end\n  def add = @all.push(\"x\")"),
  "a list that the block keeps" => body.call("held { [1].tap { |two| @all = two } }.last", held: "def held\n    one = yield\n    add\n    one\n  end\n  def add = @all.push(\"x\")"),
  "a text that the def changes" => body.call("held { @all = +\"a\" }", held: "def held\n    one = yield\n    @all.replace(\"x\")\n    one\n  end"),
  "a store that gives up" => body.call("held { store.abort; 1 }", "def store = @store ||= PStore.new(\"/tmp/two.pstore\")", held: "def held = store.transaction { yield }", top: "require \"pstore\"\n"),
  "the first of a Ractor" => body.call("(held { \"x\" }; held { 1 })", held: "def held = Ractor.store_if_absent(:two) { yield }"),
  "two callers with two types" => body.call("held { 1 }", "def other = held { \"x\" }", after: ""),
  "a class with the name of the variable" => body.call("held { Given.new }", top: "class Given\nend\n"),
  "a nil from a rescue" => body.call("held { raise \"a\" if @off.nil?; 1 }", held: "def held\n    yield\n  rescue StandardError\n  end"),
  "a throw through it" => body.call("catch(:done) { held { throw :done, \"x\" if @off.nil?; 1 } }"),
  "a second yield that gives another" => body.call("(@turn = 0; held { @turn += 1; @turn == 1 ? \"x\" : nil })", held: "def held\n    one = yield\n    yield\n    one\n  end")
}.freeze

part = ENV.fetch("ONLY", nil)
CASES = FORMS.select { |name, _| part.nil? || name == part }.flat_map do |name, source|
  [["#{name}: go", source, "Desk.new.go", "Desk#go"], ["#{name}: hand", source, "Desk.new.hand", "Desk#hand"]]
end.freeze
