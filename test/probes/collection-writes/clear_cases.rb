# frozen_string_literal: true

# Methods that name a list other code changes, and write an instance variable
# from a value: the type written for the variable must hold what it holds.
# The first five and the last write a value that nothing of the list can
# reach; every other one takes it from the list by a way of its own. The list
# stands in a local, whose elements the checker takes for Integer though
# `instance_exec` puts a String in, so the hold on the method's lines is what
# keeps a wrong type away. The value is written to a variable, and in some
# cases handed to a method or given back.
OPEN = "class Shop\n  def name = \"a\"\n  def find(x) = \"b\"\nend\nclass Cart\n  def initialize = @seen = [1]\n  def add(x) = @seen << \"s\"\n  def rows = @seen\n  def title = @title\n"
RUN = "c = Cart.new; c.add(nil); c.fill; c.title"
# [name, source with the list in @seen, run-time expression, target]
FORMS = [
  ["1 a new object", "#{OPEN}  def fill\n    @seen << 2\n    @title = Shop.new\n  end\nend\n", "Cart.new.tap(&:fill).title", "Cart#title"],
  ["2 a call on a constant's object", "#{OPEN}  def fill\n    @seen << 2\n    @title = Shop.new.name\n  end\nend\n", RUN, "Cart#title"],
  ["3 a string with an element in it", "#{OPEN}  def fill\n    @seen << 2\n    @title = \"a \#{Shop.new.name}\"\n  end\nend\n", RUN, "Cart#title"],
  ["4 a local from no collection", "#{OPEN}  def fill\n    @seen << 2\n    shop = Shop.new\n    @title = shop.name\n  end\nend\n", RUN, "Cart#title"],
  ["5 a method that reads no collection", "#{OPEN}  def label = \"b\"\n  def fill\n    @seen << 2\n    @title = label\n  end\nend\n", RUN, "Cart#title"],
  ["6 an element", "#{OPEN}  def fill = @title = @seen.last\nend\n", RUN, "Cart#title"],
  ["7 an element through the reader", "#{OPEN}  def fill\n    @seen.size\n    @title = rows.last\n  end\nend\n", RUN, "Cart#title"],
  ["8 an element through another method", "#{OPEN}  def newest = @seen.last\n  def fill\n    @seen.size\n    @title = newest\n  end\nend\n", RUN, "Cart#title"],
  ["9 an element through a method two away", "#{OPEN}  def newest = @seen.last\n  def top = newest\n  def fill\n    @seen.size\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["10 an element kept in another variable", "#{OPEN}  def keep = @kept = @seen.last\n  def fill\n    @seen.size\n    @title = @kept\n  end\nend\n", "c = Cart.new; c.add(nil); c.keep; c.fill; c.title", "Cart#title"],
  ["11 a numbered parameter", "#{OPEN}  def fill = @seen.each { @title = _1 }\nend\n", RUN, "Cart#title"],
  ["12 the parameter it", "#{OPEN}  def fill = @seen.each { @title = it }\nend\n", RUN, "Cart#title"],
  ["13 a block's parameter", "#{OPEN}  def fill = @seen.each { |x| @title = x }\nend\n", RUN, "Cart#title"],
  ["14 a local written in a block", "#{OPEN}  def fill\n    top = 1\n    @seen.each { |x| top = x }\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["15 a local written by a pattern", "#{OPEN}  def fill\n    case @seen\n    in [*, top] then @title = top\n    end\n  end\nend\n", RUN, "Cart#title"],
  ["16 a local of a multiple write", "#{OPEN}  def fill\n    top, low = @seen.last, 1\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["17 an element through another object", "#{OPEN}  def fill\n    @seen.size\n    @title = Peek.new(self).last\n  end\nend\nclass Peek\n  def initialize(cart) = @cart = cart\n  def last = @cart.rows.last\nend\n", RUN, "Cart#title"],
  ["18 a global variable", "#{OPEN}  def fill\n    $top = @seen.last\n    @title = $top\n  end\nend\n", RUN, "Cart#title"],
  ["19 a class variable", "#{OPEN}  def fill\n    @@top = @seen.last\n    @title = @@top\n  end\nend\n", RUN, "Cart#title"],
  ["20 a constant's list that changes", "class Cart\n  LIST = [1]\n  def add(x) = LIST << \"s\"\n  def title = @title\n  def fill\n    @seen = LIST\n    @seen.size\n    @title = LIST.last\n  end\nend\n", RUN, "Cart#title"],
  ["21 a method with a block that gives an element", "#{OPEN}  def pick = yield(@seen)\n  def fill\n    @seen.size\n    @title = pick { |rows| rows.last }\n  end\nend\n", RUN, "Cart#title"],
  ["22 the value of an assignment in the value", "#{OPEN}  def fill = @title = (top = @seen.last)\nend\n", RUN, "Cart#title"],
  ["23 a frame that writes a local", "#{OPEN}  def fill\n    top = 1\n    binding.local_variable_set(:top, @seen.last)\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["24 a lambda that gives an element", "#{OPEN}  def fill\n    take = -> { @seen.last }\n    @title = take.call\n  end\nend\n", RUN, "Cart#title"],
  ["25 an object that the collection was handed to", "#{OPEN}  def fill\n    box = Box.new(@seen)\n    @title = box.last\n  end\nend\nclass Box\n  def initialize(rows) = @rows = rows\n  def last = @rows.last\nend\n", RUN, "Cart#title"],
  ["26 a new list of literals", "#{OPEN}  def more = @title << nil\n  def fill\n    @seen << 2\n    @title = [1, 2]\n  end\nend\n", "c = Cart.new; c.fill; c.more; c.title", "Cart#title"],
  ["27 an argument that chooses the type", "#{OPEN}  def fill\n    @seen << 2\n    @title = Integer(\"1\", exception: @seen.last)\n  end\nend\n", RUN, "Cart#title"],
  ["28 a rescued exception that holds one", "class Held < StandardError\n  def initialize(rows) = @rows = rows\n  def top = @rows.last\nend\n#{OPEN}  def fill\n    raise Held.new(@seen)\n  rescue Held => e\n    @title = e.top\n  end\nend\n", RUN, "Cart#title"],
  ["29 a set the element went into", "require \"set\"\n#{OPEN}  def fill\n    box = Set.new([1])\n    box.add(@seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["30 a variable set by name", "#{OPEN}  def keep = @kept = 1\n  def fill\n    @seen.size\n    instance_variable_set(:@kept, @seen.last)\n    @title = @kept\n  end\nend\n", "c = Cart.new; c.keep; c.add(nil); c.fill; c.title", "Cart#title"],
  ["31 an object that an element was put in", "#{OPEN}  def fill\n    box = Box.new\n    box.put(@seen.last)\n    @title = box.held\n  end\nend\nclass Box\n  def initialize = @held = 1\n  def put(x) = @held = x\n  def held = @held\nend\n", RUN, "Cart#title"],
  ["32 an attribute that an element was written to", "#{OPEN}  def fill\n    box = Box.new\n    box.held = @seen.last\n    @title = box.held\n  end\nend\nclass Box\n  attr_accessor :held\n  def initialize = @held = 1\nend\n", RUN, "Cart#title"],
  ["33 a struct's member", "Pair = Struct.new(:a)\n#{OPEN}  def fill\n    box = Pair.new(1)\n    box.a = @seen.last\n    @title = box.a\n  end\nend\n", RUN, "Cart#title"],
  ["34 a super that passes a local", "class Base\n  def fill(x) = x\nend\n#{OPEN.sub("class Cart", "class Cart < Base")}  def fill(x)\n    x = @seen.last\n    @title = super\n  end\nend\n", "c = Cart.new; c.add(nil); c.fill(1); c.title", "Cart#title"],
  ["35 arguments handed on with no name", "#{OPEN}  def one(x) = x\n  def pick(*)\n    @seen.size\n    @title = one(*)\n  end\n  def fill = pick(*@seen)\nend\n", "c = Cart.new; c.rows.clear; c.add(nil); c.fill; c.title", "Cart#title"],
  ["36 every argument handed on", "#{OPEN}  def one(x) = x\n  def pick(...)\n    @seen.size\n    @title = one(...)\n  end\n  def fill = pick(@seen.last)\nend\n", RUN, "Cart#title"],
  ["37 a keyword that names the local alone", "#{OPEN}  def one(top:) = top\n  def fill\n    top = @seen.last\n    @title = one(top:)\n  end\nend\n", RUN, "Cart#title"],
  ["38 a method that yields what its block gives", "#{OPEN}  def pick = yield\n  def fill\n    @seen.size\n    @title = pick { newest }\n  end\n  def newest = @seen.last\nend\n", RUN, "Cart#title"],
  ["39 a local that a loop writes later", "#{OPEN}  def fill\n    top = 1\n    2.times do\n      @title = top\n      top = @seen.last\n    end\n  end\nend\n", RUN, "Cart#title"],
  ["40 a local that an operator changes", "#{OPEN}  def fill\n    top = 1\n    top &&= @seen.last\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["41 a thread's value", "#{OPEN}  def fill\n    Thread.current[:top] = @seen.last\n    @title = Thread.current[:top]\n  end\nend\n", RUN, "Cart#title"],
  ["42 a value that an ensure writes", "#{OPEN}  def fill\n    @title = top\n  ensure\n    @kept = @seen.last\n  end\n  def top = @kept\nend\n", "c = Cart.new; c.add(nil); c.fill; c.fill; c.title", "Cart#title"],
  ["43 a write beside a clear one on its line", "#{OPEN}  def fill\n    @seen.size\n    @title = 1; @title = @seen.last\n  end\nend\n", RUN, "Cart#title"],
  ["44 a regular expression's named group", "#{OPEN}  def fill\n    @seen.size\n    /(?<top>x)/ =~ \"a\"\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["45 a set kept by one method and filled by another", "#{OPEN}  def keep(x) = @kept = x\n  def put(x) = @kept.add(x)\n  def fill\n    box = Set.new([1])\n    keep(box)\n    put(@seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["46 a set of two names", "#{OPEN}  def fill\n    box = Set.new([1])\n    twin = box\n    twin.add(@seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["47 a set in a list", "#{OPEN}  def fill\n    box = Set.new([1])\n    all = [box]\n    all.first.add(@seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["48 a set handed to a loop", "#{OPEN}  def fill\n    box = Set.new([1])\n    @seen.each_with_object(box) { |x, all| all.add(x) }\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["49 a set filled in a block", "#{OPEN}  def fill\n    box = Set.new([1])\n    @seen.each { |x| box.add(x) }\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["50 a set handed to its own block", "#{OPEN}  def fill\n    box = Set.new([1])\n    box.then { |all| all.add(@seen.last) }\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["51 a hash's place in a multiple write", "#{OPEN}  def fill\n    box = Hash.new(1)\n    box[:a], low = @seen.last, 1\n    @title = box[:a]\n  end\nend\n", RUN, "Cart#title"],
  ["52 a set that another method fills", "#{OPEN}  def put(all, x) = all.add(x)\n  def fill\n    box = Set.new([1])\n    put(box, @seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["53 a set in a variable", "#{OPEN}  def fill\n    @box = Set.new([1])\n    @box.add(@seen.last)\n    @title = @box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["54 a set in an object", "#{OPEN}  def fill\n    set = Set.new([1])\n    box = Box.new(set)\n    box.put(@seen.last)\n    @title = set.to_a.last\n  end\nend\nclass Box\n  def initialize(all) = @all = all\n  def put(x) = @all.add(x)\nend\n", RUN, "Cart#title"],
  ["55 a set given back by a method", "#{OPEN}  def keep(x) = @kept = x\n  def fill\n    box = Set.new([1])\n    keep(box)\n    keep(box).add(@seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["56 a set of an attribute", "#{OPEN}  attr_accessor :kept\n  def fill\n    box = Set.new([1])\n    self.kept = box\n    kept.add(@seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["57 a value beside a loop", "#{OPEN}  def fill\n    shop = Shop.new\n    @seen.each { |x| shop.find(x) }\n    [1].each { |x| shop.find(x) }\n    @title = shop.name\n  end\nend\n", RUN, "Cart#title"]
].freeze

# The value that a line writes to @title, with the end of the block around it.
VALUE = ->(text) { [text.delete_suffix(" }"), " }"].then { |value, close| text.end_with?(" }") && text.count("{") < text.count("}") ? [value, close] : [text, ""] } }
WRITTEN = ->(source, &say) { source.gsub(/@title = (?!\[|1;)(.*)$/) { VALUE.($1).then { |value, close| say.(value) + close } } }

# The list in a local of each method that names it.
LOCAL = lambda do |source|
  text = source.sub("  def initialize = @seen = [1]\n", "").sub("  def add(x) = @seen << \"s\"\n", "").sub("  def rows = @seen\n", "  def rows = [1].push(\"s\")\n")
  text = text.lines.map { |line| line =~ /\A  def (\w+(?:\([^=]*\))?) = (.*@seen.*)\n/ ? "  def #{$1}\n    #{$2}\n  end\n" : line }
  text = text.join.lines
  text = text.each_with_index.map do |line, at|
    body = text.drop(at + 1).take_while { !_1.match?(/\A  end/) }.join
    line.match?(/\A  def /) && !line.include?(" = ") && body.include?("@seen") ? "#{line}    seen = [1]\n    seen.instance_exec { push(\"s\") }\n" : line
  end
  text.join.gsub("@seen", "seen")
end
CALLED = ->(run) { run.sub("c.add(nil); ", "").sub("c.rows.clear; ", "") }

# The ones where the hold is the only guard, and one of each other kind.
ALONE = /\A(?:1|4|6|10|11|12|13|14|16|22|24|29|39|40|43|49|57) /
CASES = FORMS.flat_map do |name, source, run, target|
  local = LOCAL.(source)
  rows = [["#{name}, written", local, CALLED.(run), target]]
  next rows unless name.match?(ALONE) && WRITTEN.(source) { _1 } != WRITTEN.(source) { "" }

  handed = WRITTEN.(local) { "take((#{_1}))" }.sub("  def title = @title\n", "  def title = @title\n  def take(x) = @title = x\n  private :take\n")
  given = WRITTEN.(local) { "return (#{_1})" }.sub("  def title = @title\n", "")
  rows << ["#{name}, handed on", handed, CALLED.(run), target]
  rows << ["#{name}, given back", given, CALLED.(run).sub("; c.title", "").sub("Cart.new.tap(&:fill).title", "Cart.new.fill"), "Cart#fill"]
end.freeze
