# frozen_string_literal: true

# A method object that a text only asks, or calls at once, and those that go
# on to a place where they may define a method. `eval` with a list
# in the place of a binding runs nothing.

ORDER = "class Order\n  def title = \"a\"\n  def tag = title.upcase\n  def norm(name = :title) = 1\nend\n"
CASES = {
  "asked for its owner" => "class Kit\n  def go(on, name) = on.method(name).owner == Order\nend\n",
  "asked for its arity" => "class Kit\n  def go(name) = Order.instance_method(name).arity.zero?\nend\n",
  "called at once" => "class Kit\n  def go(on, name) = on.method(name).call\nend\n",
  "called with a name" => "class Kit\n  def go(on, name) = on.method(name).call(:title) { 1 }\nend\nKit.new.go(Order, :define_method)\n",
  "called by dots" => "class Kit\n  def go(on, name) = on.method(name).(:title) { 1 }\nend\nKit.new.go(Order, :define_method)\n",
  "kept" => "class Kit\n  def go(on, name)\n    made = on.method(name)\n    made.owner\n    made.call(:title) { 1 }\n  end\nend\nKit.new.go(Order, :define_method)\n",
  "handed on" => "class Kit\n  def go(on, name) = [:title].each(&on.method(name))\nend\nKit.new.go(Order, :undef_method) if ENV[\"X\"]\nOrder.define_method(\"ti\" + \"tle\") { 1 }\n",
  "a method of its own" => "class Kit\n  def initialize(on) = @on = on\n  def method(name) = @on.send(:define_method, name) { 1 }.then { super(:go) }\n  def go(name) = method(name).owner\nend\nKit.new(Order).go(:title)\n",
  "a list where a binding goes" => "class Kit\n  def go(on, code, key) = on.eval(code, [key])\nend\nKit.new.go(Kernel, %(class Order; def title = 1; end), 1) rescue 0\n",
  "the code alone" => "class Kit\n  def go(on, code) = on.eval(code)\nend\nKit.new.go(Kernel, %(class Order; def ti) + %(tle = 1; end))\n"
}.map { |name, text| [name, ORDER + text, "Order.new.title", "Order#title"] } + {
  "a handler that is a lambda" => ["class Kit\n  OPTIONS = { with: lambda { |error|\n    error\n  } }\nend\n", "Tag.new.go"],
  "a handler that a lambda of its own gives" => ["class Kit\n  def self.lambda = :norm\n  OPTIONS = { with: lambda { 1 } }\n  def self.go(on) = on.send(OPTIONS[:with], 7)\nend\n", "Kit.go(Tag.new)"]
}.map { |name, (text, value)| [name, "class Tag\n  def go = norm(\"a\")\n\n  private\n\n  def norm(name) = name.dup\nend\n#{text}", value, "Tag#norm"] }.freeze
