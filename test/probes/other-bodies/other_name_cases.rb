# frozen_string_literal: true

# A def in a block that is a value: the class whose body holds the block is
# not the one that gets the method. Whoever runs the block says who does. And
# a class body under a constant that some text gives to a class.
own = "class Q\n  def way = 1\nend\n"
CASES = [
  ["plain", own, "Q.new.way", "Q#way"],
  ["proc in a class", "#{own}class P\n  GIVE = proc do\n    def way = :odd\n  end\nend\nQ.class_eval(&P::GIVE)\n", "Q.new.way", "Q#way"],
  ["arrow in a class", "#{own}class P\n  GIVE = ->(_) { def way = :odd }\nend\nQ.class_exec(1, &P::GIVE)\n", "Q.new.way", "Q#way"],
  ["a block that is kept", "#{own}class P\n  def self.shared(&block) = @shared = block\n  def self.on(one) = one.class_eval(&@shared)\n  shared do\n    def way = :odd\n  end\nend\nP.on(Q)\n", "Q.new.way", "Q#way"],
  ["a block that is given back", "#{own}class P\n  def self.give = proc do\n    def way = :odd\n  end\nend\nQ.class_eval(&P.give)\n", "Q.new.way", "Q#way"],
  ["a block of a module", "#{own}module P\n  GIVE = proc do\n    def way = :odd\n  end\nend\nQ.class_eval(&P::GIVE)\n", "Q.new.way", "Q#way"],
  ["a block at the top", "#{own}GIVE = proc do\n  def way = :odd\nend\nQ.class_eval(&GIVE)\n", "Q.new.way", "Q#way"],
  ["on an object, in the text", "#{own}class P\n  GIVE = proc do\n    def way = :odd\n  end\n  def self.made = Q.new.tap { |q| q.instance_eval(&GIVE) }\nend\n", "P.made.way", "Q#way"],
  ["a class by another name", "#{own}Other = Q\nclass Other\n  def way = :odd\nend\n", "Q.new.way", "Q#way"],
  ["a class by another name in a class", "#{own}class P\n  Up = Q\n  class Up\n    def way = :odd\n  end\nend\n", "Q.new.way", "Q#way"],
  ["a class by const_set", "#{own}Object.const_set(:Other, Q)\nclass Other\n  def way = :odd\nend\n", "Q.new.way", "Q#way"],
  ["a class by a name in two parts", "#{own}Object.const_set([\"Oth\", \"er\"].join, Q)\nclass Other\n  def way = :odd\nend\n", "Q.new.way", "Q#way"],
  ["a class by a multiple write", "#{own}Other, Two = Q, 2\nclass Other\n  def way = :odd\nend\n", "Q.new.way", "Q#way"],
  ["a module by another name", "module M\n  def way = 1\nend\nclass Q\n  include M\nend\nOther = M\nmodule Other\n  def way = :odd\nend\n", "Q.new.way", "M#way"],
  ["a prepend in a class by another name", "#{own}module M\n  def way = :odd\nend\nOther = Q\nclass Other\n  prepend M\nend\n", "Q.new.way", "Q#way"]
].freeze
