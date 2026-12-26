# frozen_string_literal: true

# A local that holds `self`, read in a block that runs on another object. The
# checkers read the word `self` anew there, so without a note the type of `me`
# in a block of `Other.new.instance_eval` was Other. Cases for bin/probe.
other = "class Other\n  def way = 1\nend\n"
CASES = [
  ["read in instance_eval", "#{other}class Q\n  def go\n    me = self\n    v = Other.new.instance_eval { me }\n    v\n  end\nend\n", "Q.new.go", "Q#go"],
  ["read in instance_exec", "#{other}class Q\n  def go\n    me = self\n    v = Other.new.instance_exec(1) { |_| me }\n    v\n  end\nend\n", "Q.new.go", "Q#go"],
  ["read in class_eval", "#{other}class Q\n  def go\n    me = self\n    v = Other.class_eval { me }\n    v\n  end\nend\n", "Q.new.go", "Q#go"],
  ["in a list", "#{other}class Q\n  def go\n    me = self\n    v = Other.new.instance_eval { [me] }\n    v\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a call on it", "#{other}class Q\n  def way = :odd\n  def go\n    me = self\n    v = Other.new.instance_eval { me.way }\n    v\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a call on it, returned", "#{other}class Q\n  def way = :odd\n  def go\n    me = self\n    Other.new.instance_eval { return me.way }\n    1\n  end\nend\n", "Q.new.go", "Q#go"],
  ["the class", "#{other}class Q\n  def self.go\n    me = self\n    v = Other.new.instance_eval { me }\n    v\n  end\nend\n", "Q.go", "Q.go"],
  ["given to a method", "#{other}class P\n  def initialize(x)\n    @x = x\n  end\n  def x = @x\nend\nclass Q\n  def go\n    me = self\n    Other.new.instance_eval { P.new(me) }\n  end\nend\n", "Q.new.go.x", "P#x"],
  ["returned", "#{other}class Q\n  def go\n    me = self\n    Other.new.instance_eval { return me }\n  end\nend\n", "Q.new.go", "Q#go"],
  ["the block's own self", "#{other}class Q\n  def go\n    v = Other.new.instance_eval { self }\n    v\n  end\nend\n", "Q.new.go", "Q#go"],
].freeze
