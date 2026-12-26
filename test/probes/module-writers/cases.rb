# [name, source, run-time expression, target]: the type written for the target must hold the value.
# An attribute writer of a module: which objects it can run on. The controls (n, w26, w32) must keep a type.
SRC="module N\n  def w = @x = \"s\"\nend\n\nmodule M\n  include N\nend\n\nmodule O\n  attr_writer :x\nend\n\nclass Box\n  include N\n  def initialize = @x = 1\n  def v = @x\nend\n"
NC=[["n",SRC,"Box.new.v","Box#v"],["n2",SRC.sub("module M\n  include N\nend\n\n",""),"Box.new.v","Box#v"],["n3",SRC.sub("module O\n  attr_writer :x\nend\n\n",""),"Box.new.v","Box#v"],["n var",SRC,"Box.new.instance_variable_get(:@x)","Box@x"]]
B="module O\n  attr_writer :x\nend\nclass Box\n  def initialize = @x = 1\n  def v = @x\nend\n"
CASES = NC + [["w1 extend",B+"class T\n  def go(b) = b.extend(O)\nend\n","b=Box.new; T.new.go(b); b.x=\"s\"; b.v","Box#v"],["w2 send include",B+"Box.send(:include, O)\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],["w3 include outside",B+"Box.include(O)\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w4 computed",B+"Box.include(Object.const_get([\"\",\"O\"].join))\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],["w5 bind",B+"class T\n  def go(b) = O.instance_method(:x=).bind_call(b, \"s\")\nend\n","b=Box.new; T.new.go(b); b.v","Box#v"],
["w6 Object",B+"class Object\n  include O\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],["w7 Kernel",B+"module Kernel\n  attr_writer :x\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],["w8 Object.include",B+"Object.include(O)\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],["w9 singleton_class",B+"class T\n  def go(b) = b.singleton_class.include(O)\nend\n","b=Box.new; T.new.go(b); b.x=\"s\"; b.v","Box#v"],["w10 module in module later",B+"module P\nend\nclass Box\n  include P\nend\nP.include(O)\nclass Box\n  include P\nend\n","b=Box.new; b.extend(P); b.x=\"s\"; b.v","Box#v"],["w11 Struct has Enumerable","module Enumerable\n  attr_writer :x\nend\nclass Box < Struct.new(:a)\n  def set = @x = 1\n  def v = @x\nend\n","b=Box.new(1); b.set; b.x=\"s\"; b.v","Box#v"],
["w12 Comparable below String","module Comparable\n  attr_writer :x\nend\nclass Box < String\n  def set = @x = 1\n  def v = @x\nend\n","b=Box.new(\"\"); b.set; b.x=\"s\"; b.v","Box#v"],
["w13 ObjectMixin","require \"pp\"\nmodule PP::ObjectMixin\n  attr_writer :x\nend\nclass Box\n  def initialize = @x = 1\n  def v = @x\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w14 a subclass mixes in",B+"class Lid < Box\n  include O\nend\n","b=Lid.new; b.x=\"s\"; b.v","Box#v"],
["w15 a second name",B+"Q = O\nclass Box\n  include Q\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w16 Class.new",B+"Lid = Class.new(Box) { include O }\n","b=Lid.new; b.x=\"s\"; b.v","Box#v"],
["w17 Module.new",B+"P = Module.new { include O }\nclass Box\n  include P\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w18 included hook","module O\n  attr_writer :x\nend\nmodule P\n  def self.included(b) = b.include(O)\nend\nclass Box\n  include P\n  def initialize = @x = 1\n  def v = @x\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w19 singleton of an object",B+"class T\n  def go(b)\n    class << b\n      include O\n    end\n  end\nend\n","b=Box.new; T.new.go(b); b.x=\"s\"; b.v","Box#v"],
["w20 define_method",B+"Box.define_method(:put, O.instance_method(:x=))\n","b=Box.new; b.put(\"s\"); b.v","Box#v"],
["w21 refine",B+"module R\n  refine(Box) { import_methods O }\nend\nusing R\nclass T\n  def go(b) = b.x = \"s\"\nend\n","b=Box.new; (T.new.go(b) rescue 0); b.v","Box#v"],
["w22 class_eval",B+"Box.class_eval { include O }\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w23 append_features",B+"O.send(:append_features, Box)\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w24 string",B+"Box.class_eval(\"include O\")\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w25 module_function-like list",B+"[O].each { |m| Box.include(m) }\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w26 control, nothing mixes it in",B,"Box.new.v","Box#v"],
["w27 a second name outside",B+"Q = O\nBox.include(Q)\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w28 const_set",B+"Object.const_set(:Q, O)\nclass Box\n  include Q\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w29 const_set computed",B+"Object.const_set([\"\",\"Q\"].join, O)\nclass Box\n  include Q\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w30 several",B+"Q, R = O, 1\nclass Box\n  include Q\nend\n","b=Box.new; b.x=\"s\"; b.v","Box#v"],
["w31 bind",B+"Q = O\nQ.instance_method(:x=).bind_call($b = Box.new, \"s\")\n","$b.v","Box#v"],
["w32 a new module",B+"Q = Module.new\nclass Box\n  include Q\nend\n","Box.new.v","Box#v"]
]
# The same with another host of the module, which the text shows.
HOST = "class Lid\n  include O\nend\n"
CASES.concat(CASES.select { _2.include?("module O\n") }.map { |name, source, run, target| ["#{name}, with a host", source.sub("class Box\n", HOST + "class Box\n"), run, target] })
