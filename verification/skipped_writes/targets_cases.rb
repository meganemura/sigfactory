# frozen_string_literal: true

# More places of a target, a rescue, and a super that may end the way through initialize, or read the variable first.
rows = []
add = lambda do |id, title, body, more: "", field: "@top", first: ""|
  name = "Crate#{id.capitalize}"
  rows << ["#{id} #{title}", "#{first}class #{name}\n#{more}  def initialize\n    #{body}\n  end\n  def go = #{field}\nend\n", "#{name}.new.go", "#{name}#go"]
end
yes = "$PROGRAM_NAME"
base = "class Rack%s\n  def initialize\n    yield\n    @top = 1\n  end\n  def go = @top\nend\n"
under = lambda do |id, title, body, more: ""|
  rows << ["#{id} #{title}", format(base, id) + "class Crate#{id.capitalize} < Rack#{id}\n#{more}  def initialize\n    #{body}\n  end\nend\n", "Crate#{id.capitalize}.new.go", "Rack#{id}#go"]
end
add.("a1", "right, targets with no way out", "list = [1]\n    list[0], @top = 1, 2")
rows << ["a2 right, a super with a block that ends", format(base, "a2") + "class CrateA2 < Racka2\n  def initialize\n    super { 1 }\n  end\nend\n", "CrateA2.new.go", "Racka2#go"]
add.("b1", "a constant's path", "(return if #{yes}; self.class)::ZTOP, @top = 1, 2")
add.("b2", "a splat target", "list = [1]\n    *list[(return if #{yes}; 0)], @top = 1, 2")
add.("b3", "a target after it", "list = [1]\n    @top, list[(return if #{yes}; 0)] = 1, 2")
add.("b4", "a safe target", "one = [nil].first\n    one&.x, @top = (return if #{yes}; 1), 2") rescue nil
add.("b5", "a second clause's list", "begin\n      raise \"a\"\n    rescue IOError\n      1\n    rescue (return if #{yes}; StandardError)\n      1\n    end\n    @top = 1")
add.("b6", "a target of a second clause", "list = [1]\n    begin\n      raise \"a\"\n    rescue IOError\n      1\n    rescue StandardError => list[(return if #{yes}; 0)]\n      1\n    end\n    @top = 1")
add.("b7", "a for's target", "list = [1]\n    for list[(return if #{yes}; 0)] in [1] do 1 end\n    @top = 1")
add.("b8", "a write in the class list", "begin\n      1\n    rescue *(@top = 1; [StandardError])\n      1\n    end")
add.("b9", "a write in the class list of the second", "begin\n      raise IOError\n    rescue IOError\n      1\n    rescue *(@top = 1; [StandardError])\n      1\n    end")
add.("b10", "a write in a target's index, never reached", "one = [nil].first\n    one&.each { |x| list = [1]\n    list[(@top = 1; 0)], y = 1, 2 }")
add.("b11", "a break in a target", "list = [1]\n    while true\n      list[(break if #{yes}; 0)], @top = 1, 2\n    end")
under.("b12", "a break in a nested block", "super { [1].each { break }; break }")
under.("b13", "a break in a while in the block", "super { while true do break end\n    break if #{yes} }")
under.("b14", "a proc handed on", "run = proc { throw :out }\n    catch(:out) { super(&run) }")
under.("b15", "a throw in the block", "catch(:out) { super { throw :out } }")
under.("b16", "a return in the block", "super { return }")
under.("b17", "an error in the block, rescued", "super { raise \"a\" }\n  rescue StandardError\n    1")
under.("b18", "a helper that breaks", "super { zstop { break } }", more: "  def zstop = yield\n")
under.("b19", "a next in the block (right)", "super { next }")
under.("b20", "a StopIteration in a loop", "loop { super { raise StopIteration } }")
under.("b21", "super in a begin with a break in a while", "while true\n      super { break }\n      break\n    end")
under.("b22", "a break after the super's own", "[1].each { super() { break } }")
under.("b23", "a send", "method(:zsup).call", more: "  def zsup = 1\n")
CASES = rows.freeze
