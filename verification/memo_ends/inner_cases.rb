# What `x ||= value` gives where it is NOT the end of a body, and the lists
# of cases.rb read without a memo. None needs a switch.
#
#   bundle exec bin/probe PATH/inner_cases.rb
S = "  def set = (@y = :s)\n"
Y = "q = Q.new; q.set; q.get"
CASES = [
  ["ivar: a call on it, ordinary", "class Q\n#{S}  def get = (@y ||= \"all\").downcase\nend\n", Y, "Q#get"],
  ["ivar: a call on it, old value from a parameter", "class Q\n  def initialize(y) = (@y = y)\n  def get = (@y ||= \"all\").downcase\nend\n", "Q.new(:s).get", "Q#get"],
  ["ivar: a call on it, old value from a list", "class Q\n  def pick(v) = (@y = v.first)\n  def get = (@y ||= \"all\").downcase\nend\n", "q = Q.new; q.pick([:s]); q.get", "Q#get"],
  ["ivar: a guard, then a call on it", "class Q\n#{S}  def get\n    return nil if @z\n    (@y ||= \"all\").downcase\n  end\nend\n", Y, "Q#get"],
  ["ivar: kept in another variable", "class Q\n#{S}  def fill = (@x = (@y ||= \"all\"))\n  def get = @x\nend\n", "q = Q.new; q.set; q.fill; q.get", "Q#get"],
  ["ivar: an argument", "class Q\n#{S}  def get = same((@y ||= \"all\"))\n  private def same(v) = v\nend\n", Y, "Q#get"],
  ["ivar: a local, then a call", "class Q\n#{S}  def get\n    v = (@y ||= \"all\")\n    v.downcase\n  end\nend\n", Y, "Q#get"],
  ["ivar: the statement, then a plain read", "class Q\n#{S}  def get\n    @y ||= \"all\"\n    @y.downcase\n  end\nend\n", Y, "Q#get"],
  ["ivar: +=", "class Q\n  def set = (@y = 1.5)\n  def get = (@y ||= 0) + 1\nend\n", Y, "Q#get"],
  ["ivar: &&=", "class Q\n#{S}  def get = (@y &&= @y).inspect\nend\n", "q = Q.new; q.get", "Q#get"],
  ["class variable", "class Q\n  @@y = nil\n  def set = (@@y = :s)\n  def get = (@@y ||= \"all\").downcase\nend\n", Y, "Q#get"],
  ["global", "class Q\n  def set = ($yy = :s)\n  def get = ($yy ||= \"all\").downcase\nend\n", Y, "Q#get"],
  ["a hash's key", "class Q\n  def set = (h[:a] = :s)\n  def h = (@h ||= {})\n  def get = (h[:a] ||= \"all\").downcase\nend\n", Y, "Q#get"],
  ["a local hash's key", "class Q\n  def get\n    h = { a: :s }\n    (h[:a] ||= \"all\").downcase\n  end\nend\n", "Q.new.get", "Q#get"],
  ["an attribute", "class Q\n  attr_accessor :y\n#{S}  def get = (self.y ||= \"all\").downcase\nend\n", Y, "Q#get"],
  ["an attribute with its own reader", "class Q\n  attr_writer :y\n  def y = :s\n  def get = (self.y ||= \"all\").downcase\nend\n", "Q.new.get", "Q#get"],
  ["an own writer, what the assignment gives", "class Q\n  def y=(v)\n    @y = v.to_sym\n  end\n  def get = (self.y = \"all\")\nend\n", "Q.new.get", "Q#get"],
  ["class level", "class Q\n  def self.set = (@y = :s)\n  def self.get = (@y ||= \"all\").downcase\nend\n", "Q.set; Q.get", "Q.get"],
  ["control: no other write", "class Q\n  def get = (@y ||= \"all\").downcase\nend\n", "Q.new.get", "Q#get"],

  ["list: split in initialize, read plainly", "class Q\n  def initialize = (@x = \"a,b\".split(\",\"))\n  def get = @x\n  def add\n    rows = get\n    rows << 5\n  end\nend\n", "q = Q.new; q.add; q.get", "Q#get"],
  ["list: group_by in initialize", "class Q\n  def initialize = (@x = %w[a b].group_by { |v| v.size })\n  def get = @x\n  def add = get[1] = 5\nend\n", "q = Q.new; q.add; q.get", "Q#get"],
  ["list: Hash.new(0) in initialize", "class Q\n  def initialize = (@x = Hash.new(0))\n  def get = @x\n  def add = get[:a] = \"s\"\nend\n", "q = Q.new; q.add; q.get", "Q#get"],
  ["list: tap in initialize", "class Q\n  def initialize = (@x = [1, 2].map { |v| v + 1 }.tap { |r| r << \"s\" })\n  def get = @x\nend\n", "Q.new.get", "Q#get"],
  ["list: tap, no variable", "class Q\n  def get = [1, 2].map { |v| v + 1 }.tap { |r| r << \"s\" }\nend\n", "Q.new.get", "Q#get"],
  ["list: a method's own list, stored in by its caller", "class Q\n  def get = \"a,b\".split(\",\")\n  def all\n    rows = get\n    rows << 5\n    rows\n  end\nend\n", "Q.new.all", "Q#all"],
  ["list: another variable of the same list", "class Q\n  def initialize\n    @x = \"a,b\".split(\",\")\n    @z = @x\n  end\n  def add = @z << 5\n  def get = @x\nend\n", "q = Q.new; q.add; q.get", "Q#get"]
].freeze
