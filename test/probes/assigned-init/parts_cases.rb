# frozen_string_literal: true

# A write in initialize that Ruby may leave out leaves the variable unset.
rows = []
add = lambda do |id, title, body|
  name = "Card#{id.capitalize}"
  rows << ["#{id} #{title}", "class #{name}\n  def initialize\n    #{body}\n  end\n  def go = @top\nend\n", "#{name}.new.go", "#{name}#go"]
end
add.("a1", "a write (right)", "@top = 1")
add.("b1", "||=", "one = 1\n    one ||= (@top = 1)")
add.("b2", "ivar ||=", "@one = 1\n    @one ||= (@top = 1)")
add.("b3", "element ||=", "list = [1]\n    list[0] ||= (@top = 1)")
add.("b4", "&&=", "one = nil\n    one &&= (@top = 1)")
add.("b5", "safe call argument", "one = [nil].first\n    one&.push((@top = 1))")
add.("b6", "for of nothing", "for _ in [] do @top = 1 end")
add.("b7", "defined?", "defined?((@top = 1))")
add.("b8", "later condition of a when", "case 1\n    when 1, (@top = 1) then 1\n    end")
add.("b9", "flip-flop", "1 if false..(@top = 1)")
add.("b10", "global ||=", "$one = 1\n    $one ||= (@top = 1)")
add.("b11", "attribute ||=", "one = Struct.new(:a).new(1)\n    one.a ||= (@top = 1)")
add.("b12", "for's own target", "for @top in [] do 1 end")
add.("b13", "a pattern", "1 => Integer | (^(@top = 1))")
add.("b14", "rescue modifier", "raise(\"a\") rescue 1\n    (raise(\"a\"); @top = 1) rescue 2")
add.("b15", "and", "false and (@top = 1)")
add.("b16", "guard of an in", "case 1\n    in String if (@top = 1) then 1\n    else 2\n    end")
add.("b17", "constant ||=", "self.class::ONE ||= (@top = 1)")
add.("b18", "while modifier", "@top = 1 while false")
add.("b19", "ensure after return (right)", "begin\n      1\n    ensure\n      @top = 1\n    end")
add.("d1", "after a break in the test of a while", "while (break if $PROGRAM_NAME; @top = 1; false) do 1 end")
add.("d2", "after a break in the test of an until", "until (break if $PROGRAM_NAME; @top = 1; true) do 1 end")
add.("d3", "after a break in the body that runs first", "begin\n      break if $PROGRAM_NAME\n    end while (@top = 1; false)")
add.("d4", "after a break in the test that runs last", "begin\n      1\n    end while (break if $PROGRAM_NAME; @top = 1; false)")
add.("d5", "after a next in the body that runs first", "begin\n      next if $PROGRAM_NAME\n      @top = 1\n    end while false")
add.("d6", "a write in the body that runs first (right)", "begin\n      @top = 1\n    end while false")
rows << ["d7 a read in the body that runs first", "class CardD7\n  attr_reader :seen\n  def initialize\n    begin\n      @seen = @top\n    end while (@top = 1; false)\n  end\nend\n", "CardD7.new.seen", "CardD7#seen"]
CASES = rows.freeze
