# A writer that a send makes, where the name of the definer is a value.
w = ->(way) { "class Q\n  def initialize = @x = 1\n  def get = @x\nend\nclass Go\n  def go\n    q = Q.new\n    #{way}\n    q.x = \"s\"\n    q.get\n  end\nend\n" }
CASES = [
  ["a pair", w["[[Q, :attr_writer]].each { |k, m| k.send(m, :x) }"], "Go.new.go", "Q#get"],
  ["the class written", w["[:attr_writer].each { |m| Q.send(m, :x) }"], "Go.new.go", "Q#get"],
  ["a local", w["m = :attr_writer\n    Q.send(m, :x)"], "Go.new.go", "Q#get"],
  ["public_send", w["[:attr_writer].each { |m| Q.public_send(m, :x) }"], "Go.new.go", "Q#get"],
  ["a string", w["[\"attr_writer\"].each { |m| Q.send(m, \"x\") }"], "Go.new.go", "Q#get"],
  ["a hash", w["{ attr_writer: :x }.each { |m, n| Q.send(m, n) }"], "Go.new.go", "Q#get"],
  ["a constant", "MS = [:attr_writer].freeze\n" + w["MS.each { |m| Q.send(m, :x) }"], "Go.new.go", "Q#get"],
  ["a method's argument", w["zmake(:attr_writer)"].sub("  def go\n", "  def zmake(m) = Q.send(m, :x)\n  def go\n"), "Go.new.go", "Q#get"],
  ["accessor", w["[:attr_accessor].each { |m| Q.send(m, :x) }"], "Go.new.go", "Q#get"],
  ["a splat", w["[[:attr_writer, :x]].each { |l| Q.send(*l) }"], "Go.new.go", "Q#get"],
  ["the variable, a pair", w["[[Q, :attr_writer]].each { |k, m| k.send(m, :x) }"], "Go.new.go", "Q@x"],
  ["define_method", w["[:define_method].each { |m| Q.send(m, :get) { \"s\" } }"], "Go.new.go", "Q#get"],
  ["define_method, a pair", w["[[Q, :define_method]].each { |k, m| k.send(m, :get) { \"s\" } }"].sub("    q.x = \"s\"\n", ""), "Go.new.go", "Q#get"],
  ["alias_method, a pair", w["[[Q, :alias_method]].each { |k, m| k.send(m, :get, :to_s) }"].sub("    q.x = \"s\"\n", ""), "Go.new.go", "Q#get"],
  ["instance_variable_set, a pair", w["[[q, :instance_variable_set]].each { |k, m| k.send(m, :@x, \"s\") }"].sub("    q.x = \"s\"\n", ""), "Go.new.go", "Q#get"],
  ["written out", w["Q.send(:attr_writer, :x)"], "Go.new.go", "Q#get"],
  ["one line, no write", w["1"].sub("    q.x = \"s\"\n", ""), "Go.new.go", "Q#get"]
].freeze
