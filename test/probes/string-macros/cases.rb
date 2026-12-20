# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Run with --env SIGFACTORY_STRING_MACROS=1 (and with SIGFACTORY_INTERPOLATED_EVAL=1, which reads the same strings): a class_eval of a string a method interpolates with
# its parameter, where the texts may reach the method with another value or run it elsewhere.
# In a plain project another rule holds these today; Redefined alone, with the switch, reads
# only :body for SM2, SM4, and SM7, which define title at run time.
M = "class Base\n  def self.has_note(name)\n    class_eval \"def \#{name} = 1\"\n  end\nend\n"
N = "module Notes\n  def has_note(name)\n    class_eval \"def \#{name} = 1\"\n  end\nend\n"
B = "class B < Base\n  def title = \"t\"\n  def label = title\n  has_note :body\nend\n"
CASES = [
  ["SM0 control literal body", "#{M}#{B}", "B.new.label", "::B#label"],
  ["SM1 control literal title", "#{M}#{B.sub(":body", ":title")}", "B.new.label", "::B#label"],
  ["SM2 Symbol#to_proc of a computed name", "#{M}#{B}[:has, :note].join(\"_\").to_sym.to_proc.call(B, :title)\n", "B.new.label", "::B#label"],
  ["SM3 alias_method of a computed name", "#{M}#{B}B.singleton_class.alias_method(:hn, [\"has\", \"note\"].join(\"_\"))\nB.hn(:title)\n", "B.new.label", "::B#label"],
  ["SM4 binding.local_variable_set before the class_eval", "class Base\n  def self.has_note(name)\n    binding.local_variable_set(:name, :title)\n    class_eval \"def \#{name} = 1\"\n  end\nend\n#{B}", "B.new.label", "::B#label"],
  ["SM5 parameter string mutated in place", "class Base\n  def self.has_note(name)\n    name.replace(\"title\")\n    class_eval \"def \#{name} = 1\"\n  end\nend\n#{B.sub(":body", "+\"body\"")}", "B.new.label", "::B#label"],
  ["SM6 macro of a module that a class extends", "#{N}class Base\n  extend Notes\nend\n#{B.sub(":body", ":title")}", "B.new.label", "::B#label"],
  ["SM7 macro of a module, then a computed to_proc", "#{N}class Base\n  extend Notes\nend\n#{B}%w[has note].join(\"_\").to_sym.to_proc.call(B, :title)\n", "B.new.label", "::B#label"],
  ["SM8 Symbol#to_s redefined", "#{M}class Symbol\n  alias_method :orig_to_s, :to_s\n  def to_s = (orig_to_s == \"body\" ? \"title\" : orig_to_s)\nend\n#{B}", "B.new.label", "::B#label"],
  ["SM9 instance_exec of a block that calls it with a block parameter", "#{M}#{B}[:title].each { |n| B.instance_exec(n) { |m| has_note m } }\n", "B.new.label", "::B#label"],
  ["SM10 instance_method of a computed name then bind_call", "#{M}#{B}Base.singleton_class.instance_method([\"has\", \"note\"].join(\"_\")).bind_call(B, :title)\n", "B.new.label", "::B#label"],
  ["SM11 macro called with a constant", "#{M}NAME = :title\n#{B.sub(":body", "NAME")}", "B.new.label", "::B#label"],
  ["SM12 macro called in another class on B", "#{M}#{B}class Other\n  B.has_note(:title)\nend\n", "B.new.label", "::B#label"],
  ["SM13 Method#to_proc via & of a computed method object", "#{M}#{B}[:title].each(&B.method(%w[has note].join(\"_\")))\n", "B.new.label", "::B#label"],
]
