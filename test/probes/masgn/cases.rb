# A multiple assignment spreads a value that is no array literal: the
# checker gives the first target the whole value and the others nil, so a
# later target's to_i reads as 0 where the run gives the number.
# [name, source, run-time expression, target]
CASES = [
  ["M1 result", "class M1\n  def size_of(text)\n    name, size = text.scan(/\\A(.+)-(\\d+)\\z/).first\n    size.to_i\n  end\nend\n", "M1.new.size_of(\"ann-16\")", "M1#size_of"],
  ["M2 parameter", "class M2\n  attr_reader :size\n\n  def run(text)\n    name, size = text.scan(/\\A(.+)-(\\d+)\\z/).first\n    size = size.to_i\n    keep(size)\n    name\n  end\n\n  private\n\n  def keep(size)\n    @size = size\n  end\nend\n", "m = M2.new; m.run(\"ann-16\"); m.size", "M2#size"],
  ["M3 first target", "class M3\n  def name_of(pair)\n    name, size = pair\n    name\n  end\nend\n", "M3.new.name_of(nil)", "M3#name_of"],
  ["M4 swap", "class M4\n  def swapped\n    a = 1\n    b = \"s\"\n    a, b = b, a\n    a\n  end\nend\n", "M4.new.swapped", "M4#swapped"]
]
