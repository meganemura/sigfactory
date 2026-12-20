# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A subclass initialize settles a variable its parent writes only by reaching that write through super
# on every path, before self, a read, or a return can let a reader see it unset.
BASE = "class Box\n  def initialize(*)\n    @x = 1\n  end\n  def x = @x\nend\nclass Sub < Box\n  def initialize\n%s\n  end\n%s\nend\n"
CASES = [
  ["SI1 super first stays typed", format(BASE, "    super(1)\n    @y = 2", ""), "Sub.new.x", "::Box#x"],
  ["SI2 super after a write of another variable", format(BASE, "    @y = 2\n    super(1)", ""), "Sub.new.x", "::Box#x"],
  ["SI3 a reader on self before super", format(BASE, "    @y = x\n    super(1)", "  def y = @y"), "Sub.new.y", "Sub#y"],
  ["SI4 super in one branch", format(BASE, "    super(1) if $f", ""), "Sub.new.x", "::Box#x"],
  ["SI5 super in a block", format(BASE, "    [1].each { super(1) }", ""), "Sub.new.x", "::Box#x"],
  ["SI6 self handed out before super", format(BASE, "    $seen = self\n    super(1)", ""), "Sub.new.x", "::Box#x"],
  ["SI7 a middle class skips super", "class Box\n  def initialize\n    @x = 1\n  end\n  def x = @x\nend\nclass Mid < Box\n  def initialize; end\nend\nclass Sub < Mid\n  def initialize\n    super\n  end\nend\n", "Sub.new.x", "::Box#x"],
  ["SI8 return before super", format(BASE, "    return if $f.nil?\n    super(1)", ""), "Sub.new.x", "::Box#x"],
  ["SI9 a subclass override read before the parent's write", "class Box\n  def initialize\n    @y = peek\n    @x = 1\n  end\n  def peek = 0\n  def y = @y\n  def x = @x\nend\nclass Sub < Box\n  def initialize\n    super\n  end\n  def peek = @x\nend\n", "Sub.new.y", "::Box#y"],
  ["SI10 subclass initialize default param reads unset @x before super", "class Box\n  def initialize\n    @x = 1\n  end\n  def x = @x\nend\nclass Sub < Box\n  def initialize(_ = leak(@x))\n    super()\n  end\n  private\n  def leak(v)\n    $leaked = v\n  end\nend\n", "Sub.new; $leaked", "Sub#leak"],
  ["SI11 own initialize default param reads unset @x before the write", "class Box\n  def initialize(_ = leak(@x))\n    @x = 1\n  end\n  def x = @x\n  private\n  def leak(v)\n    $leaked = v\n  end\nend\n", "Box.new; $leaked", "Box#leak"]
].freeze
