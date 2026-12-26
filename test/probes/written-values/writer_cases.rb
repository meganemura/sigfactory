# frozen_string_literal: true
# The value of an attribute's write is the collection the writer was given,
# after the writer ran, and the writer may have filled it.
JAR = "class Jar\n  def []=(_name, given)\n    given[:path] = 5 if given.is_a?(Hash)\n  end\n  def list=(given)\n    given.push(5)\n  end\n  attr_accessor :kept\n  def grow = kept.push(5)\nend\n"
CASES = [
  ["AW index hash", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    @jar[:a] = { value: \"x\" }\n  end\nend\n", "Q.new.get"],
  ["AW attr list", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    @jar.list = [\"x\"]\n  end\nend\n", "Q.new.get"],
  ["AW from def", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def opts = { value: \"x\" }\n  def get\n    @jar[:a] = opts\n  end\nend\n", "Q.new.get"],
  ["AW via if", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    if @jar\n      @jar.list = [\"x\"]\n    end\n  end\nend\n", "Q.new.get"],
  ["AW kept", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    @jar.kept = [\"x\"]\n  ensure\n    @jar.grow\n  end\nend\n", "Q.new.get"],
  ["AW ivar", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    @held = (@jar.list = [\"x\"])\n    @held\n  end\nend\n", "Q.new.get"],
  ["AW chained", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    (@jar.list = [\"x\"]).first(2)\n  end\nend\n", "Q.new.get"],
  ["AW size control", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    @jar.list = [\"x\"]\n    \"s\"\n  end\nend\n", "Q.new.get"],
  ["AW hash store control", "class Q\n  def get\n    (h = {})[:a] = \"x\"\n  end\nend\n", "Q.new.get"],
  ["AW multiple", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    @jar.list, _x = [\"x\"], 1\n  end\nend\n", "Q.new.get"],
  ["AW or", JAR + "class Q\n  def initialize = @jar = Jar.new\n  def get\n    @jar.kept ||= [\"x\"]\n  ensure\n    @jar.grow\n  end\nend\n", "Q.new.get"],
  ["AW default block", "class Q\n  def initialize = @rows = Hash.new { |rows, key| rows[key] = [] }\n  def get\n    @rows[:a].push(5)\n    @rows[:a].first\n  end\nend\n", "Q.new.get"],
  ["AW default block def", "class Q\n  def get = Hash.new { |rows, key| rows[key] = [] }\nend\n", "Q.new.get.tap { _1[:a].push(5) }"],
  ["AW filling hash", "class Hash\n  alias store_as_is []=\n  def []=(key, given)\n    given.push(5) if given.is_a?(Array)\n    store_as_is(key, given)\n  end\nend\nclass Q\n  def get\n    Hash.new { |rows, key| rows[key] = [\"x\"] }[:a]\n  end\nend\n", "Q.new.get"],
  ["AW local hash", "class Q\n  def get\n    rows = {}\n    [1, 2].each { |n| (rows[n.odd?] ||= []) << n }\n    rows.size\n  end\nend\n", "Q.new.get"],
  ["AW added", JAR + "class Q\n  def get\n    jar = Jar.new\n    (jar.kept = [\"x\"]) << \"y\"\n  end\nend\n", "Q.new.get"],
].freeze
