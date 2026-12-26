# A local written by its name, through a Binding, with no write in the def
# that shows it. In each case `run` holds `x = 1`, and then gives `x` back,
# stores it, or passes it on. The controls leave the block alone, or only read
# through the binding.
# [name, source, run-time expression, target]
gives = ->(body, rest) { "class Q\n  def run(extra)\n    x = 1\n    #{body}\n    x\n  end\nend\n\n#{rest}" }
stores = ->(rest) { "class Q\n  def get = @v\n\n  def run(extra)\n    x = 1\n    Other.swap(extra) { }\n    @v = x\n    nil\n  end\nend\n\n#{rest}" }
other = ->(body) { "module Other\n  def self.swap(value, &blk) = #{body}\nend\n" }

THROUGH_A_BLOCK = {
  "control, the block is left alone" => "value",
  "control, the binding is only read" => "blk.binding.local_variable_get(:x)",
  "binding" => "blk.binding.local_variable_set(:x, value)",
  "send" => "blk.send(:binding).local_variable_set(:x, value)",
  "public_send" => "blk.public_send(:binding).local_variable_set(:x, value)",
  "a string for the name" => "blk.public_send(\"binding\").local_variable_set(:x, value)",
  "a proc of the name" => ":binding.to_proc.call(blk).local_variable_set(:x, value)",
  "a method object" => "blk.method(:binding).call.local_variable_set(:x, value)",
  "self is the block" => "blk.instance_exec { binding }.local_variable_set(:x, value)",
  "a string on the block" => "blk.instance_eval(\"binding\").local_variable_set(:x, value)",
  "a computed name of the writer" => "blk.binding.public_send(%w[local variable set].join(\"_\"), :x, value)",
  "a computed name of the binding" => "blk.public_send(%w[bin ding].join).local_variable_set(:x, value)",
  "two computed names" => "blk.public_send(%w[bin ding].join).public_send(%w[local variable set].join(\"_\"), :x, value)"
}.freeze

IN_ITS_OWN_FRAME = {
  "binding" => "binding.local_variable_set(:x, extra)",
  "Kernel.binding" => "Kernel.binding.local_variable_set(:x, extra)",
  "send" => "send(:binding).local_variable_set(:x, extra)",
  "a computed name" => "send(%w[bin ding].join).local_variable_set(:x, extra)",
  "handed on" => "Fill.fill(binding, extra)",
  "eval" => "eval(\"x = extra\")",
  "instance_eval" => "instance_eval(\"x = extra\")",
  "a template" => "require \"erb\"; ERB.new(\"<% x = extra %>\").result(binding)"
}.freeze
fill = "module Fill\n  def self.fill(frame, value) = frame.local_variable_set(:x, value)\nend\n"

CASES = [
  *THROUGH_A_BLOCK.flat_map do |name, body|
    [["block, given back, #{name}", gives.("Other.swap(extra) { }", other.(body)), 'Q.new.run("s")', "Q#run"],
     ["block, stored, #{name}", stores.(other.(body)), 'q = Q.new; q.run("s"); q.get', "Q#get"]]
  end,
  *IN_ITS_OWN_FRAME.map { |name, body| ["own frame, #{name}", gives.(body, fill), 'Q.new.run("s")', "Q#run"] },
  ["a lambda", gives.("Other.swap(extra, -> { })", "module Other\n  def self.swap(value, blk) = blk.binding.local_variable_set(:x, value)\nend\n"), 'Q.new.run("s")', "Q#run"],
  ["a method of the block", gives.("Other.swap(extra) { }", "module Frame\n  def frame = binding\nend\n\nProc.include(Frame)\n\n#{other.("blk.frame.local_variable_set(:x, value)")}"), 'Q.new.run("s")', "Q#run"],
  ["a parameter", "class Q\n  def go = run(1)\n\n  private\n\n  def run(x)\n    Other.swap(\"s\") { }\n    x\n  end\nend\n\n#{other.("blk.binding.local_variable_set(:x, value)")}", "Q.new.go", "Q#run"],
  ["passed on", "class Q\n  def get = @v\n\n  def run(extra)\n    x = 1\n    Other.swap(extra) { }\n    keep(x)\n    nil\n  end\n\n  private\n\n  def keep(v)\n    @v = v\n  end\nend\n\n#{other.("blk.binding.local_variable_set(:x, value)")}", 'q = Q.new; q.run("s"); q.get', "Q#get"],
  ["a bare super", "class P\n  def get = @v\n\n  private\n\n  def run(x)\n    @v = x\n  end\nend\n\nclass Q < P\n  def go = run(1)\n\n  private\n\n  def run(x)\n    Other.swap(\"s\") { }\n    super\n  end\nend\n\n#{other.("blk.binding.local_variable_set(:x, value)")}", "q = Q.new; q.go; q.get", "P#get"],
  ["a tracer, no block in the def", gives.("[extra].size", "module Spy\n  def self.on(value) = TracePoint.new(:line) { |tp| tp.binding.local_variable_set(:x, value) if tp.method_id == :run }.enable { Q.new.run(value) }\nend\n"), 'Spy.on("s")', "Q#run"],
  ["set_trace_func, no block in the def", gives.("[extra].size", "module Spy\n  def self.on(value)\n    set_trace_func(proc { |event, _, _, id, frame, _| frame.local_variable_set(:x, value) if event == \"line\" && id == :run })\n    Q.new.run(value)\n  ensure\n    set_trace_func(nil)\n  end\nend\n"), 'Spy.on("s")', "Q#run"]
].freeze
