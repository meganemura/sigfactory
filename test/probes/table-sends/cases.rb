# frozen_string_literal: true

# Sends that take their name from a table in the text. The first ones do
# nothing to Q, so it has a type. Each of the others gives Q#get, or what it
# reads, another value: by a name of the table, or by another table than the
# one that the text seems to show.
Q = "class Q\n  def initialize = @held = 1\n  def get = @held\n  def self.kind = :x\n  def one(value) = value\nend\n"
SENDS = {
  "a table in the call" => ["def go(on, how, value) = on.send({ a: :one, b: :itself }[how], value)", ":a, 2"],
  "a table that then hands on" => ["def go(on, how, value) = { a: :one, b: :itself }.then { on.send(_1[how], value) }", ":a, 2"],
  "a constant" => ["NAMES = { a: :one, b: :itself }.freeze\n  def go(on, how, value) = on.send(NAMES[how], value)", ":a, 2"],
  "a constant through a local" => ["NAMES = { a: :one, b: :itself }.freeze\n  def go(on, how, value)\n    name = NAMES[how]\n    on.send(name, value)\n  end", ":a, 2"],
  "a method object that is only asked" => ["def go(on, how, value) = on.class.instance_method(how).arity", ":get, 2"],
  "a variable by a name of the table" => ["def go(on, how, value) = on.send({ a: :instance_variable_set, b: :one }[how], :@held, value)", ":a, 'x'"],
  "a definer by a name of the table" => ["def go(on, how, value) = on.send({ a: :one, b: :define_singleton_method }[how], :get) { value }", ":b, 'x'"],
  "a definer with a proc" => ["def go(on, how, value) = on.class.send({ a: :one, b: :define_method }[how], :get, -> { value })", ":b, 'x'"],
  "a definer with a proc in a local" => ["def go(on, how, value)\n    made = proc { value }\n    on.class.send({ a: :one, b: :define_method }[how], :get, made)\n  end", ":b, 'x'"],
  "code by a name of the table" => ["def go(on, how, value) = on.send({ a: :one, b: :instance_eval }[how], value)", ":b, '@held = nil'"],
  "a send by a name of the table" => ["def go(on, how, value) = on.send({ a: :one, b: :send }[how], *value)", ":b, [:instance_variable_set, :@held, nil]"],
  "a mixer by a name of the table" => ["module Other; def get = 'x'; end\n  def go(on, how, value) = on.send({ a: :one, b: :extend }[how], Other)", ":b, 2"],
  "a table that the block fills" => ["def go(on, how, value) = { a: :one }.then { |names| names[how] = :instance_variable_set; on.send(names[how], :@held, value) }", ":a, 'x'"],
  "a table that is not frozen" => ["NAMES = { a: :one }\n  def go(on, how, value) = on.send(NAMES[how], *value)", ":b, [:@held, nil]", "Way::NAMES[:b] = :instance_variable_set"],
  "a table that is set again" => ["NAMES = { a: :one }.freeze\n  def go(on, how, value) = on.send(NAMES[how], *value)", ":a, [:@held, nil]", "class Way; send(:remove_const, :NAMES); const_set(:NAMES, { a: :instance_variable_set }); end"],
  "a lookup of the project's own" => ["def go(on, how, value) = on.send({ a: :one }[how], *value)", ":a, [:@held, nil]", "class Hash; def [](key) = key == :a ? :instance_variable_set : fetch(key, nil); end"],
  "a then of the project's own" => ["def go(on, how, value) = { a: :one }.then { on.send(_1[how], *value) }", ":a, [:@held, nil]", "class Hash; def then = yield({ a: :instance_variable_set }); end"],
  "a freeze of the project's own" => ["NAMES = { a: :one }.freeze\n  def go(on, how, value) = on.send(NAMES[how], *value)", ":a, [:@held, nil]", nil, nil, "class Hash; def freeze = self[:a] == :one ? { a: :instance_variable_set } : super; end\n"],
  "a freeze of a module of the project's own" => ["NAMES = { a: :one }.freeze\n  def go(on, how, value) = on.send(NAMES[how], *value)", ":a, [:@held, nil]", nil, nil, "module Cold; def freeze = self[:a] == :one ? { a: :instance_variable_set } : super; end; Hash.prepend(Cold)\n"],
  "a freeze in a refinement" => ["NAMES = { a: :one }.freeze\n  def go(on, how, value) = on.send(NAMES[how], *value)", ":a, [:@held, nil]", nil, nil, "module Cold; refine(Hash) { def freeze = { a: :instance_variable_set }; }; end; using Cold\n"],
  "a default of the project's own" => ["def go(on, how, value) = on.send({ a: :one }[how], *value)", ":b, [:@held, nil]", "class Hash; def default(key = nil) = :instance_variable_set; end"],
  "a local that a block writes" => ["def go(on, how, value)\n    name = { a: :one }[how]\n    [1].each { name = :instance_variable_set }\n    on.send(name, *value)\n  end", ":a, [:@held, nil]"],
  "a local that a binding writes" => ["def go(on, how, value)\n    name = { a: :one }[how]\n    binding.local_variable_set(:name, :instance_variable_set)\n    on.send(name, *value)\n  end", ":a, [:@held, nil]"],
  "a method object that is run" => ["def go(on, how, value) = Object.instance_method(how).bind_call(on, *value)", ":instance_variable_set, [:@held, nil]"],
  "an instance_method of the project's own" => ["def self.instance_method(name) = name.new.tap { |made| made.instance_variable_set(:@held, nil); $made = made }\n  def go(on, how, value) = self.class.instance_method(Q).arity", ":a, 2", "class Q; def arity = 1; end", "$made.get"]
}.freeze
CASES = SENDS.map do |name, (go, given, more, asked, before)|
  [name, "#{before}#{Q}class Way\n  #{go}\nend\n#{more}\n", "Q.new.then { |q| Way.new.go(q, #{given}); #{asked || "q.get"} }", "Q#get"]
end.push(
  ["an argument that a name of the table takes", "class Q\n  def go(how, value) = send({ a: :keep, b: :drop }[how], value)\n  def get = @kept\n  private\n  def keep(value) = @kept = value\n  def drop(value) = nil\nend\n", "Q.new.tap { _1.go(:a, 'x') }.get", "Q#get"],
  ["a result by a name of the table", "class Q\n  def get(how = :b) = send({ a: :one, b: :two }[how])\n  private\n  def one = 1\n  def two = 'x'\nend\n", "Q.new.get", "Q#get"]
).freeze
