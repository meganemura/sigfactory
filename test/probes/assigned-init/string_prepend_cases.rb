# [name, source, run-time expression, target]: the type written for the target must hold the value.
# String#prepend mixes no module in, so it leaves the write in initialize standing. A prepend of a
# value the text does not give can be a module's, and that module can skip the write.
BOX = "class Box\n  def initialize\n    @x = 1\n  end\n  def x = @x\nend\n"
CASES = [
  ["SP1 control: a string prepended to a string", "#{BOX}class Link\n  def url(s) = s.prepend(\"https://\")\nend\n", "Box.new.x", "::Box#x"],
  ["SP2 a module prepended through an argument",
   "#{BOX}module Skip\n  def initialize; end\nend\nclass Link\n  def add(to, what) = to.prepend(what)\nend\n",
   "Link.new.add(Box, Skip); Box.new.x", "::Box#x"]
].freeze
