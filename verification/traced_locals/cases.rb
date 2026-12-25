# frozen_string_literal: true

# A local holds a literal when the def writes it, and a tracer that runs
# between two lines gives it a class, whose method the next line replaces.
# Beside test/probes/binding/cases5.rb: other spellings of the tracer, and
# other ways to use the local. In the form of bin/probe.
SET = "at.binding.local_variable_set(:zlocal, Box) if at.method_id == :named && at.lineno == LINE"
MAKERS = {
  "TracePoint.new" => ["TracePoint.new(:line) { |at| #{SET} }", "@tracer.enable"],
  "TracePoint.trace" => ["nil", "TracePoint.trace(:line) { |at| #{SET} }"],
  "a constant spelled in parts" => ["Object.const_get(\"Trace\" \"Point\").new(:line) { |at| #{SET} }", "@tracer.enable"],
  "a constant joined" => ["Object.const_get(%w[Trace Point].join).new(:line) { |at| #{SET} }", "@tracer.enable"],
  "a constant found" => ["Object.constants.find { _1.to_s.end_with?(\"cePoint\") }.then { Object.const_get(_1) }.new(:line) { |at| #{SET} }", "@tracer.enable"],
  "set_trace_func" => ["nil", "set_trace_func(proc { |event, _, line, id, bind, _| bind.local_variable_set(:zlocal, Box) if event == \"line\" && id == :named && line == LINE })"],
  "set_trace_func, sent" => ["nil", "send(\"set_trace\" \"_func\", proc { |event, _, line, id, bind, _| bind.local_variable_set(:zlocal, Box) if event == \"line\" && id == :named && line == LINE })"],
  "enable of a target" => ["TracePoint.new(:line) { |at| #{SET} }", "@tracer.enable(target: method(:named))"]
}.freeze
USES = {
  "define_method" => "zlocal.define_method(:x) { \"b\" }",
  "attr_reader" => "zlocal.attr_accessor(:x)",
  "class_eval" => "zlocal.class_eval { def x = \"b\" }",
  "alias_method" => "zlocal.alias_method(:x, :y)",
  "prepend" => "zlocal.prepend(More)",
  "send" => "zlocal.send(:define_method, :x) { \"b\" }",
  "public_send of a value" => "zlocal.public_send(@name, :x) { \"b\" }",
  "handed on" => "zmake(zlocal)",
  "in a list" => "[zlocal].each { |one| one.define_method(:x) { \"b\" } }",
  "a then" => "zlocal.then { |one| one.define_method(:x) { \"b\" } }",
  "remove_method" => "zlocal.remove_method(:x)",
  "instance_variable_set" => "zlocal.class_eval { define_method(:x) { \"b\" } }"
}.freeze
source = lambda do |made, start, use, value = "1"|
  text = "module Above\n  def x = \"c\"\nend\nclass Box\n  include Above\n  def x = 1\n  def y = \"b\"\n  def seen = x\nend\nmodule More\n  def x = \"b\"\nend\n" \
    "class Maker\n  def initialize\n    @name = :define_method\n    @tracer = #{made}\n  end\n#{"  def zmake(one) = one.define_method(:x) { \"b\" }\n" if use.include?("zmake")}  def named\n    zlocal = #{value}\n    #{start}\n    zother = 2\n    #{use}\n    zother\n  end\nend\n"
  text.gsub("LINE", (text.lines.index { _1.include?("zother = 2") } + 2).to_s)
end
run = lambda { |target| "begin; Maker.new.named; rescue NoMethodError; ensure; set_trace_func(nil); end; Box.new.#{target}" }
rows = MAKERS.flat_map { |name, (made, start)| ["x", "seen"].map { |t| ["#{name}: #{t}", source.(made, start, USES["define_method"]), run.(t), "Box##{t}"] } } +
  USES.map { |name, use| ["use, #{name}", source.(*MAKERS["TracePoint.new"], use), run.("x"), "Box#x"] } +
  USES.map { |name, use| ["use of a list, #{name}", source.(*MAKERS["TracePoint.new"], use, "[1]"), run.("x"), "Box#x"] }
CASES = rows + [["right, no tracer", source.("nil", "nil", "zlocal.to_s"), "Box.new.x", "Box#x"],
  ["right, a local that a def calls by a definer", source.("nil", "nil", "zlocal.define_method(:x) { \"b\" }"), "Box.new.x", "Box#x"]]
