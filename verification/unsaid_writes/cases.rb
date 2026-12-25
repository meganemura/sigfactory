# frozen_string_literal: true

# What a checker does not say of code it does not read: a branch of `case ... in`, the value of `x&.n ||= ...`, a block
# keyword's default. Here such code hands something on in another way than a plain write of an instance variable.
box = ->(body, more = "") { "class Point\n  attr_accessor :n\nend\n#{more}class Box\n  def initialize = (@v = 1; @list = [1]; @point = Point.new)\n  def v = @v\n  def list = @list.first\n#{body}\nend\nclass Go\n  def go = Box.new.fill(3)\nend\n" }
form = ->(name, body, more = "", ask: "Box.new.tap { _1.fill(3) }.v", target: "Box#v") { [name, box.(body, more), ask, target] }
keep = "\n  private\n  def keep(one) = (@kept = one)\n  public def kept = @kept"
kept = { ask: "Box.new.tap { _1.fill(3) }.kept", target: "Box#kept" }
got = { ask: "Box.new.fill(3)", target: "Box#fill" }
CASES = [
  form.("right", "  def fill(x) = @v = 2"),
  form.("in a branch", "  def fill(x)\n    case x\n    in Integer then @v = :s\n    end\n  end"),
  form.("beside a said one", "  def fill(x)\n    @v = 1; case x; in Integer then @v = :s; end\n  end"),
  form.("beside a said one, safe", "  def fill(x) = (@v = 1; @point&.n ||= (@v = :s))"),
  form.("inside a said one", "  def fill(x) = @v = (case x; in Integer then (@v = :s; 1); end; 2).then { |two| @v == :s ? 1 : two }"),
  form.("operator beside", "  def fill(x) = (@v += 1; case x; in Integer then @v = :s; end)"),
  form.("a target beside", "  def fill(x) = (@v = 1; case x; in Integer then @v, y = :s, 1; end)"),
  form.("for", "  def fill(x)\n    case x\n    in Integer\n      for @v in [:s] do end\n    end\n  end"),
  form.("rescue", "  def fill(x)\n    case x\n    in Integer\n      begin\n        raise KeyError\n      rescue => @v\n      end\n    end\n  end"),
  form.("by a writer", "  attr_writer :v\n  def fill(x)\n    case x\n    in Integer then self.v = :s\n    end\n  end"),
  form.("by a writer from outside", "  attr_writer :v\n  def fill(x) = Filler.new.go(self)", "class Filler\n  def go(box)\n    case box\n    in Box then box.v = :s\n    end\n  end\nend\n"),
  form.("by its own writer", "  def v=(one)\n    @v = one\n  end\n  def fill(x)\n    self.v = 1\n    case x\n    in Integer then self.v = :s\n    end\n  end"),
  form.("handed on", "  def fill(x)\n    keep(1)\n    case x\n    in Integer then keep(:s)\n    end\n  end#{keep}", **kept),
  form.("handed on, safe", "  def fill(x)\n    keep(1)\n    @point&.n ||= keep(:s)\n  end#{keep}", **kept),
  form.("handed on in a guard", "  def fill(x)\n    keep(1)\n    case x\n    in Integer if keep(:s) then 1\n    end\n  end#{keep}", **kept),
  form.("handed on in a default", "  def fill(x)\n    keep(1)\n    [1].each { |one, k: keep(:s)| one }\n  end#{keep}", **kept),
  form.("handed on in one line", "  def fill(x)\n    keep(1); case x; in Integer then keep(:s); end\n  end#{keep}", **kept),
  form.("handed up", "  def fill(x)\n    case x\n    in Integer then super(:s)\n    end\n  end\n  def self.go = Low.new.fill(3)", "class Low\n  def fill(one) = @one = one\n  def one = @one\nend\nclass High < Low\n  def fill(x)\n    case x\n    in Integer then super(:s)\n    end\n  end\nend\nclass Runs\n  def go = [Low.new.fill(1), High.new.fill(2)]\nend\n", ask: "High.new.tap { _1.fill(3) }.one", target: "Low#one"),
  form.("initialize", "  def fill(x)\n    case x\n    in Integer then Cup.new(:s)\n    end\n  end", "class Cup\n  def initialize(size) = @size = size\n  def size = @size\n  def self.one = new(1)\nend\n", ask: "Box.new.fill(3).size", target: "Cup#size"),
  form.("a list", "  def fill(x)\n    case x\n    in Integer then @list.unshift(:s)\n    end\n  end", ask: "Box.new.tap { _1.fill(3) }.list", target: "Box#list"),
  form.("a list by index", "  def fill(x)\n    case x\n    in Integer then @list[0] = :s\n    end\n  end", ask: "Box.new.tap { _1.fill(3) }.list", target: "Box#list"),
  form.("a list by or", "  def fill(x) = @point&.n ||= @list.unshift(:s)", ask: "Box.new.tap { _1.fill(3) }.list", target: "Box#list"),
  form.("a local", "  def fill(x)\n    y = 1\n    case x\n    in Integer then y = :s\n    end\n    y\n  end", **got),
  form.("a bound local", "  def fill(x)\n    y = 1\n    case :s\n    in Symbol => y\n    end\n    y\n  end", **got),
  form.("a bound local, arrow", "  def fill(x)\n    y = 1\n    :s => y\n    y\n  end", **got),
  form.("a bound local, in", "  def fill(x)\n    y = 1\n    { k: :s } in { k: y }\n    y\n  end", **got),
  form.("a local in a guard", "  def fill(x)\n    y = 1\n    case x\n    in Integer if (y = :s) then nil\n    end\n    y\n  end", **got),
  form.("a local, safe", "  def fill(x)\n    y = 1\n    @point&.n ||= (y = :s)\n    y\n  end", **got),
  form.("a returned value", "  def fill(x)\n    case x\n    in Integer then return :s\n    in String then nil\n    end\n    1\n  end", **got),
  form.("a returned value, safe", "  def fill(x)\n    @point&.n ||= (return :s)\n    1\n  end", **got),
  form.("returned beside", "  def fill(x)\n    return 2 if x == 5; case x; in Integer then return :s; end\n    1\n  end", **got),
  form.("a break", "  def fill(x)\n    [1].each do |one|\n      case x\n      in Integer then break :s\n      end\n    end.then { 1 }\n  end", **got),
  form.("a next", "  def fill(x)\n    [1].map do |one|\n      case x\n      in Integer then next :s\n      end\n      2\n    end.first\n  end", **got),
  form.("a next in then", "  def fill(x)\n    x.then do |one|\n      case one\n      in Integer then next :s\n      end\n      2\n    end\n  end", **got),
  form.("a break from a loop", "  def fill(x)\n    while true\n      case x\n      in Integer then break :s\n      end\n      break 1 if x\n    end\n  end", **got),
  form.("a yield", "  def fill(x) = [1].then { |one| each_one(x) { |two| @v = two } }\n  def each_one(x)\n    yield 1\n    case x\n    in Integer then yield :s\n    end\n  end"),
  form.("a yield alone", "  def fill(x) = each_one(x) { |two| return two if two != 1; nil }\n  private\n  def each_one(x)\n    yield 1\n    case x\n    in Integer then yield :s\n    end\n    nil\n  end", **got),
  form.("a lambda", "  def fill(x)\n    go = lambda do |one|\n      case one\n      in Integer then return :s\n      end\n      1\n    end\n    go.call(x)\n  end", **got),
  form.("a redefinition", "  def fill(x)\n    case x\n    in Integer then self.class.define_method(:one) { :s }\n    end\n    one\n  end\n  def one = 1", ask: "b = Box.new; b.fill(3); b.one", target: "Box#one"),
  form.("an extension", "  def fill(x)\n    case x\n    in Integer then extend(Loud)\n    end\n  end\n  def one = 1", "module Loud\n  def one = :s\nend\n", ask: "b = Box.new; b.fill(3); b.one", target: "Box#one"),
  form.("a class made there", "  def fill(x)\n    case x\n    in Integer then Class.new(Box) { def fill(x) = @v = :s }.new.tap { _1.fill(1) }\n    end\n  end", ask: "Box.new.fill(3).v"),
  form.("a struct's member", "  def fill(x)\n    pair = Pair.new(1)\n    case x\n    in Integer then pair.one = :s\n    end\n    pair.one\n  end", "Pair = Struct.new(:one)\n", **got),
  form.("a hash", "  def fill(x)\n    held = { k: 1 }\n    case x\n    in Integer then held[:k] = :s\n    end\n    held[:k]\n  end", **got),
  form.("a flip-flop", "  def fill(x)\n    y = 1\n    [1].each { |one| (@v = :s) if (one == 1)..(@v = :s) }\n    y\n  end"),
  form.("a class variable", "  @@w = 1\n  def fill(x)\n    case x\n    in Integer then @@w = :s\n    end\n    @@w\n  end", **got),
  form.("a constant", "  def fill(x) = W\n  case 3\n  in Integer then W = :s\n  end", **got),
  form.("class-level", "  def fill(x) = self.class.w\n  @w = 1\n  class << self\n    attr_reader :w\n    def set(x)\n      case x\n      in Integer then @w = :s\n      end\n    end\n  end", ask: "Box.set(3); Box.w", target: "Box.w"),
  form.("in another class's block", "  def fill(x) = Filler.new.go(self)", "class Filler\n  def go(box)\n    case 1\n    in Integer then box.instance_eval { @v = :s }\n    end\n  end\nend\n")
].freeze
