# frozen_string_literal: true

# A local that no condition reads and that the def writes first of all takes
# the types of its writes together. The value must be in the type written.
CASES = [
  ["LT1 nil then a block", "class Q\n  def get\n    x = nil\n    [1].each { |i| x = i }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT2 never written again", "class Q\n  def get\n    x = nil\n    [1].first(0).each { |i| x = i }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT3 two classes", "class Q\n  def get\n    x = 1\n    [1].each { x = \"a\" }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT4 a followed write after", "class Q\n  def get\n    x = nil\n    late = -> { x = \"a\" }\n    x = 1\n    late.call\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT5 a value of itself", "class Q\n  def get\n    x = nil\n    [1, 2].each { |i| x = [x, i].last.to_s }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT6 a copy", "class Q\n  def get\n    x = nil\n    [1].each { x = \"a\" }\n    y = x\n    y\n  end\nend", "Q.new.get", "Q#get"],
  ["LT7 a copy written again", "class Q\n  def get\n    x = nil\n    [1].each { x = \"a\" }\n    y = 1\n    [1].each { y = x }\n    y\n  end\nend", "Q.new.get", "Q#get"],
  ["LT8 written in a branch first", "class Q\n  def get\n    x = 1 if [1].empty?\n    [1].each { [x].size }\n    [2].first(0).each { x = 2 }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT9 a block's own local before", "class Q\n  def get\n    y = [1].map { x = \"a\"; x }.first\n    x = nil\n    [1].each { x = 1 }\n    [x].size\n    y\n  end\nend", "Q.new.get", "Q#get"],
  ["LT10 a rescue on the def", "class Q\n  def get\n    raise \"b\"\n    x = 1\n    [1].each { x = 2 }\n    x\n  rescue\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT11 a list", "class Q\n  def get\n    x = []\n    [1].each { x = [\"a\"] }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT12 a test of it", "class Q\n  def get\n    x = nil\n    [1].each { x = \"a\" }\n    return 1 unless x\n    [1].each { x = nil }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT13 kept", "class Q\n  def go\n    x = nil\n    [1].each { x = \"a\" }\n    @x = x\n  end\n  def get = @x\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["LT14 handed on", "class Q\n  def go\n    x = nil\n    [1].each { x = \"a\" }\n    keep(x)\n  end\n  def get = @x\n\n  private def keep(y) = @x = y\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["LT15 a method's value", "class Q\n  def get\n    x = nil\n    [1].each { x = name }\n    x\n  end\n  def name = [1].empty? ? nil : :b\nend", "Q.new.get", "Q#get"],
  ["LT16 a method that calls back", "class Q\n  def get(n = 2)\n    x = nil\n    [1].each { x = n.zero? ? \"a\" : get(n - 1) }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT17 true and false", "class Q\n  def get\n    x = false\n    [1].each { x = true }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT18 an operator", "class Q\n  def get\n    x = 1\n    [1].each { x += 1.5 }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT19 an or", "class Q\n  def get\n    x = nil\n    [1].each { x ||= \"a\" }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT20 a pattern", "class Q\n  def get\n    x = nil\n    [1].each { x = 1 }\n    { k: \"a\" } => { k: x }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT21 a pair", "class Q\n  def get\n    x = nil\n    [1].each { x = 1 }\n    x, _y = \"a b\".split\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT22 a loop", "class Q\n  def get\n    x = nil\n    loop do\n      x = \"a\"\n      break\n    end\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT23 a while that never runs", "class Q\n  def get\n    x = nil\n    while [1].empty?\n      x = \"a\"\n    end\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT24 a rescue", "class Q\n  def get\n    x = nil\n    begin\n      x = 1\n      raise \"b\"\n    rescue\n      x = \"a\"\n    end\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT25 a rescue that keeps the first", "class Q\n  def get\n    x = nil\n    begin\n      x = Integer(\"b\")\n    rescue ArgumentError\n      [1].size\n    ensure\n      [2].size\n    end\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT26 a def in the def", "class Q\n  def get\n    x = nil\n    [1].each { x = 1 }\n    def inner\n      x = \"a\"\n      x\n    end\n    inner\n  end\nend", "Q.new.get", "Q#get"],
  ["LT27 a loose write", "class Q\n  def get\n    x = nil\n    [1].each { x = [1].empty? ? 2 : JSON.parse(\"[\\\"a\\\"]\").first }\n    x\n  end\nend\nrequire \"json\"", "Q.new.get", "Q#get"],
  ["LT28 a frozen class", "class Q\n  A = Class.new(String)\n  def get\n    x = nil\n    [1].each { x = A.new(\"a\") }\n    x\n  end\nend", "Q.new.get", "Q#get"],
  ["LT29 a call on it", "class Q\n  def get\n    x = 1\n    [1].each { x = \"3\" }\n    x.to_i\n  end\nend", "Q.new.get", "Q#get"],
  ["LT30 self", "class Q\n  def get\n    x = nil\n    [1].each { x = self }\n    x\n  end\nend\nclass R < Q; end", "R.new.get", "Q#get"],
  ["LT31 instance_exec", "class Q\n  def zed = \"a\"\n  def get\n    x = nil\n    R.new.instance_exec { x = zed }\n    x\n  end\nend\nclass R; def zed = 2; end", "Q.new.get", "Q#get"],
  ["LT32 a retry", "class Q\n  def get\n    x = 1\n    begin\n      y = x\n      x = \"a\"\n      raise \"b\" if y == 1\n      y\n    rescue RuntimeError\n      retry\n    end\n  end\nend", "Q.new.get", "Q#get"]
].freeze
