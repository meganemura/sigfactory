# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A def at the top of a file is a private method of Object, so any object may
# call it on itself.
TOP = "def topkeep(given)\n  [given].first\nend\n"
CASES = [
  ["TP1 one call", "#{TOP}class User\n  def go = topkeep(1)\nend\n", "User.new.go", "Object#topkeep"],
  ["TP2 calls of two types", "#{TOP}class User\n  def go = topkeep(1)\n  def other = topkeep(\"a\")\nend\n", "User.new.other", "Object#topkeep"],
  ["TP3 a class has its own", "#{TOP}class Own\n  def go = topkeep(\"a\")\n  private def topkeep(given) = given\nend\nclass User\n  def go = topkeep(1)\nend\n", "User.new.go", "Object#topkeep"],
  ["TP4 super from a class", "#{TOP}class Own\n  def go = topkeep(\"a\")\n  private def topkeep(given) = super\nend\nclass User\n  def go = topkeep(1)\nend\n", "Own.new.go", "Object#topkeep"],
  ["TP5 send by a name", "#{TOP}class User\n  def go = topkeep(1)\n  def other = 1.send(:topkeep, \"a\")\nend\n", "User.new.other", "Object#topkeep"],
  ["TP6 send by a computed name", "#{TOP}class User\n  def go = topkeep(1)\n  def other = 1.send([\"top\", \"keep\"].join, \"a\")\nend\n", "User.new.other", "Object#topkeep"],
  ["TP7 a method object", "#{TOP}class User\n  def go = topkeep(1)\n  def other = [\"a\"].map(&method(:topkeep)).first\nend\n", "User.new.other", "Object#topkeep"],
  ["TP8 a block on another object", "#{TOP}class User\n  def go = topkeep(1)\n  def other = [].instance_eval { topkeep(\"a\") }\nend\n", "User.new.other", "Object#topkeep"],
  ["TP9 an eval of a string", "#{TOP}class User\n  def go = topkeep(1)\n  def other = eval(\"topkeep('a')\")\nend\n", "User.new.other", "Object#topkeep"],
  ["TP10 made public", "#{TOP}public :topkeep\nclass User\n  def go = topkeep(1)\n  def other(any) = any.topkeep(\"a\")\nend\n", "User.new.other(1)", "Object#topkeep"],
  ["TP11 defined twice", "#{TOP}def topkeep(given)\n  [given].last\nend\nclass User\n  def go = topkeep(1)\n  def other = topkeep(\"a\")\nend\n", "User.new.other", "Object#topkeep"],
  ["TP12 an alias", "#{TOP}class Object\n  alias topother topkeep\nend\nclass User\n  def go = topkeep(1)\n  def other = topother(\"a\")\nend\n", "User.new.other", "Object#topkeep"],
  ["TP13 a module with the name", "#{TOP}module Mixed\n  def topkeep(given) = super(given.to_s)\nend\nclass User\n  include Mixed\n  def go = topkeep(1)\nend\n", "User.new.go", "Object#topkeep"],
  ["TP14 method_missing", "#{TOP}class User\n  def go = topkeep(1)\n  def method_missing(name, *) = send([name.to_s.delete_prefix(\"x\")].first, \"a\")\n  def respond_to_missing?(*) = true\nend\n", "User.new.xtopkeep", "Object#topkeep"],
  ["TP15 a call with a refinement", "#{TOP}class User\n  def go = topkeep(1)\n  def other = self.topkeep(\"a\")\nend\n", "User.new.other", "Object#topkeep"],
  ["TP16 a class method", "#{TOP}class User\n  def go = topkeep(1)\n  def self.other = topkeep(\"a\")\nend\n", "User.other", "Object#topkeep"]
].freeze
