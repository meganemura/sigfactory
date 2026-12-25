# frozen_string_literal: true

# A list in an instance variable, `@kept = [1]`, and `last` that reads it. Each form changes the list by a send of a name that the text
# puts together, with no further argument. The value is what `last` gives after.
rows = []
add = lambda do |id, title, change, more = "", user = ""|
  k = "Bare#{id.capitalize}"
  rows << ["#{id} #{title}", "class #{k}\n  def initialize = @kept = [1]\n  def last = @kept.last\n#{more}end\nclass #{k}User\n  def go(q)\n    #{change.gsub("\n", "\n    ")}\n  end\n#{user}end\n", "q = #{k}.new; #{k}User.new.go(q); q.last", "#{k}#last"]
end
add.("a1", "control: no change", "name = [\"last\"].first\nq.send(name)")
add.("a2", "a reader", "name = [\"kept\"].first\nq.send(name) << \"x\"", "  attr_reader :kept\n")
# A block that instance_eval runs reads the variable of the other object, and the block is no argument.
add.("b1", "a block on another object", "name = [\"instance_eval\"].first\nq.send(name) { @kept << \"x\" }")
add.("b2", "instance_exec", "name = [\"instance_\", \"exec\"].join\nq.public_send(name) { @kept.push(\"x\") }")
add.("b3", "a block kept before", "change = proc { @kept << \"x\" }\nname = [\"instance_eval\"].first\nq.send(name, &change)")
add.("b4", "a block that writes", "name = [\"instance_eval\"].first\nq.send(name) { @kept = [\"x\"] }")
add.("b5", "a block handed to a method", "eval_on(q) { @kept << \"x\" }", "", "  def eval_on(q, &block)\n    name = [\"instance_eval\"].first\n    q.send(name, &block)\n  end\n")
add.("b6", "__send__ with a block", "name = [\"instance_eval\"].first\nq.__send__(name) { @kept << \"x\" }")
add.("b7", "then and tap on self", "name = [\"instance_eval\"].first\nq.send(name) { one = @kept\n one << \"x\" }")
# What the send gives is a way to the variable of its own.
add.("c1", "a copy shares the list", "name = [\"dup\"].first\nq.send(name).spoil", "  def spoil = @kept << \"x\"\n")
add.("c2", "a method object of a name", "name = [\"method\"].first\nq.public_send(name, :instance_variable_get).call(\"@kept\") << \"x\"")
add.("c3", "the binding", "name = [\"held\"].first\nq.send(name).local_variable_get(:list) << \"x\"", "  def held\n    list = @kept\n    binding\n  end\n")
add.("c4", "the receiver of a binding", "name = [\"binding\"].first\nq.send(name).receiver.spoil", "  def spoil = @kept << \"x\"\n")
add.("c5", "a list of what it holds", "name = [\"to_a\"].first\nq.send(name).first << \"x\"", "  def to_a = [@kept]\n")
add.("c6", "a hash of what it holds", "name = [\"to_h\"].first\nq.send(name)[:kept] << \"x\"", "  def to_h = { kept: @kept }\n")
add.("c7", "a pattern", "name = [\"deconstruct_keys\"].first\nq.send(name, nil) => { kept: }\nkept << \"x\"", "  def deconstruct_keys(_) = { kept: @kept }\n")
add.("c8", "a curried method", "name = [\"instance_variable_get\"].first\nq.method(name).to_proc.call(\"@kept\") << \"x\"")
add.("c9", "a name as a proc", "name = [\"kept\"].first.to_sym\n[q].map(&name).first << \"x\"", "  attr_reader :kept\n")
add.("c10", "a bound method", "name = [\"instance_variable_get\"].first\nObject.instance_method(name).bind_call(q, \"@kept\") << \"x\"")
add.("c11", "then with a send", "name = [\"instance_variable_get\"].first\n\"@kept\".then { |one| q.send(name, one) } << \"x\"")
add.("c12", "keywords for a send", "name = [\"held\"].first\nq.send(name, key: 1) << \"x\"", "  def held(key:) = @kept\n")
add.("c13", "a send of send", "name = [\"instance_variable_get\"].first\nq.send(:send, name, \"@kept\") << \"x\"")
add.("c14", "a method object with a list", "name = [\"instance_variable_get\"].first\n%w[@kept].map(&q.method(name)).first << \"x\"")
add.("c15", "a computed name in public_method", "name = [\"instance_variable_get\"].first\nq.public_method(name).call(\"@kept\") << \"x\"")
# The send is on self, in a class beside the one that holds the list, which is the shape that keeps its type (`d0`).
near = lambda do |id, title, holder, sender, run|
  text = "class HOLD\n  def initialize = @kept = [1]\n  def last = @kept.last\n#{holder.gsub(/^(?=.)/, "  ")}end\n#{sender}\n"
  rows << ["#{id} #{title}", text.gsub("HOLD", "Hold#{id.capitalize}").gsub("SEND", "Send#{id.capitalize}"), "q = HOLD.new; #{run}; q.last".gsub("HOLD", "Hold#{id.capitalize}").gsub("SEND", "Send#{id.capitalize}"), "Hold#{id.capitalize}#last"]
end
body = ->(more, name, tail) { "class SEND\n  def initialize(row) = @row = row\n#{more}  def go(name = [\"#{name}\"].first)\n    send(name)#{tail}\n  end\nend" }
near.("d0", "control: a send on self beside it", "", "class SEND\n  def one = 1\n  def go = %w[one].to_h { |name| [name, send(name)] }\nend", "SEND.new.go")
near.("d00", "control: a send on self by a computed name", "", "class SEND\n  def one = 1\n  def go(name) = { name => send(name) }\nend", "SEND.new.go(\"one\")")
near.("d1", "a def of the sender gives the list", "attr_reader :kept\n", body.("  def rows = @row.kept\n", "rows", " << \"x\""), "SEND.new(q).go")
near.("d2", "the sender stands below the holder", "def rows = @kept\n", "class SEND < HOLD\n  def go(name = [\"rows\"].first) = send(name) << \"x\"\nend", "q = SEND.new; q.go")
near.("d3", "the sender is a module of the holder", "", "module SEND\n  def rows = @kept\n  def go(name = [\"rows\"].first) = send(name) << \"x\"\nend\nHOLD.include(SEND)", "q.go")
near.("d4", "a delegator", "attr_reader :kept\n", "require \"delegate\"\nclass SEND < SimpleDelegator\n  def go(name = [\"kept\"].first) = send(name) << \"x\"\nend", "SEND.new(q).go")
near.("d5", "method_missing hands it on", "attr_reader :kept\n", "class SEND\n  def initialize(row) = @row = row\n  def method_missing(name, ...) = @row.public_send(name, ...)\n  def respond_to_missing?(*) = true\n  def go(name = [\"kept\"].first) = send(name) << \"x\"\nend", "SEND.new(q).go")
near.("d6", "Forwardable hands it on", "attr_reader :kept\n", "require \"forwardable\"\nclass SEND\n  extend Forwardable\n  def_delegators :@row, :kept\n  def initialize(row) = @row = row\n  def go(name = [\"kept\"].first) = send(name) << \"x\"\nend", "SEND.new(q).go")
near.("d7", "a Struct's member holds the holder", "attr_reader :kept\n", "SEND = Struct.new(:row) do\n  def go(name = [\"row\"].first) = send(name).kept << \"x\"\nend", "SEND.new(q).go")
near.("d8", "a Struct's member holds the list", "def make = SEND.new(@kept)\n", "SEND = Struct.new(:row) do\n  def go(name = [\"row\"].first) = send(name) << \"x\"\nend", "q.make.go")
near.("d9", "a list of the values", "def make = SEND.new(@kept)\n", "SEND = Struct.new(:row) do\n  def go(name = [\"to_a\"].first) = send(name).first << \"x\"\nend", "q.make.go")
near.("d10", "the block of the holder's text", "def make(one) = one.go { @kept }\n", "class SEND\n  def go(name = [\"held\"].first, &block)\n    @block = block\n    send(name) << \"x\"\n  end\n  def held = @block.call\nend", "q.make(SEND.new)")
near.("d11", "a yield of the holder", "def make = SEND.new { |name| send(name) }\n  def rows = @kept\n", "class SEND\n  def initialize(&block) = @block = block\n  def go = @block.call([\"rows\"].first) << \"x\"\nend", "q.make.go")
near.("d12", "the class side holds the list", "def share = SEND.keep(@kept)\n", "class SEND\n  def self.keep(list) = @list = list\n  def self.rows = @list\n  def self.go(name = [\"rows\"].first) = send(name) << \"x\"\nend", "q.share; SEND.go")
near.("d13", "a constant holds the list", "def share = SEND::ALL.push(@kept)\n", "class SEND\n  ALL = []\n  def rows = ALL\n  def go(name = [\"rows\"].first) = send(name).first << \"x\"\nend", "q.share; SEND.new.go")
CASES = rows.freeze
