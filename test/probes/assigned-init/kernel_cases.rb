# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A method of Kernel's that runs before initialize writes @n reads the object only where it gets it:
# as an argument, through a block, by a method that the class or a module it includes has under the
# name, or in a global. The first case is the one where nothing does.
CASES = [
  ["control Integer of an argument", "class A\n  attr_reader :n\n  def initialize(n)\n    @n = Integer(n)\n  end\nend\nA.new('3')\n", "A.new('3').n", "::A#n"],
  ["Enumerable select", "class A\n  include Enumerable\n  def initialize\n    select { |x| x }\n    @n = 1\n  end\n  def each\n    @seen = @n\n  end\n  attr_reader :seen\nend\n", "A.new.seen", "::A@n"],
  ["Random::Formatter rand", "require 'random/formatter'\nclass A\n  include Random::Formatter\n  def initialize\n    rand(5)\n    @n = 1\n  end\n  def bytes(n)\n    @seen = @n\n    'x' * n\n  end\n  def gen_random(n) = bytes(n)\n  attr_reader :seen\nend\n", "A.new.seen", "::A@n"],
  ["puts interp self", "class A\n  attr_reader :n\n  def initialize\n    puts \"\#{self}\"\n    @n = 1\n  end\n  def to_s\n    @seen = n\n    'x'\n  end\n  def seen = @seen\nend\n", "A.new.seen", "::A@n"],
  ["bare interp self", "class A\n  attr_reader :n\n  def initialize\n    @l = \"\#{self}\"\n    @n = 1\n  end\n  def to_s\n    @seen = n\n    'x'\n  end\n  def seen = @seen\nend\n", "A.new.seen", "::A@n"],
  ["puts block self", "class A\n  attr_reader :n\n  def initialize\n    puts(&self)\n    @n = 1\n  end\n  def to_proc\n    @seen = n\n    proc { 1 }\n  end\n  def seen = @seen\nend\n", "A.new.seen", "::A@n"],
  ["trap block before write", "class A\n  attr_reader :n\n  def initialize\n    trap('USR1') { @seen = n }\n    Process.kill('USR1', Process.pid)\n    sleep 0.1\n    @n = 1\n  end\n  def seen = @seen\nend\n", "A.new.seen", "::A@n"],
  ["Pathname with method_missing", "class A\n  attr_reader :n\n  def initialize\n    pp(1)\n    @n = 1\n  end\n  def method_missing(name, *args)\n    @seen = n\n  end\n  def respond_to_missing?(*) = true\n  def seen = @seen\nend\n", "A.new.seen", "::A@n"],
  ["Integer of self coerces", "class A\n  attr_reader :n, :k\n  def initialize\n    @k = Integer(self)\n    @n = 1\n  end\n  def to_int\n    @seen = n\n    3\n  end\n  def seen = @seen\nend\n", "A.new.seen", "::A@n"],
  ["an object read by to_int through a global", "class A\n  attr_reader :n\n  def initialize\n    $me = self\n    @k = Integer($hook)\n    @n = 1\n  end\nend\nclass Hook\n  attr_reader :seen\n  def to_int\n    @seen = $me.n\n    1\n  end\nend\n", "($hook = Hook.new; A.new; $hook.seen)", "::A@n"],
  ["catch left before the write", "class A\n  attr_reader :n\n  def initialize(x)\n    catch(:done) { throw :done if x; @n = 1 }\n  end\nend\n", "A.new(true).n", "::A#n"],
  ["exit rescued around the write", "class A\n  attr_reader :n\n  def initialize(x)\n    begin; exit if x; @n = 1; rescue SystemExit; end\n  end\nend\n", "A.new(true).n", "::A#n"],
  ["Kernel reopened", "class A\n  attr_reader :n\n  def initialize\n    putc 'a'\n    @n = 1\n  end\n  def to_s\n    @seen = n\n    'x'\n  end\n  def seen = @seen\nend\nmodule Kernel\n  def putc(*) = to_s\nend\n", "A.new.seen", "::A@n"],
  ["a module included", "module Loud\n  def spawn(*) = to_s\nend\nclass A\n  include Loud\n  attr_reader :n\n  def initialize\n    spawn 'a'\n    @n = 1\n  end\n  def to_s\n    @seen = n\n    'x'\n  end\n  def seen = @seen\nend\n", "A.new.seen", "::A@n"],
  ["warn through Warning", "class A\n  attr_reader :n\n  def initialize\n    warn 'x'\n    @n = 1\n  end\n  def to_s\n    @seen = n\n    'x'\n  end\n  def seen = @seen\nend\nmodule Warning\n  def self.warn(*) = $me&.to_s\nend\n", "A.new.seen", "::A@n"]
].freeze
