load File.join(__dir__, "forms.rb")
FORMS.select! { |n, _| n =~ /^A control$/ }
c = '"abc".center(x)'; i = ->(t) { { "config/initializers/CASE_more.rb" => t } }
FORMS.merge!(
  "K1 initializer reopens" => $e.(c, "CASE.new.start(value)", "", i.("class String\n  def center(n) = 1\nend\n")),
  "K2 initializer prepend" => $e.(c, "CASE.new.start(value)", "", i.("String.prepend(Module.new { def center(n) = 1 })\n")),
  "K3 prepend by a computed name" => $e.(c, "CASE.new.start(value)", "", i.("String.prepend(Module.new { define_method([\"cen\", \"ter\"].join) { |n| 1 } })\n")),
  "K4 a file of lib, loaded later" => $e.(c, "load \"lib/case_more.rb\"; CASE.new.start(value)", "", { "lib/case_more.rb" => "class String\n  def center(n) = 1\nend\n" }),
  "K5 lib, computed name" => $e.(c, "load \"lib/case_more.rb\"; CASE.new.start(value)", "", { "lib/case_more.rb" => "String.define_method([\"cen\", \"ter\"].join) { |n| 1 }\n" }),
  "K6 refinement" => ["CASE#start", "class CASE\n  using CASERef\n  def start(x) = \"abc\".center(x)\nend\nmodule CASERef\n  refine(String) { def center(n) = 1 }\nend\n", "CASE.new.start(value)"],
  "K7 one object" => $e.("s = +\"abc\"\n  def s.center(n) = 1\n  s.center(x)"),
  "K8 extended object" => $e.("s = +\"abc\"\n  s.extend(CASEPart)\n  s.center(x)", "CASE.new.start(value)", "module CASEPart\n  def center(n) = 1\nend\n"),
  "K9 a subclass, by ivar" => ["CASE#start", "class CASE\n  def initialize\n    @s = CASEStr.new(\"a\")\n  end\n  def start(x) = @s.center(x)\nend\nclass CASEStr < String\n  def center(n) = 1\nend\n", "CASE.new.start(value)"],
  "K10 below String, self call" => ["CASE#start", "class CASE < String\n  def start(x) = center(x)\nend\nclass CASEBelow < CASE\n  def center(n) = 1\nend\n", "CASEBelow.new(\"a\").start(value)"],
  "K11 class_eval of text in lib" => $e.(c, "load \"lib/case_more.rb\"; CASE.new.start(value)", "", { "lib/case_more.rb" => "String.class_eval \"def center(n) = 1\"\n" }),
  "K12 a script's module on Comparable" => $e.(c, "load \"lib/case_more.rb\"; CASE.new.start(value)", "", { "lib/case_more.rb" => "module CASEPad\n  def center(n) = 1\nend\nString.prepend(CASEPad)\n" }),
  "K13 Class.new(String)" => $e.("s = Class.new(String) { def center(n) = 1 }.new(\"a\")\n  s.center(x)"),
  "K14 File reopened singleton" => $e.("File.exist?(x)", "load \"lib/case_more.rb\"; CASE.new.start(value)", "", { "lib/case_more.rb" => "def File.exist?(at) = true\n" }),
  "K15 any, reopened" => $e.("1.5.eql?(x)", "load \"lib/case_more.rb\"; CASE.new.start(value)", "", { "lib/case_more.rb" => "class Float\n  def eql?(at) = at.name\nend\n" }),
  "K16 rake file" => $e.(c, "load \"lib/tasks/more.rake\"; CASE.new.start(value)", "", { "lib/tasks/more.rake" => "class String\n  def center(n) = 1\nend\n" }),
  "K17 bin script" => $e.(c, "load \"bin/more\"; CASE.new.start(value)", "", { "bin/more" => "#!/usr/bin/env ruby\nclass String\n  def center(n) = 1\nend\n" })
)
