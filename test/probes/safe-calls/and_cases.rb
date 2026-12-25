# frozen_string_literal: true

# A safe call whose receiver is nil gives nil, also as the left side of an
# `and`, and a local written from one in a condition holds nil where the
# condition is false.
SOURCE = "class Src\n  def self.maybe(flag) = flag ? 'm'.dup : nil\n  def self.list(flag) = flag ? [1] : nil\nend\n"
one = ->(body) { "#{SOURCE}class Q\n  def got(flag = nil)\n    #{body.gsub("\n", "\n    ")}\n  end\nend\nclass Go\n  def go = Q.new.got(true)\nend\n" }
CASES = [
  ["SA1 a call and a text", "Src.maybe(flag)&.upcase && 'a'"],
  ["SA2 with a block", "Src.list(flag)&.map { _1 + 1 } && 'a'"],
  ["SA3 a local, read in the else", "if (x = Src.maybe(flag)&.upcase)\n  1\nelse\n  x\nend"],
  ["SA4 a local, read after the if", "if (x = Src.maybe(flag)&.upcase)\n  1\nend\nx"],
  ["SA5 a local, read after an and", "(x = Src.maybe(flag)&.upcase) && 1\nx"],
  ["SA6 a local, read after an exit", "x = Src.maybe(flag)&.upcase and return 1\nx"],
  ["SA7 a local, read after a loop", "x = 's'\nwhile (x = Src.maybe(flag)&.upcase)\n  flag = nil\nend\nx"],
  ["SA8 a variable written on the way", "(@z = Src.maybe(flag)&.upcase) && 'a'"],
  ["SA9 a predicate", "Src.maybe(flag)&.empty? && 1"],
  ["SA10 the or drops it", "(Src.maybe(flag)&.upcase && 1) || :z"],
  ["SA11 nil? takes it", "Src.maybe(flag)&.upcase.nil? && 1"],
  ["SA12 not takes it", "!Src.maybe(flag)&.upcase && 1"],
  ["SA13 the right side of an and", "([1].first && Src.maybe(flag)&.upcase) && 1"],
  ["SA14 the right side of an or", "(flag || Src.maybe(flag)&.upcase) && 1"],
  ["SA15 taken apart", "(x, y = Src.maybe(flag)&.chars) and return 1\ny"],
  ["SA16 the receiver after it", "x = Src.maybe(flag)\nx&.upcase && (x = 3)\nx"],
  ["SA17 the receiver in an else", "x = Src.maybe(flag)\nx&.upcase ? 1 : x"],
  ["SA18 in a begin", "begin\n  Src.maybe(flag)&.upcase\nend && 1"],
  ["SA19 behind a modifier", "(Src.maybe(flag)&.upcase if [1].first) && 1"],
  ["SA20 a list holds it", "[Src.maybe(flag)&.upcase && 1]"],
  ["SA21 a hash holds it", "{ k: Src.maybe(flag)&.upcase && 1 }"],
  ["SA22 a block gives it", "[1].map { Src.maybe(flag)&.upcase && 1 }"],
  ["SA23 a local holds it", "y = Src.maybe(flag)&.upcase && 1\ny"],
  ["SA24 a ternary", "[1].first ? Src.maybe(flag)&.upcase && 1 : 2"],
  ["SA25 returned", "return Src.maybe(flag)&.upcase && 1 if [1].first\n:k"],
  ["SA26 a local, read in the unless", "unless (x = Src.maybe(flag)&.upcase)\n  return x\nend\n1"],
  ["SA27 a local, read in the or", "(x = Src.maybe(flag)&.upcase) || x"],
  ["SA28 a local, read where it holds", "if (x = Src.maybe(flag)&.upcase)\n  x\nend"],
  ["SA29 a local, read in the and", "(x = Src.maybe(flag)&.upcase) && x.size && 1"],
  ["SA30 a local with an or-write", "x = nil\nif (x ||= Src.maybe(flag)&.upcase)\n  1\nelse\n  x\nend"],
  ["SA31 a case with no subject", "case\nwhen (x = Src.maybe(flag)&.upcase) then 1\nelse x\nend"],
  ["SA32 a local of an outer def in a block", "x = 's'\n[1].each { (x = Src.maybe(flag)&.upcase) && 1 }\nx"],
  ["SA33 two safe calls", "Src.maybe(flag)&.upcase&.size && 1"],
  ["SA34 an until", "n = 0\nuntil (x = Src.maybe(flag)&.upcase)\n  n += 1\n  break if n > 2\nend\nx"],
  ["SA35 written to a safe receiver", "s = [Struct.new(:v).new(1)].find { flag }\n(s&.v = 2) && 1"],
  ["SA39 an or after it", "(Src.maybe(flag)&.upcase && 'w'.dup) || :k"],
  ["SA40 an or after a condition in it", "(Src.maybe(flag)&.upcase && ('w'.dup || 1)) || :k"],
  ["SA41 a condition that only decides", "Src.maybe(flag)&.upcase && ('w'.dup || 1) ? 1 : :k"],
  ["SA42 a local, two names", "if (x = y = Src.maybe(flag)&.upcase)\n  1\nelse\n  y\nend"],
  ["SA43 a local, read in a block after", "if (x = Src.maybe(flag)&.upcase)\n  1\nelse\n  [1].map { x }\nend"],
  ["SA44 a local, not", "if !(x = Src.maybe(flag)&.upcase)\n  x\nelse\n  1\nend"],
  ["SA45 a local, nil?", "if (x = Src.maybe(flag)&.upcase).nil?\n  x\nelse\n  1\nend"]
].map { |name, body| [name, one.(body), "Q.new.got", "Q#got"] } + [
  ["SA36 a variable holds it", "#{SOURCE}class Q\n  def set(flag = nil)\n    @v = Src.maybe(flag)&.upcase && 1\n    nil\n  end\n  def got = @v\nend\n", "q = Q.new; q.set; q.got", "Q#got"],
  ["SA37 an argument holds it", "#{SOURCE}class Q\n  def set(flag = nil) = keep(Src.maybe(flag)&.upcase && 1)\n  def got = @v\n\n  private\n\n  def keep(v)\n    @v = v\n    nil\n  end\nend\n", "q = Q.new; q.set; q.got", "Q#got"],
  ["SA38 an endless def", "#{SOURCE}class Q\n  def got(flag = nil) = Src.maybe(flag)&.upcase && 1\nend\n", "Q.new.got", "Q#got"]
]
