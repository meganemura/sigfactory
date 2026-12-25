# frozen_string_literal: true

# A def in a block that reaches a variable by a name put together at run time, and goes into the class of the list.
rows = []
form = ->(id, title, text, run) { rows << ["#{id} #{title}", text.gsub("KIND", "Block#{id.capitalize}"), "q = Block#{id.capitalize}.new; #{run}; q.go".gsub("KIND", "Block#{id.capitalize}"), "Block#{id.capitalize}#go"] }
kind = ->(more = "") { "class KIND\n  def initialize = @l = [1]\n  def go = @l.last\n#{more}end\n" }
wipe = "  def wipe(n) = instance_variable_get(\"@\#{n}\") << \"t\"\n"
form.("e0", "control", "KINDExt = Module.new do\n  def wipe(n) = n.to_s\nend\n#{kind.("  include KINDExt\n")}", "q.wipe(\"l\")")
form.("e1", "a module made by a block", "KINDExt = Module.new do\n#{wipe}end\n#{kind.("  include KINDExt\n")}", "q.wipe(\"l\")")
form.("e2", "a module on one object", "KINDExt = Module.new do\n#{wipe}end\n#{kind.()}", "q.extend(KINDExt); q.wipe(\"l\")")
form.("e3", "class_eval with a block", "#{kind.()}KIND.class_eval do\n#{wipe}end\n", "q.wipe(\"l\")")
form.("e4", "a class made by a block", "#{kind.()}KINDSub = Class.new(KIND) do\n#{wipe}end\n", "q = KINDSub.new; q.wipe(\"l\")")
form.("e5", "a block of the own class", kind.("  [1].each do\n  #{wipe}  end\n"), "q.wipe(\"l\")")
form.("e6", "an included block", "module KINDExt\n  def self.included(base)\n    base.class_eval do\n#{wipe}    end\n  end\nend\n#{kind.("  include KINDExt\n")}", "q.wipe(\"l\")")
form.("e7", "every variable", "KINDExt = Module.new do\n  def wipe = instance_variables.each { |n| instance_variable_get(n) << \"t\" }\nend\n#{kind.("  include KINDExt\n")}", "q.wipe")
form.("e8", "a send of two", "KINDExt = Module.new do\n  def wipe(a, b) = send(a, b) << \"t\"\nend\n#{kind.("  include KINDExt\n")}", "q.wipe(:instance_variable_get, :@l)")
form.("e9", "a text run", "KINDExt = Module.new do\n  def wipe(n) = instance_eval(n)\nend\n#{kind.("  include KINDExt\n")}", "q.wipe(\"@l << 't'\")")
form.("e10", "define_method", "KINDExt = Module.new do\n  define_method(:wipe) { |n| instance_variable_get(\"@\#{n}\") << \"t\" }\nend\n#{kind.("  include KINDExt\n")}", "q.wipe(\"l\")")
form.("e11", "on another object", "KINDExt = Class.new do\n  def wipe(one, n) = one.instance_variable_get(\"@\#{n}\") << \"t\"\nend\n#{kind.()}", "KINDExt.new.wipe(q, \"l\")")
form.("e12", "a def in a def's block", "#{kind.("  def add = singleton_class.class_eval do\n  #{wipe}  end\n")}", "q.add; q.wipe(\"l\")")
form.("e13", "a Struct's block", "KINDExt = Struct.new(:one) do\n  def wipe(n) = one.instance_variable_get(\"@\#{n}\") << \"t\"\nend\n#{kind.()}", "KINDExt.new(q).wipe(\"l\")")
form.("e14", "a set by a computed name", "KINDExt = Module.new do\n  def wipe(n) = instance_variable_set(\"@\#{n}\", [\"t\"])\nend\n#{kind.("  include KINDExt\n")}", "q.wipe(\"l\")")
form.("e15", "a refinement", "module KINDExt\n  refine(Object) do\n  #{wipe}  end\nend\nusing KINDExt\n#{kind.("  def late(n) = wipe(n)\n")}", "q.late(\"l\")")
form.("e16", "a list handed out by the block's def", "KINDExt = Module.new do\n  def wipe = lent << \"t\"\nend\n#{kind.("  include KINDExt\n  def lent = @l\n")}", "q.wipe")
# The same beside controls that keep the type.
ways = {
  "a Struct" => ["KINDExt = Struct.new(:one) do\n", "KINDExt.new(q).wipe(q, \"l\")"], "a class" => ["KINDExt = Class.new do\n", "KINDExt.new.wipe(q, \"l\")"], "a module, unsaid" => ["KINDExt = Module.new do\n", "Object.new.extend(KINDExt).wipe(q, \"l\")"],
  "a block of another class" => ["class KINDExt\n  [1].each do\n", "KINDExt.new.wipe(q, \"l\")"]
}
bodies = {
  "control" => "one.to_s", "get" => "one.instance_variable_get(\"@\#{n}\") << \"t\"", "all" => "one.instance_variables.each { |v| one.instance_variable_get(v) << \"t\" }", "set" => "one.instance_variable_set(\"@\#{n}\", [\"t\"])",
  "send" => "one.send(:instance_variable_get, \"@\#{n}\") << \"t\"", "method" => "one.method(:instance_variable_get).call(\"@\#{n}\") << \"t\"", "text" => "one.instance_eval(\"@\#{n} << 't'\")", "remove" => "(one.remove_instance_variable(\"@\#{n}\"); one.instance_variable_set(\"@\#{n}\", [\"t\"]))",
  "block" => "one.instance_eval { @l << \"t\" }", "exec" => "one.instance_exec(\"t\") { |v| @l << v }", "map" => "one.instance_variables.map { one.instance_variable_get(_1) }.each { _1 << \"t\" }", "marshal" => "one.instance_variables.to_h { |v| [v, one.instance_variable_get(v)] }.each_value { |v| v.push(\"t\") }"
}
ways.each_with_index do |(way, (open, run)), at|
  bodies.each_with_index { |(name, body), i| form.("f#{at}x#{i}", "#{name} in #{way}", "#{kind.()}#{open}  def wipe(one, n) = #{body}\nend\n#{"end\n" if open.include?("each")}", run) }
end
CASES = rows.freeze
