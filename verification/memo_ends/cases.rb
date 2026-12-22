# A method that ends with `@x ||= value`, typed from the variable's decided
# type without nil and false, joined with the value's: ways the old value or
# the value may be of another type. Each `plain:` row is the same variable
# read by `def get = @x`, so a hole of the variable's own type shows there.
#
#   bundle exec bin/probe --env SIGFACTORY_IVAR_MEMO=1 PATH/cases.rb
M = "def get = (@x ||= 1)"
P = "def get = @x"
pair = ->(name, source, expr, target = "Q#get") { [[name, source.sub("GET", M), expr, target], ["plain: #{name}", source.sub("GET", P), expr, target]] }
CASES = [
  # The same method on another object: a module's own variable
  *pair.("module_function", "module Q\n  module_function\n  GET\n  def self.set = (@x = \"s\")\nend\n", "Q.set; Q.get"),
  *pair.("extend self", "module Q\n  extend self\n  GET\n  def self.set = (@x = \"s\")\nend\n", "Q.set; Q.get"),
  *pair.("a class extended with the module", "module Q\n  GET\nend\nclass R\n  extend Q\n  def self.set = (@x = \"s\")\nend\n", "R.set; R.get"),
  *pair.("a class extended, the write in class << self", "module Q\n  GET\nend\nclass R\n  extend Q\n  class << self\n    def set = (@x = \"s\")\n  end\nend\n", "R.set; R.get"),
  *pair.("a class body writes, extended", "module Q\n  GET\nend\nclass R\n  @x = \"s\"\n  extend Q\nend\n", "R.get"),
  *pair.("a concern's class_methods", "module Q\n  GET\nend\nmodule C\n  def self.included(base)\n    base.extend(Q)\n    base.instance_variable_set(:@x, \"s\")\n  end\nend\nclass R; include C; end\n", "R.get"),

  # Writes through an attribute writer, from another class
  *pair.("a writer: ||= from outside", "class Q\n  attr_accessor :x\n  GET\nend\nclass W; def go(q) = (q.x ||= \"s\"); end\n", "q = Q.new; W.new.go(q); q.get"),
  *pair.("a writer: a multiple assignment", "class Q\n  attr_accessor :x\n  GET\nend\nclass W\n  def go(q)\n    q.x, _ = \"s\", 1\n  end\nend\n", "q = Q.new; W.new.go(q); q.get"),
  *pair.("a writer: a for loop", "class Q\n  attr_accessor :x\n  GET\nend\nclass W\n  def go(q)\n    for q.x in [\"s\"] do end\n  end\nend\n", "q = Q.new; W.new.go(q); q.get"),
  *pair.("a writer: a rescue", "class Q\n  attr_accessor :x\n  GET\nend\nclass W\n  def go(q)\n    raise \"a\"\n  rescue => q.x\n    1\n  end\nend\n", "q = Q.new; W.new.go(q); q.get.is_a?(Integer) ? 1 : q.get"),
  *pair.("a pattern writes a local first", "class Q\n  GET\n  def set(v)\n    v => y\n    @x = y\n  end\nend\n", "q = Q.new; q.set(\"s\"); q.get"),

  # What `||=` gives where it stands inside another expression
  ["inner: @x ||= @y ||= 1", "class Q\n  def set = (@y = \"s\")\n  def get = (@x ||= (@y ||= 1))\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: @x = (@y ||= 1), read plainly", "class Q\n  def set = (@y = \"s\")\n  def fill = (@x = (@y ||= 1))\n  def get = @x\nend\n", "q = Q.new; q.set; q.fill; q.get"],
  ["inner: a local of it", "class Q\n  def set = (@y = \"s\")\n  def get\n    v = (@y ||= 1)\n    v\n  end\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: a list of it", "class Q\n  def set = (@y = \"s\")\n  def get = [(@y ||= 1)]\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: a call on it", "class Q\n  def set = (@y = \"s\")\n  def get = (@y ||= 1).itself\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: the end of a branch", "class Q\n  def set = (@y = \"s\")\n  def get(on = true)\n    if on\n      @y ||= 1\n    else\n      2\n    end\n  end\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: a begin around it", "class Q\n  def set = (@y = \"s\")\n  def get\n    begin\n      @y ||= 1\n    end\n  end\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: a return of it", "class Q\n  def set = (@y = \"s\")\n  def get\n    return (@y ||= 1)\n  end\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: an argument that a private method gives back", "class Q\n  def set = (@y = \"s\")\n  def get = same((@y ||= 1))\n  private def same(v) = v\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: after a statement", "class Q\n  def set = (@y = \"s\")\n  def get\n    set\n    @y ||= 1\n  end\nend\n", "Q.new.get"],
  ["inner: a ternary's side", "class Q\n  def set = (@y = \"s\")\n  def get(on = true) = on ? (@y ||= 1) : 2\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: @x &&= in a memo", "class Q\n  def set = (@y = \"s\")\n  def get = (@x ||= (@y &&= @y))\nend\n", "q = Q.new; q.set; q.get"],
  ["inner: a local memo", "class Q\n  def get(v = \"s\")\n    w = v\n    w ||= 1\n  end\nend\n", "Q.new.get"],

  # The value ends another way
  ["value: a return inside", "class Q\n  def get = (@x ||= [1].each { |v| return \"s\" if v == 1 }.size)\nend\n", "Q.new.get"],
  ["value: a return in begin", "class Q\n  def get(on = true)\n    @x ||= begin\n      return \"s\" if on\n      1\n    end\n  end\nend\n", "Q.new.get"],
  ["value: a break", "class Q\n  def get = (@x ||= loop { break \"s\" })\nend\n", "Q.new.get"],
  ["value: a break from count", "class Q\n  def get = (@x ||= [1].count { break \"s\" })\nend\n", "Q.new.get"],
  ["value: rescue modifier", "class Q\n  def get = (@x ||= (Integer(\"z\") rescue \"s\"))\nend\n", "Q.new.get"],
  ["value: a method that a subclass overrides", "class Q\n  def get = (@x ||= calc)\n  def calc = 1\nend\nclass R < Q; def calc = \"s\"; end\n", "R.new.get"],
  ["value: self", "class Q\n  def get = (@x ||= itself)\nend\nclass R < Q; end\n", "R.new.get.class.new"],
  ["value: writes the variable itself", "class Q\n  def get = (@x ||= fill)\n  def fill\n    @x = \"s\"\n    1\n  end\nend\n", "q = Q.new; q.fill; q.get"],
  ["value: catch and throw", "class Q\n  def get = (@x ||= catch(:a) { throw :a, \"s\"; 1 })\nend\n", "Q.new.get"],

  # nil, false, and true
  ["bool: false, then a text", "class Q\n  def off = (@x = false)\n  def on = (@x = true)\n  def get = (@x ||= \"v\")\nend\n", "q = Q.new; q.on; q.get"],
  ["bool: a comparison", "class Q\n  def set(v) = (@x = v.nil?)\n  def get = (@x ||= \"v\")\nend\n", "q = Q.new; q.set(nil); q.get"],
  ["bool: the value is false", "class Q\n  def get = (@x ||= 1.zero?)\nend\n", "Q.new.get"],
  ["bool: only nil is written", "class Q\n  def reset = (@x = nil)\n  def get = (@x ||= nil)\nend\n", "Q.new.get"],

  # A collection that the method hands out
  ["list: made by a call, stored in through the method", "class Q\n  def get = (@x ||= [1, 2].map { |v| v + 1 })\n  def add = get.unshift(\"s\")\nend\n", "q = Q.new; q.add; q.get"],
  ["list: a literal, stored in through the method", "class Q\n  def get = (@x ||= [1])\n  def add = get.unshift(\"s\")\nend\n", "q = Q.new; q.add; q.get"],
  ["list: stored in by another class", "class Q\n  def get = (@x ||= [1, 2].map { |v| v + 1 })\nend\nclass W; def go(q) = q.get.unshift(\"s\"); end\n", "q = Q.new; W.new.go(q); q.get"],
  ["list: Hash.new(0)", "class Q\n  def get = (@x ||= Hash.new(0))\n  def add = get[:a] = \"s\"\nend\n", "q = Q.new; q.add; q.get"],
  ["list: group_by", "class Q\n  def get = (@x ||= %w[a b].group_by { |v| v.size })\n  def add = get[1] = 5\nend\n", "q = Q.new; q.add; q.get"],
  ["list: split, stored in under a local", "class Q\n  def get = (@x ||= \"a,b\".split(\",\"))\n  def add\n    rows = get\n    rows << 5\n  end\nend\n", "q = Q.new; q.add; q.get"],
  ["list: tap in the value", "class Q\n  def get = (@x ||= [1, 2].map { |v| v + 1 }.tap { |r| r << \"s\" })\nend\n", "Q.new.get"],
  ["list: a begin that builds it", "class Q\n  def get\n    @x ||= begin\n      rows = [1, 2].map { |v| v + 1 }\n      rows << \"s\"\n      rows\n    end\n  end\nend\n", "Q.new.get"],
  ["list: control, no store", "class Q\n  def get = (@x ||= [1, 2].map { |v| v + 1 })\nend\n", "Q.new.get"],
  ["list: control, a String added to a String list", "class Q\n  def get = (@x ||= \"a,b\".split(\",\"))\n  def add = get << \"c\"\nend\n", "q = Q.new; q.add; q.get"]
].freeze
