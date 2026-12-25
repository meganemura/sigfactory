# Where two rules meet: a value takes one way into a private method, an initialize, a block, or a constant, and the value's type comes by another rule.
# Each way has a control (`plain`) whose value is an Integer alone, so that a line with no type anywhere proves nothing.
WAYS = {
  "initialize" => ["class Box\n  def initialize(zv) = @zv = zv\n  def zv = @zv\nend\n", "Box.new(%s).zv"],
  "initialize, super" => ["class Low\n  def initialize(zv) = @zv = zv\n  def zv = @zv\nend\nclass Box < Low\n  def initialize(zv, zn = 1)\n    super(zv)\n    @zn = zn\n  end\nend\n", "Box.new(%s).zv"],
  "initialize, bare super" => ["class Low\n  def initialize(zv) = @zv = zv\n  def zv = @zv\nend\nclass Box < Low\n  def initialize(zv)\n    zv = [zv].first\n    super\n  end\nend\n", "Box.new(%s).zv"],
  "a keyword" => ["class Box\n  def initialize(zv:) = @zv = zv\n  def zv = @zv\nend\n", "Box.new(zv: %s).zv"],
  "a keyword splat" => ["class Box\n  def initialize(zv: 1) = @zv = zv\n  def zv = @zv\nend\n", "Box.new(**{ zv: %s }).zv"],
  "a rest" => ["class Box\n  def initialize(*zv) = @zv = zv.first\n  def zv = @zv\nend\n", "Box.new(%s).zv"],
  "a private method" => ["class Box\n  def zgo(zq) = zin(%s)\n  private\n  def zin(zv) = zv\nend\n", nil],
  "forwarded" => ["class Box\n  def initialize(...) = zset(...)\n  def zv = @zv\n  private\n  def zset(zv) = @zv = zv\nend\n", "Box.new(%s).zv"],
  "class method" => ["class Box\n  def self.zmake(zv) = new(zv)\n  def initialize(zv) = @zv = zv\n  def zv = @zv\n  private_class_method :new\nend\n", "Box.zmake(%s).zv"],
  "a struct" => ["Pair = Struct.new(:zv)\nclass Box\n  def initialize(zv) = @zv = Pair.new(zv).zv\n  def zv = @zv\nend\n", "Box.new(%s).zv"],
  "a block" => ["class Box\n  def zv = @zv\n  def zkeep = @zv = yield\nend\n", "Box.new.tap { |b| b.zkeep { %s } }.zv"],
  "a default" => ["class Box\n  def initialize(zq = nil, zv = zq || 2) = @zv = zv\n  def zv = @zv\nend\n", "Box.new(%s).zv"]
}.freeze
VALUES = {
  "plain" => ["", "1"],
  "a constant set later" => ["K = 1\nclass Sets\n  def self.zrun\n    Object.send(:remove_const, :K)\n    Object.const_set(:K, \"s\")\n  end\nend\n", "(Sets.zrun; K)"],
  "a constant of a branch" => ["K = [1, \"s\"].last == \"s\" ? \"s\" : 1\n", "K"],
  "a pattern" => ["", "({ a: \"s\" } => { a: }; a)"],
  "a pattern's array" => ["", "([1, \"s\"] in [_, zp]; zp)"],
  "a named capture" => ["", "((/(?<zc>x)/ =~ \"y\"); zc)"],
  "a multiple assignment" => ["", "((zo, zp = 1, \"s\"); zp)"],
  "a loop's break" => ["", "loop { break \"s\" }"],
  "a catch" => ["", "catch(:z) { throw :z, \"s\" }"],
  "a rescue" => ["", "(Integer(\"x\") rescue \"s\")"],
  "an ensure" => ["", "[1].each { |x| break \"s\" if x }"],
  "a list changed" => ["", "[1].tap { _1.unshift(\"s\") }.first"],
  "a hash's default" => ["", "Hash.new { \"s\" }.merge(a: 1)[:b]"],
  "a lambda's return" => ["", "-> { return \"s\" if self; 1 }.call"],
  "a method object" => ["class Gives\n  def zg = \"s\"\nend\n", "Gives.new.method(:zg).unbind.bind_call(Gives.new)"],
  "a while" => ["", "(while true do break \"s\" end)"],
  "an and" => ["", "(1 and \"s\")"],
  "a redo" => ["", "[1, 2].sum { |x| x > 1 ? 0.5 : 0 }"],
  "a filled hash" => ["", "{ a: 1 }.tap { |h| h.store(:a, \"s\") }[:a]"],
  "an object below" => ["class Up\n  def zg = 1\nend\nclass Down < Up\n  def zg = \"s\"\nend\n", "[Up.new, Down.new].last.zg"],
  "a frozen copy" => ["ONE = [1].freeze\n", "ONE.dup.push(\"s\").last"],
  "a safe call" => ["", "nil&.size"],
  "a flip" => ["", "[1, nil, \"s\"].compact.last"]
}.freeze
CASES = VALUES.flat_map do |vname, (setup, value)|
  WAYS.map do |wname, (text, call)|
    if call
      ["#{vname}, into #{wname}", "#{setup}#{text}class Go\n  def go = #{format(call, value)}\nend\n", "Go.new.go", "Box@zv"]
    else
      ["#{vname}, into #{wname}", "#{setup}#{format(text, value)}", "Box.new.zgo(1)", "Box#zgo"]
    end
  end
end.freeze
