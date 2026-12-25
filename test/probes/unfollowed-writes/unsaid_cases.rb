# frozen_string_literal: true

# Writes and returns in code that the checker takes as untyped without a
# word: a branch, a guard, or the value of `case ... in`, `=>` and `in` with a
# pattern, the default of a block's keyword, a block given to `super`, the
# ends of a flip-flop, and the value of `x&.name ||= value`. The variable
# holds what they write and the def gives what they return, whatever the
# other writes and returns give.
BESIDE = "\n  def beside\n    @x = 's'\n    nil\n  end\n  def got = @x\nend"
GO = "q = Q.new; q.go; q.got"
CASES = [
  ["UW1 branch of a pattern", "class Q\n  def go\n    case [1]\n    in [Integer] then @x = 1\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW2 guard of a pattern", "class Q\n  def go\n    case 1\n    in Integer if (@x = 1) then 1\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW3 value of a case in", "class Q\n  def go\n    case (@x = 1)\n    in Integer then 1\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW4 value of =>", "class Q\n  def go\n    (@x = 1) => Integer\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW5 value of in", "class Q\n  def go\n    (@x = 1) in Integer\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW6 else of a case in", "class Q\n  def go\n    case 1\n    in String then 1\n    else @x = 1\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW7 pinned expression", "class Q\n  def go\n    case 1\n    in ^(@x = 1) then 1\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW8 default of a block's keyword", "class Q\n  def go\n    [1].each { |a, b: (@x = 1)| a }\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW9 block of super", "class P\n  def go = yield\nend\nclass Q < P\n  def go\n    super() { @x = 1 }\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW10 flip-flop", "class Q\n  def go\n    1 if (@x = 1)..(false)\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW11 value of a safe ||=", "class S\n  attr_accessor :foo\nend\nclass Q\n  def go(s = S.new)\n    s&.foo ||= (@x = 1)\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW12 ||= in a branch", "class Q\n  def go\n    case 1\n    in Integer then @x ||= 1\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW13 &&= in a branch", "class Q\n  def go\n    @x = 's'\n    case 1\n    in Integer then @x &&= 1\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW14 target list in a branch", "class Q\n  def go\n    case 1\n    in Integer then @x, @y = 1, 2\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UW15 in the class above", "class P\n  def go\n    case 1\n    in Integer then @x = 1\n    end\n    nil\n  end\nend\nclass Q < P#{BESIDE}", GO, "Q#got"],
  ["UW16 in a module", "module M\n  def go\n    case 1\n    in Integer then @x = 1\n    end\n    nil\n  end\nend\nclass Q\n  include M#{BESIDE}", GO, "Q#got"],
  ["UW17 in a block run on another", "class Q#{BESIDE}\nclass R\n  def go(q)\n    q.instance_exec do\n      case 1\n      in Integer then @x = 1\n      end\n    end\n    nil\n  end\nend", "q = Q.new; R.new.go(q); q.got", "Q#got"],
  ["UW18 in a class of a full name", "module A; end\nclass A::Q\n  def go\n    case 1\n    in Integer then @x = 1\n    end\n    nil\n  end#{BESIDE}", "q = A::Q.new; q.go; q.got", "A::Q#got"],
  ["UW19 of the class itself", "class Q\n  def self.go\n    case 1\n    in Integer then @x = 1\n    end\n    nil\n  end\n  def self.beside\n    @x = 's'\n    nil\n  end\n  def self.got = @x\nend", "Q.go; Q.got", "Q.got"],
  ["UW20 a write that the checker reads, after a pattern", "class Q\n  def go\n    [1].map do |n|\n      n => Integer => m\n      @x = m\n    end\n    nil\n  end#{BESIDE}", GO, "Q#got"],
  ["UR1 return in a branch of a pattern", "class Q\n  def go\n    case [1]\n    in [Integer] then return [1].dup\n    end\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR2 return in the else", "class Q\n  def go\n    case 1\n    in String then 1\n    else return [1].dup\n    end\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR3 return in a guard", "class Q\n  def go(v = 1)\n    case v\n    in Integer if (return [1].dup if v; true) then 1\n    end\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR4 return in the default of a block's keyword", "class Q\n  def go(v = 1)\n    [1].each { |a, b: (return [1].dup if v; 1)| a }\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR5 return in a block of super", "class P\n  def go = yield\nend\nclass Q < P\n  def go\n    super() { return [1].dup }\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR6 return in a flip-flop", "class Q\n  def go(v = 1)\n    1 if (return [1].dup if v; true)..(false)\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR7 return in a safe ||=", "class S\n  attr_accessor :foo\nend\nclass Q\n  def go(s = S.new)\n    s&.foo ||= (return [1].dup if s; 1)\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR8 return beside one that is read", "class Q\n  def go(v = nil)\n    return 's' if v\n    case 1\n    in Integer then return [1].dup\n    end\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR9 return of a class method", "class Q\n  def self.go\n    case 1\n    in Integer then return [1].dup\n    end\n    's'\n  end\nend", "Q.go", "Q.go"],
  ["UR10 return in a block in a branch", "class Q\n  def go\n    case 1\n    in Integer then [1].each { return [1].dup }\n    end\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR11 return in a lambda is the lambda's", "class Q\n  def go\n    case 1\n    in Integer then -> { return 1 }.call\n    end\n    's'\n  end\nend", "Q.new.go", "Q#go"],
  ["UR12 literal return in a branch of a pattern", "class Q\n  def go\n    case [1]\n    in [Integer] then return 1\n    end\n    's'\n  end\nend", "Q.new.go", "Q#go"],
].freeze
