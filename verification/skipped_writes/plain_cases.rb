# frozen_string_literal: true

# Ways by which a write of an instance variable in initialize, or a read before it, stands where a walk of the body may not look.
# [name, source, run-time expression, target]
rows = []
left = lambda do |id, title, body, before: "", more: "", args: "", param: ""|
  name = "Card#{id.capitalize}"
  rows << ["#{id} #{title}", "class #{name}\n#{more}  def initialize#{param}\n    #{before}#{body}\n  end\n  def go = @top\nend\n", "#{name}.new#{args}.go", "#{name}#go"]
end
seen = lambda do |id, title, body, param: "", more: "", args: ""|
  name = "Card#{id.capitalize}"
  rows << ["#{id} #{title}", "class #{name}\n#{more}  def initialize#{param}\n    #{body}\n  end\n  def go = @seen\nend\n", "#{name}.new#{args}.go", "#{name}#go"]
end
yes = "$PROGRAM_NAME"

left.("a1", "right", "@top = 1")
left.("a2", "right, a body that runs first", "begin\n      @top = 1\n    end while false")
seen.("a3", "right, a read after the write", "@top = 1\n    @seen = @top")

left.("b1", "a return in the target of a multiple write", "list = [1]\n    list[(return if #{yes}; 0)], @top = 1, 2")
left.("b2", "a return in the receiver of a target", "(return if #{yes}; self).other, @top = 1, 2", more: "  attr_writer :other\n")
left.("b3", "a return in the list of a rescue", "begin\n      raise \"a\"\n    rescue *(return if #{yes}; [StandardError])\n      1\n    end\n    @top = 1")
left.("b4", "a return in the target of a rescue", "list = [1]\n    begin\n      raise \"a\"\n    rescue => list[(return if #{yes}; 0)]\n      1\n    end\n    @top = 1")
left.("b5", "a return in a parameter's default", "@top = one", param: "(one = (return if #{yes}; 1))")
left.("b6", "a return in a block's parameter", "[1].each { |a, b = (return if #{yes}; 1)| b }\n    @top = 1")
left.("b7", "a return in a keyword's default", "@top = one", param: "(one: (return if #{yes}; 1))")
left.("b8", "a break out of the call that writes", "fill { break }", more: "  def fill\n    yield\n    @top = 1\n  end\n")
left.("b9", "a break out of the call, by self", "self.fill { break }", more: "  def fill\n    yield\n    @top = 1\n  end\n")
left.("b10", "a break out of the call, a block handed on", "fill { break }", more: "  def fill(&run)\n    [1].each(&run)\n    @top = 1\n  end\n")
left.("b11", "a throw over the call that writes", "catch(:out) { fill }", more: "  def fill\n    throw :out\n    @top = 1\n  end\n")
left.("b12", "a break out of super", "super { break }")
rows.last[1] = "class Deck\n  def initialize\n    yield\n    @top = 1\n  end\n  def go = @top\nend\nclass CardB12 < Deck\n  def initialize\n    super { break }\n  end\nend\n"
rows.last[3] = "Deck#go"
left.("b13", "a return in a nested target", "list = [1]\n    (list[(return if #{yes}; 0)], other), @top = [1, 2], 3")
left.("b14", "a next in a loop's body after a nested loop", "begin\n      while true do break end\n      next if #{yes}\n      @top = 1\n    end while false")
left.("b15", "a redo", "count = 0\n    begin\n      count += 1\n      break if count > 1\n      redo if count == 1\n      @top = 1\n    end while false")
left.("b16", "a rescue in the body that runs first", "begin\n      raise \"a\"\n      @top = 1\n    rescue StandardError\n      1\n    end while false")
left.("b17", "a return in an ensure of a break", "while true\n      begin\n        return\n      ensure\n        break\n      end\n    end\n    nil")
left.("b18", "a safe call with a block", "one = [nil].first\n    one&.each(&(@top = 1; nil))")
left.("b19", "a safe call's chain", "one = [nil].first\n    one&.a.to_s\n    one&.b((@top = 1)).to_s")
left.("b20", "a safe index write", "one = [nil].first\n    one&.a = (@top = 1)")
left.("b21", "a pattern's hash default", "case { a: 1 }\n    in { a: String } if (@top = 1) then 1\n    in Hash then 2\n    end")
left.("b22", "a match that raises, rescued", "(1 => String; @top = 1) rescue 2")
left.("b23", "its value left by a break", "while true\n      @top = (break if #{yes}; 1)\n    end")
left.("b24", "a singleton class", "class << self\n      @top = 1\n    end")
left.("b25", "a class in it", "Class.new { @top = 1 }")
left.("b26", "a regexp that is made once", "/\#{@top = 1}/o", args: "")
rows.last[2] = "(CardB26.new; CardB26.new.go)"
left.("b27", "a shell of another object", "instance_eval { return if #{yes}; 1 }\n    @top = 1")
left.("b28", "a when of an empty list", "case 1\n    when *[], (@top = 1; 2) then 1\n    when 1 then 2\n    end")
left.("b29", "a write in a when that said no", "case 1\n    when (@top = 1; 2) then 1\n    end")
rows.last[2] = "CardB29.new.go"
left.("b30", "or between two", "true or (@top = 1)\n    1")
left.("b31", "a multiple write in or", "true || (@top, @one = 1, 2)")
left.("b32", "a string that a condition skips", "one = 1\n    one ||= \"\#{@top = 1}\"")
left.("b33", "a Proc with a return handed to fill", "run = proc { return }\n    fill(&run)", more: "  def fill\n    yield\n    @top = 1\n  end\n")
left.("b34", "a yield that a break leaves", "yield\n    @top = 1")
rows.last[1] += "class Shelf\n  def go\n    kept = nil\n    CardB34.new { kept = nil; break }\n    kept\n  end\nend\n"
rows.last[2] = "Shelf.new.go"
rows.last[3] = "Shelf#go"

seen.("c1", "a read in the target of a multiple write", "list = [1]\n    list[(@seen = @top; 0)], @top = 1, 2")
seen.("c2", "a read in the list of a rescue", "begin\n      raise \"a\"\n    rescue *(@seen = @top; [StandardError])\n      1\n    end\n    @top = 1")
seen.("c3", "a read in the target of a rescue", "list = [1]\n    begin\n      raise \"a\"\n    rescue => list[(@seen = @top; 0)]\n      1\n    end\n    @top = 1")
seen.("c4", "a read in a parameter's default", "@top = 1\n    one", param: "(one = (@seen = @top))")
seen.("c5", "a read in a keyword's default", "@top = 1\n    one", param: "(one: (@seen = @top))")
seen.("c6", "a read in a block's parameter", "[1].each { |a, b = (@seen = @top)| b }\n    @top = 1")
seen.("c7", "a read in a lambda's parameter", "->(a = (@seen = @top)) { a }.call\n    @top = 1")
seen.("c8", "a read in a later branch's condition", "case 1\n    when 2 then 3\n    when (@seen = @top; 1) then 4\n    end\n    @top = 1")
seen.("c9", "a read in a loop's test after its body", "begin\n      @seen = @top\n    end while (@top = 1; false)")
seen.("c10", "a read in an ensure", "begin\n      raise \"a\"\n      @top = 1\n    rescue StandardError\n      1\n    ensure\n      @seen = @top\n    end\n    @top = 1")
seen.("c11", "a helper that reads, in a target", "list = [1]\n    list[zpeek], @top = 1, 2", more: "  def zpeek\n    @seen = @top\n    0\n  end\n")
seen.("c12", "a read in a helper's default", "zpeek\n    @top = 1", more: "  def zpeek(one = (@seen = @top)) = one\n")
seen.("c13", "a read by the reader in a helper's default", "zpeek\n    @top = 1", more: "  attr_reader :top\n  def zpeek(one = (@seen = top)) = one\n")
seen.("c14", "a read in the operator's target", "list = [1]\n    list[(@seen = @top; 0)] += 1\n    @top = 1")
CASES = rows.freeze
