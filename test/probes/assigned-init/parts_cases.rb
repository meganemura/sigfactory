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
add.("e1", "a return in the index of a target", "list = [0]\n    list[(return if $PROGRAM_NAME; 0)], @top = 1, 2")
add.("e2", "a return in the receiver of a target", "(return if $PROGRAM_NAME; Struct.new(:a).new).a, @top = 1, 2")
add.("e3", "a return in a target of a target", "list = [0]\n    (list[(return if $PROGRAM_NAME; 0)], _one), @top = [1, 1], 2")
add.("e4", "targets beside a write (right)", "list = [0]\n    list[0], @top = 1, 2")
add.("e5", "a return in the classes of a rescue", "begin\n      raise(\"a\")\n    rescue *(return if $PROGRAM_NAME; [StandardError])\n      1\n    end\n    @top = 1")
add.("e6", "a return in the target of a rescue", "list = [0]\n    begin\n      raise(\"a\")\n    rescue => list[(return if $PROGRAM_NAME; 0)]\n      1\n    end\n    @top = 1")
above = "class CardE%s\n  def initialize\n    yield if block_given?\n    @top = 1\n  end\n  def go = @top\nend\nclass CardE%sBelow < CardE%s\n  def initialize\n    %s\n  end\nend\n"
[["7", "a break in the block of a super", "super { break }"], ["8", "a super with a block of no break (right)", "super { 1 }"]].each do |id, title, body|
  rows << ["e#{id} #{title}", format(above, id, id, id, body), "CardE#{id}Below.new.go", "CardE#{id}#go"]
end
CASES = rows.freeze
