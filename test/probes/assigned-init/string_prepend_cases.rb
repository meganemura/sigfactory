# [name, source, run-time expression, target]: the type written for the target must hold the value.
# String#prepend mixes no module in, so it leaves the write in initialize standing. A prepend of a
# value the text does not give can be a module's, and an app can define a prepend that takes a
# module's name. Either can put a module's initialize in front, which skips the write.
SKIP = "module Skip\n  def initialize; end\nend\n"
NAMED = "def self.prepend(name) = super(Object.const_get(name))"
def self.box(own = "") = "class Box\n#{own}  def initialize\n    @x = 1\n  end\n  def x = @x\nend\n"
CASES = [
  ["SP1 control: a string prepended to a string", "#{box}class Link\n  def url(s) = s.prepend(\"https://\")\nend\n", "Box.new.x", "::Box#x"],
  ["SP2 a module prepended through an argument",
   "#{box}#{SKIP}class Link\n  def add(to, what) = to.prepend(what)\nend\n", "Link.new.add(Box, Skip); Box.new.x", "::Box#x"],
  ["SP3 own prepend by name on the class", "#{SKIP}#{box("  #{NAMED}\n")}Box.prepend(\"Skip\")\n", "Box.new.x", "::Box#x"],
  ["SP4 own prepend by name through a variable",
   "#{SKIP}#{box("  #{NAMED}\n")}class Link\n  def add(to) = to.prepend(\"Skip\")\nend\n", "Link.new.add(Box); Box.new.x", "::Box#x"],
  ["SP5 prepend by name from an extended module",
   "#{SKIP}module Named\n  def prepend(name) = super(Object.const_get(name))\nend\n#{box("  extend Named\n  prepend \"Skip\"\n")}", "Box.new.x", "::Box#x"],
  ["SP6 Module reopened",
   "#{SKIP}class Module\n  alias_method :mix, :prepend\n  def prepend(name) = mix(name.is_a?(String) ? Object.const_get(name) : name)\nend\n#{box}Box.prepend(\"Skip\")\n",
   "Box.new.x", "::Box#x"],
  ["SP7 a refinement of Module",
   "#{SKIP}module Named\n  refine Module do\n    def prepend(name) = super(Object.const_get(name))\n  end\nend\nusing Named\n#{box}Box.prepend(\"Skip\")\n",
   "Box.new.x", "::Box#x"],
  ["SP8 a delegator's method_missing finds the module",
   "require \"delegate\"\n#{SKIP}#{box}class Mixer < SimpleDelegator\n  def method_missing(name, *given) = super(name, *given.map { |each| Object.const_get(each) })\nend\nclass Link\n  def add(to) = to.prepend(\"Skip\")\nend\n",
   "Link.new.add(Mixer.new(Box)); Box.new.x", "::Box#x"]
].freeze
