# frozen_string_literal: true

# Writes that the checker gives no type: the target of a rescue or a for, a
# pattern, a named capture, a parameter written in a block or a loop, and a
# block's own local written in a block inside it. The variable or the local
# holds what they write, whatever its other writes give.
CASES = [
  ["TG1 rescue target", "class Q; def initialize = (@x = 1); def set = (begin; raise 'a'; rescue => @x; end); def get = @x; end", "q = Q.new; q.set; q.get", "Q#get"],
  ["TG2 for target", "class Q\n  def initialize = (@x = 1)\n  def set\n    for @x in ['a'] do end\n  end\n  def get = @x\nend", "q = Q.new; q.set; q.get", "Q#get"],
  ["TG3 rescue modifier list", "class Q; def initialize = (@x = 1); def set = (begin; raise ArgumentError; rescue ArgumentError, TypeError => @x; end); def get = @x; end", "q = Q.new; q.set; q.get", "Q#get"],
  ["TG4 for with two", "class Q\n  def initialize = (@x = 1)\n  def set\n    for a, @x in [[1, 'a']] do end\n  end\n  def get = @x\nend", "q = Q.new; q.set; q.get", "Q#get"],
  ["TG5 block parameter destructuring into self.x", "class Q; attr_reader :x; attr_writer :x; def initialize = (@x = 1); def set\n for self.x in ['a'] do end\nend\nend", "q = Q.new; q.set; q.x", "Q#x"],
  ["TG6 rescue self.x", "class Q; attr_accessor :x; def initialize = (@x = 1); def set = (begin; raise 'a'; rescue => self.x; end); end", "q = Q.new; q.set; q.x", "Q#x"],
  ["TG7 named captures are locals", "class Q; def initialize = (@x = 1); def get = @x; end", "Q.new.get", "Q#get"],
  ["TL1 local for target", "class Q\n  def get\n    a = 1\n    for a in ['a'] do end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TL2 local rescue target", "class Q\n  def get\n    a = 1\n    begin\n      raise 'a'\n    rescue => a\n    end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TL3 for with two locals", "class Q\n  def get\n    a = 1\n    for b, a in [[1, 'a']] do end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TL4 pattern", "class Q\n  def get(h = {k: 'a'})\n    a = 1\n    h => {k: a}\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TL5 named capture", "class Q\n  def get\n    a = 1\n    /(?<a>x)/ =~ 'x'\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TL6 parameter for target", "class Q\n  def go = add(1)\n  def get = @t\n  private def add(a)\n    for a in ['a'] do end\n    @t = a\n  end\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TN1 pattern alone", "class Q\n  def get(h = {k: 'a'})\n    h => {k: a}\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TN1b literal pattern alone", "class Q\n  def get\n    {k: 'a'} => {k: a}\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TN2 parameter written in a block", "class Q\n  def go = add(1)\n  def get = @t\n  private def add(a)\n    ['a'].each { |b| a = b }\n    @t = a\n  end\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TN2b parameter written in a loop", "class Q\n  def go = add(1)\n  def get = @t\n  private def add(a)\n    2.times { @t = a; a = 'x' }\n  end\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TR1 receiver of a singleton def", "class Q\n  def get\n    a = 1\n    def (a = +'x').zz = 1\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TR2 object of a singleton class", "class Q\n  def get\n    a = 1\n    class << (a = +'x'); end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TR3 block argument", "class Q\n  def give = 1\n  def get\n    a = 1\n    give(&(a = 'x'; nil))\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TN2c parameter written in a while", "class Q\n  def go = add(1)\n  def get = @t\n  private def add(a)\n    while a\n      @t = a\n      a = a == 1 ? 'x' : nil\n    end\n  end\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TN3 for alone", "class Q\n  def get\n    for a in ['a'] do end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TN4 capture alone", "class Q\n  def get\n    /(?<a>x)/ =~ 'x'\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TN5 case in", "class Q\n  def get\n    a = 1\n    case ['a']\n    in [a] then nil\n    end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TN6 in class pattern", "class Q\n  def get\n    a = 1\n    'a' in String => a\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TN7 pattern on a parameter", "class Q\n  def go = add(1)\n  def get = @t\n  private def add(a)\n    {k: 'a'} => {k: a}\n    @t = a\n  end\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TN8 capture on a parameter", "class Q\n  def go = add(1)\n  def get = @t\n  private def add(a)\n    /(?<a>x)/ =~ 'x'\n    @t = a\n  end\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TN9 rescue on a parameter", "class Q\n  def go = add(1)\n  def get = @t\n  private def add(a)\n    begin\n      raise 'x'\n    rescue => a\n    end\n    @t = a\n  end\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TN10 one line pattern hash into ivar", "class Q\n  def initialize = (@t = 1)\n  def set(a: 1)\n    {k: 'a'} => {k: a}\n    @t = a\n  end\n  def get = @t\nend", "q = Q.new; q.set; q.get", "Q#get"],
  ["TB1 block's own local in a nested block", "class Q\n  def go = [1].each { |b| a = 1; 2.times { a = 'x' }; @t = a }\n  def get = @t\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TB2 block parameter in a nested block", "class Q\n  def go = [1].each { |a| 2.times { a = 'x' }; @t = a }\n  def get = @t\nend", "q = Q.new; q.go; q.get", "Q#get"],
  ["TB3 block value", "class Q\n  def get = [1].map { |b| a = 1; 2.times { a = 'x' }; a }\nend", "Q.new.get", "Q#get"],
  ["TB4 block parameter value", "class Q\n  def get = [1].map { |a| 2.times { a = 'x' }; a }\nend", "Q.new.get", "Q#get"],
  ["TB5 pattern in a block", "class Q\n  def get = [1].map { |a| {k: 'x'} => {k: a}; a }\nend", "Q.new.get", "Q#get"],
  ["TB6 rescue in a block", "class Q\n  def get = [1].map { |b| a = 1; begin; raise 'x'; rescue => a; end; a }\nend", "Q.new.get", "Q#get"],
  ["TB7 while in a block", "class Q\n  def get = [1].map { |b| a = 1; c = a; while a == 1; c = a; a = 'x'; c = a; end; c }\nend", "Q.new.get", "Q#get"],
  ["TW1 an interpolation", "class Q\n  def get\n    a = 1\n    \"\#{a = 'x'}\"\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TW2 a condition of when", "class Q\n  def get\n    a = 1\n    case 1; when (a = 'x') then 2; end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TW3 the value of a class variable's write", "class Q\n  def get\n    a = 1\n    @@b = (a = 'x')\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TW4 the body of in", "class Q\n  def get\n    a = 1\n    case [1]; in [_] then a = 'x'; end\n    a\n  end\nend", "Q.new.get", "Q#get"],
  ["TW5 the value of case in", "class Q\n  def get\n    a = 1\n    case (a = 'x'); in String then 2; end\n    a\n  end\nend", "Q.new.get", "Q#get"]
].freeze
