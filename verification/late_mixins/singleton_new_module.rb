# [name, source, run-time expression, target]: a module that goes on the class itself. The type written for the target must hold the value.
B = "class Base\n  def self.size = 1\nend\n%sclass Small < Base\n%s\nend\nclass Use\n  def go = Small.size\nend\n"
M = "module Late\n  def size = \"late\"\nend\n"
CASES = [
 ["SI named", format(B, M, "  singleton_class.include(Late)")],
 ["SI named, self", format(B, M, "  self.singleton_class.include(Late)")],
 ["SI sent", format(B, M, "  singleton_class.send(:include, Late)")],
 ["SI class<<self", format(B, M, "  class << self\n    include Late\n  end")],
 ["SI class<<self new", format(B, "", "  class << self\n    include(Module.new { def size = \"late\" })\n  end")],
 ["SI prepend named", format(B, M, "  singleton_class.prepend(Late)")],
 ["SI prepend new", format(B, "", "  singleton_class.prepend(Module.new { def size = \"late\" })")],
 ["SI include new", format(B, "", "  singleton_class.include(Module.new { def size = \"late\" })")],
 ["SI outside named", format(B, M, "") + "Small.singleton_class.include(Late)\n"],
 ["SI outside new", format(B, "", "") + "Small.singleton_class.include(Module.new { def size = \"late\" })\n"],
 ["SI local", format(B, "", "  late = Module.new { def size = \"late\" }\n  singleton_class.include(late)")],
 ["SI define_method", format(B, "", "  singleton_class.include(Module.new { define_method(:size) { \"late\" } })")],
 ["SI class_eval", format(B, "", "  singleton_class.class_eval { def size = \"late\" }")],
 ["SI instance side", "class Base\n  def size = 1\nend\nclass Small < Base\n  include(Module.new { def size = \"late\" })\nend\nclass Use\n  def go = Small.new.size\nend\n"],
 ["SI instance prepend", "class Base\n  def size = 1\nend\nclass Small < Base\n  prepend(Module.new { def size = \"late\" })\nend\nclass Use\n  def go = Small.new.size\nend\n"],
].map { |n, s| [n, s, "Use.new.go", "::Use#go"] }
