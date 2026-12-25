# frozen_string_literal: true

# A test of an instance variable that Ruby may leave out says nothing of what
# runs after it, and neither does one that a later write undoes. One class a
# case: `fill` puts a value in, and `go` tests, does one thing, and reads.
rows = []
add = lambda do |id, title, body, run = "new.go", more: ""|
  name = "Deck#{id.capitalize}"
  rows << ["#{id} #{title}", "class #{name}\n  def initialize\n    @top = nil\n    @list = []\n  end\n  def fill = @top = 1\n  def filled\n    fill\n    go\n  end\n  def go\n    #{body}\n    @top\n  end\n#{more}end\n", "#{name}.#{run}", "#{name}#go"]
end
stop = "return 0 unless @top"
full = "new.filled"

add.("a1", "a test (right)", stop, full)
add.("b1", "on the right of ||=", "one = 1\n    one ||= (#{stop})")
add.("b2", "on the right of an ivar's ||=", "@one = 1\n    @one ||= (#{stop})")
add.("b3", "on the right of an element's ||=", "@list[0] = 1\n    @list[0] ||= (#{stop})")
add.("b4", "on the right of &&=", "one = nil\n    one &&= (#{stop})")
add.("b5", "in what a safe call is given", "one = [nil].first\n    one&.push((#{stop}))")
add.("b6", "in a for of nothing", "for _ in @list do #{stop} end")
add.("b7", "in defined?", "defined?((#{stop}))")
add.("b8", "in a later condition of a when", "case 1\n    when 1, (#{stop}) then 1\n    end")
add.("b9", "in a flip-flop", "1 if false..(#{stop})")
add.("c1", "a writer among several targets", "#{stop}\n    self.top, @one = nil, 1", full, more: "  private attr_writer :top\n")
add.("c2", "a writer by &&=", "#{stop}\n    self.top &&= nil", full, more: "  private attr_accessor :top\n")
add.("c3", "a nested target", "#{stop}\n    (@one, @top), @two = [1, nil], 2", full)
add.("c4", "an element of self", "#{stop}\n    self[0] ||= 1", full, more: "  def [](one) = nil\n  def []=(one, two)\n    @top = nil\n  end\n")
add.("c5", "a writer of a for", "#{stop}\n    for self.top in [nil] do 1 end", full, more: "  private attr_writer :top\n")
add.("c6", "a writer of a rescue", "#{stop}\n    begin\n      raise \"a\"\n    rescue => self.top\n      1\n    end", full, more: "  private attr_writer :top\n")
add.("d1", "a write in ensure", "#{stop}\n    begin\n      1\n    ensure\n      @top = nil\n    end", full)
add.("d2", "a retry after a write", "#{stop}\n    times = 0\n    begin\n      times += 1\n      @seen = @top\n      @top = nil\n      raise \"a\" if times < 2\n    rescue RuntimeError\n      retry\n    end\n    return @seen", full)
yes = "yes = @list.empty?\n    "
add.("e1", "after a break in the test of a while", "#{yes}while (break if yes; #{stop}; false) do 1 end")
add.("e2", "after a break in the test of an until", "#{yes}until (break if yes; #{stop}; true) do 1 end")
add.("e3", "after a break in the body that runs first", "#{yes}begin\n      break if yes\n    end while (#{stop}; false)")
add.("e4", "after a break in the test that runs last", "#{yes}begin\n      1\n    end while (break if yes; #{stop}; false)")
add.("e5", "after a next in the body that runs first", "#{yes}begin\n      next if yes\n      #{stop}\n    end while false")
add.("e6", "after a break and a write in ensure", "#{stop}\n    while true\n      begin\n        break\n      ensure\n        @top = nil\n      end\n    end", full)
add.("e7", "in the test of a while with no break (right)", "while (#{stop}; false) do 1 end", full)
CASES = rows.freeze
