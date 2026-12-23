# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A class's own variable, and a macro that makes writers by names no text gives (120.chr is "x"). The two controls must keep a type.
R="class Roots\n  def self.v = @x\n  def self.fill = @x = 1\nend\n"
N="NAMES = [120.chr.to_sym]\n"
X="Roots.fill; "
CASES=[
["c control, an ordinary class",R+N+"class Box\n  attr_accessor *NAMES\nend\n","Roots.fill; Roots.v","Roots.v"],
["c2 control, in a class method",R+N+"class Box\n  def self.take(names) = attr_accessor(*names)\n  take NAMES\nend\n","Roots.fill; Roots.v","Roots.v"],
["m module extended",R+N+"module Box\n  attr_accessor *NAMES\nend\nclass Roots\n  extend Box\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["m2 module extended outside",R+N+"module Box\n  attr_accessor *NAMES\nend\nRoots.extend(Box)\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["k Module",R+N+"class Module\n  attr_accessor *NAMES\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["k2 Object",R+N+"class Object\n  attr_accessor *NAMES\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["k3 Class",R+N+"class Class\n  attr_accessor *NAMES\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["k4 Kernel",R+N+"module Kernel\n  attr_accessor *NAMES\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["k5 BasicObject",R+N+"class BasicObject\n  attr_accessor *NAMES\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["s class << self",R+N+"class Roots\n  class << self\n    attr_accessor *NAMES\n  end\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["s2 class << self of an ancestor",N+"class Base\n  class << self\n    attr_accessor *NAMES\n  end\nend\nclass Roots < Base\n  def self.v = @x\n  def self.fill = @x = 1\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["s3 singleton_class.attr",R+N+"Roots.singleton_class.attr_accessor(*NAMES)\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["s4 singleton_class.send",R+N+"Roots.singleton_class.send(:attr_accessor, *NAMES)\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["s5 singleton_class.class_eval",R+N+"Roots.singleton_class.class_eval { attr_accessor *NAMES }\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["s6 Roots.instance_eval class",R+N+"Roots.instance_eval { class << self; attr_accessor *NAMES; end }\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["p a method given a class",R+N+"class Box\n  def self.give(k) = k.attr_accessor(*NAMES)\nend\nBox.give(Roots.singleton_class)\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["p2 class << k in a def",R+N+"class Box\n  def self.give(k)\n    class << k\n      attr_accessor *NAMES\n    end\n  end\nend\nBox.give(Roots)\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["p3 class_eval on k in an ordinary class",R+N+"class Box\n  def self.give(k) = k.class_eval { attr_accessor *NAMES }\nend\nBox.give(Roots.singleton_class)\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["q subclass of Module",R+N+"class Kind < Module\n  attr_accessor *NAMES\nend\n",X+"k=Kind.new; k.x=\"s\"; Roots.v","Roots.v"],
["q2 a class made by a kind of Module",R+N+"class Kind < Module\n  attr_accessor *NAMES\n  def v = @x\n  def fill = @x = 1\nend\n","k=Kind.new; k.fill; k.x=\"s\"; k.v","Kind#v"],
["u self.included",R+N+"module Box\n  def self.included(b) = b.singleton_class.attr_accessor(*NAMES)\nend\nclass Roots\n  include Box\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["u2 extended",R+N+"module Box\n  def make = singleton_class.attr_accessor(*NAMES)\nend\nclass Roots\n  extend Box\n  make\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["u3 class with a superclass by a call",R+N+"class Box < Class.new(Module)\n  attr_accessor *NAMES\nend\n",X+"Roots.v","Roots.v"],
["i inherited class method on a singleton",R+N+"class Box\n  def self.take = singleton_class.attr_accessor(*NAMES)\nend\nclass Roots2 < Box\n  def self.v = @x\n  def self.fill = @x = 1\n  take\nend\n","Roots2.fill; Roots2.x=\"s\"; Roots2.v","Roots2.v"],
["i2 instance_exec",R+N+"class Box\n  def self.take(k) = k.instance_exec { attr_accessor *NAMES }\nend\nBox.take(Roots.singleton_class)\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["i3 instance method of a class",R+N+"class Box\n  def initialize(k) = @k = k\n  def go = @k.send(:attr_accessor, *NAMES)\nend\nBox.new(Roots.singleton_class).go\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["i4 alias of the macro",R+N+"class Module\n  alias_method :field, :attr_accessor\nend\nclass Roots\n  class << self\n    field *NAMES\n  end\nend\n",X+"Roots.x=\"s\"; Roots.v","Roots.v"],
["i5 define_method on a class",R+N+"class Box\n  attr_accessor *NAMES\nend\nRoots.define_singleton_method(:put) { |v| Box.instance_method(:x=).bind_call(self, v) }\n",X+"(Roots.put(\"s\") rescue 0); Roots.v","Roots.v"]]
