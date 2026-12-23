# frozen_string_literal: true

# Run with --env SIGFACTORY_SAME_RESULTS=1: a def that gives back its own argument is typed
# `[Value] (Value) -> Value`, which holds any value, so what counts is which defs get it: the first cases do,
# each handed the 1 that bin/probe asks for, and those with a raise of their own, a write, or another def of the name do not. A caller's type is never
# read from one.
ONE = "class Q\n  def one(x) = x\n"
CASES = [
  ["the argument", "#{ONE}  def run = one(1)\nend\n", "Q.new.run", "Q#run"],
  ["the method itself", "#{ONE}end\n", "Q.new.one(1)", "Q#one"],
  ["nil taken away", "class Q\n  def one(x) = x ? x : raise(\"no\")\n  def opt(x) = x == 1 ? 1 : nil\n  def run = one(opt(1))\nend\n", "Q.new.one(1)", "Q#one"],
  ["nil in its place", "class Q\n  def one(x, y) = y ? x : nil\n  def run = one(1, false)\nend\n", "Q.new.one(1, false)", "Q#one"],
  ["false", "class Q\n  def one(x)\n    return x if x\n    nil\n  end\n  def run = one(false)\nend\n", "Q.new.one(false)", "Q#one"],
  ["a raise of its own", "class Q\n  def raise(text) = text\n  def one(x) = x ? x : raise(\"no\")\n  def run = one(nil)\nend\n", "Q.new.one(nil)", "Q#one"],
  ["a raise of a parent", "class P\n  def raise(text) = text\nend\nclass Q < P\n  def one(x)\n    raise(\"no\") unless x\n    x\n  end\nend\n", "Q.new.one(nil)", "Q#one"],
  ["a raise that does not stop", "class Q\n  def raise(*) = nil\n  def one(x)\n    raise(\"no\") unless x\n    x\n  end\n  def run = one(nil)\nend\n", "Q.new.one(nil)", "Q#one"],
  ["a loop that ends", "class Q\n  def one(x)\n    loop { raise StopIteration } unless x\n    x\n  end\nend\n", "Q.new.one(nil)", "Q#one"],
  ["a loop that ends, in an else", "class Q\n  def one(x)\n    if x then x else loop { raise StopIteration } end\n    x\n  end\nend\n", "Q.new.one(nil)", "Q#one"],
  ["a loop in one path", "class Q\n  def one(x)\n    unless x\n      @a ? raise(\"no\") : loop { raise StopIteration }\n    end\n    x\n  end\nend\n", "Q.new.one(nil)", "Q#one"],
  ["a loop and the parameter", "class Q\n  def one(x)\n    unless x\n      loop { raise StopIteration }\n      x\n    end\n    x\n  end\nend\n", "Q.new.one(nil)", "Q#one"],
  ["a sleep that is woken", "class Q\n  def one(x)\n    sleep unless x\n    x\n  end\nend\n", "(t = Thread.current; Thread.new { sleep 0.2; t.wakeup }; Q.new.one(nil))", "Q#one"],
  ["a log and no raise", "class Q\n  def one(x)\n    puts unless x\n    x\n  end\n  def run = one(nil)\nend\n", "Q.new.one(nil)", "Q#one"],
  ["pushed to", "class Q\n  def one(x)\n    x << :b\n    x\n  end\n  def run = one([1])\nend\n", "Q.new.one([1])", "Q#one"],
  ["written by an eval", "class Q\n  def one(x)\n    eval(\"x = :b\")\n    x\n  end\n  def run = one(1)\nend\n", "Q.new.one(1)", "Q#one"],
  ["written by its block", "class Q\n  def one(x)\n    [1].each { x = :b }\n    x\n  end\n  def run = one(1)\nend\n", "Q.new.one(1)", "Q#one"],
  ["written through a binding of its block", "class Q\n  def one(x)\n    go { 1 }\n    x\n  end\n  def go(&b) = b.binding.local_variable_set(:x, :b)\n  def run = one(1)\nend\n", "Q.new.one(1)", "Q#one"],
  ["a retry", "class Q\n  def one(x)\n    begin\n      x\n    ensure\n      x = :b\n    end\n    x\n  end\n  def run = one(1)\nend\n", "Q.new.one(1)", "Q#one"],
  ["a subclass with another", "#{ONE}  def run = one(1)\nend\nclass R < Q\n  def one(x) = :b\nend\n", "Q.new.one(1)", "Q#one"],
  ["one object", "#{ONE}  def run\n    def self.one(x) = :b\n    one(1)\n  end\nend\n", "Q.new.one(1)", "Q#one"],
  ["define_method", "#{ONE}  def run = one(1)\nend\nQ.define_method(:one) { |_| :b }\n", "Q.new.one(1)", "Q#one"],
  ["a prepend", "#{ONE}  def run = one(1)\nend\nmodule M\n  def one(x) = :b\nend\nQ.prepend(M)\n", "Q.new.one(1)", "Q#one"],
  ["a refinement", "#{ONE}end\nmodule M\n  refine(Q) { def one(x) = :b }\nend\nusing M\nclass T\n  def run = Q.new.one(1)\nend\n", "Q.new.one(1)", "Q#one"],
  ["a list under two names", "#{ONE}  def run\n    list = [1]\n    other = one(list)\n    list << :b\n    other.last\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a list pushed to through it", "#{ONE}  def run\n    list = [1]\n    one(list) << :b\n    list\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a list in a variable", "#{ONE}  def initialize = @all = one([1])\n  def add(x) = @all << x\n  def run\n    add(:b)\n    @all\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a hash of its caller", "#{ONE}  def run\n    h = one({ a: 1 })\n    h[:a] = :b\n    h[:a]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a splat", "#{ONE}  def run = one(*[1])\nend\n", "Q.new.one(1)", "Q#one"],
  ["a method object", "#{ONE}  def run = [1].map(&method(:one)).first\nend\n", "Q.new.run", "Q#run"],
  ["a method object, the method", "#{ONE}  def run = [1].map(&method(:one)).first\nend\n", "Q.new.one(1)", "Q#one"],
  ["keywords as a hash", "#{ONE}  def run = one(a: 1)\nend\n", "Q.new.one(1)", "Q#one"],
  ["a keyword", "class Q\n  def one(y, x:) = x\n  def run = one(:b, x: 1)\nend\n", "Q.new.run", "Q#run"],
  ["a class method", "class Q\n  def self.one(x) = x\n  def run = Q.one(1)\nend\n", "Q.new.run", "Q#run"],
  ["a module function", "module M\n  module_function\n  def one(x) = x\nend\nclass Q\n  def run = M.one(1)\nend\n", "Q.new.run", "Q#run"],
  ["a delegate of it", "class Q\n  def one(x) = x\nend\nclass T\n  def go(x) = Q.new.one(x)\n  def run = go(1)\nend\n", "T.new.run", "T#run"],
  ["a class called Value", "class Value; end\nclass Q\n  def one(x, y) = x\n  def two(y) = one(1, y)\n  def run = two(Value.new)\nend\n", "Q.new.one(1, 2)", "Q#one"]
].freeze
