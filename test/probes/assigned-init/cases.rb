# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A def that initialize runs before it writes @x sees nil, so @x stays untyped and @y with it;
# so does a subclass whose own initialize runs in place of the one that writes @x.
BOX = "class Box\n  def initialize\n    @y = %s\n    @x = 1\n  end\n  def peek = @x\n  def y = @y\nend\n"
SUB = "class Box\n  def initialize\n    @x = 1\n  end\n  def x = @x\nend\nclass Sub < Box\n  def initialize%s\n  end\nend\n"
CASES = [
  ["AI1 control constant", format(BOX, "2"), "Box.new.y", "::Box#y"],
  ["AI2 direct call before the write", format(BOX, "peek"), "Box.new.y", "::Box#y"],
  ["AI3 instance_exec block before the write", format(BOX, "instance_exec { peek }"), "Box.new.y", "::Box#y"],
  ["AI4 tap block before the write", format(BOX, "tap { break peek }"), "Box.new.y", "::Box#y"],
  ["AI5 super runs a reader before the write",
   "class Base\n  def initialize\n    @y = peek\n  end\n  def y = @y\nend\nclass Box < Base\n  def initialize\n    super\n    @x = 1\n  end\n  def peek = @x\nend\n",
   "Box.new.y", "::Base#y"],
  ["AI6 self through tap before the write", format(BOX, "tap { break _1.peek }"), "Box.new.y", "::Box#y"],
  ["AI7 self through itself before the write", format(BOX, "itself.peek"), "Box.new.y", "::Box#y"],
  ["AI8 self through then before the write", format(BOX, "then(&:peek)"), "Box.new.y", "::Box#y"],
  ["AI9 a subclass initialize without super", format(SUB, ""), "Sub.new.x", "::Box#x"],
  ["AI10 super on one path of a subclass initialize", format(SUB, "(f)\n    super() if f"), "Sub.new(false).x", "::Box#x"],
  ["AI11 control: a subclass with no initialize of its own",
   "class Box\n  def initialize\n    @x = 1\n  end\n  def x = @x\nend\nclass Sub < Box\nend\n", "Sub.new.x", "::Box#x"]
].freeze
