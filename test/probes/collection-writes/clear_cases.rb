# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A def that names a collection other code changes keeps the type of an
# instance variable whose value reads nothing that the collection can reach.
# CV1 to CV5 are the ones typed for that; in each other case the value
# comes from the collection by a way of its own.
OPEN = "class Shop\n  def name = \"a\"\n  def find(x) = \"b\"\nend\nclass Cart\n  def initialize = @seen = [1]\n  def add(x) = @seen << \"s\"\n  def rows = @seen\n  def title = @title\n"
RUN = "c = Cart.new; c.add(nil); c.fill; c.title"
CASES = [
  ["CV1 a new object", "#{OPEN}  def fill\n    @seen << 2\n    @title = Shop.new\n  end\nend\n", "Cart.new.tap(&:fill).title", "Cart#title"],
  ["CV2 a call on a constant's object", "#{OPEN}  def fill\n    @seen << 2\n    @title = Shop.new.name\n  end\nend\n", RUN, "Cart#title"],
  ["CV3 a string with an element in it", "#{OPEN}  def fill\n    @seen << 2\n    @title = \"a \#{Shop.new.name}\"\n  end\nend\n", RUN, "Cart#title"],
  ["CV4 a local from no collection", "#{OPEN}  def fill\n    @seen << 2\n    shop = Shop.new\n    @title = shop.name\n  end\nend\n", RUN, "Cart#title"],
  ["CV5 a method that reads no collection", "#{OPEN}  def label = \"b\"\n  def fill\n    @seen << 2\n    @title = label\n  end\nend\n", RUN, "Cart#title"],
  ["CV6 an element", "#{OPEN}  def fill = @title = @seen.last\nend\n", RUN, "Cart#title"],
  ["CV7 an element through the reader", "#{OPEN}  def fill\n    @seen.size\n    @title = rows.last\n  end\nend\n", RUN, "Cart#title"],
  ["CV8 an element through another method", "#{OPEN}  def newest = @seen.last\n  def fill\n    @seen.size\n    @title = newest\n  end\nend\n", RUN, "Cart#title"],
  ["CV9 an element through a method two away", "#{OPEN}  def newest = @seen.last\n  def top = newest\n  def fill\n    @seen.size\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["CV10 an element kept in another variable", "#{OPEN}  def keep = @kept = @seen.last\n  def fill\n    @seen.size\n    @title = @kept\n  end\nend\n", "c = Cart.new; c.add(nil); c.keep; c.fill; c.title", "Cart#title"],
  ["CV11 a numbered parameter", "#{OPEN}  def fill = @seen.each { @title = _1 }\nend\n", RUN, "Cart#title"],
  ["CV12 the parameter it", "#{OPEN}  def fill = @seen.each { @title = it }\nend\n", RUN, "Cart#title"],
  ["CV13 a block's parameter", "#{OPEN}  def fill = @seen.each { |x| @title = x }\nend\n", RUN, "Cart#title"],
  ["CV14 a local written in a block", "#{OPEN}  def fill\n    top = 1\n    @seen.each { |x| top = x }\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["CV15 a local written by a pattern", "#{OPEN}  def fill\n    case @seen\n    in [*, top] then @title = top\n    end\n  end\nend\n", RUN, "Cart#title"],
  ["CV16 a local of a multiple write", "#{OPEN}  def fill\n    top, low = @seen.last, 1\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["CV17 an element through another object", "#{OPEN}  def fill\n    @seen.size\n    @title = Peek.new(self).last\n  end\nend\nclass Peek\n  def initialize(cart) = @cart = cart\n  def last = @cart.rows.last\nend\n", RUN, "Cart#title"],
  ["CV18 a global variable", "#{OPEN}  def fill\n    $top = @seen.last\n    @title = $top\n  end\nend\n", RUN, "Cart#title"],
  ["CV19 a class variable", "#{OPEN}  def fill\n    @@top = @seen.last\n    @title = @@top\n  end\nend\n", RUN, "Cart#title"],
  ["CV20 a constant's list that changes", "class Cart\n  LIST = [1]\n  def add(x) = LIST << \"s\"\n  def title = @title\n  def fill\n    @seen = LIST\n    @seen.size\n    @title = LIST.last\n  end\nend\n", RUN, "Cart#title"],
  ["CV21 a method with a block that gives an element", "#{OPEN}  def pick = yield(@seen)\n  def fill\n    @seen.size\n    @title = pick { |rows| rows.last }\n  end\nend\n", RUN, "Cart#title"],
  ["CV22 the value of an assignment in the value", "#{OPEN}  def fill = @title = (top = @seen.last)\nend\n", RUN, "Cart#title"],
  ["CV23 a frame that writes a local", "#{OPEN}  def fill\n    top = 1\n    binding.local_variable_set(:top, @seen.last)\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["CV24 a lambda that gives an element", "#{OPEN}  def fill\n    take = -> { @seen.last }\n    @title = take.call\n  end\nend\n", RUN, "Cart#title"],
  ["CV25 an object that the collection was handed to", "#{OPEN}  def fill\n    box = Box.new(@seen)\n    @title = box.last\n  end\nend\nclass Box\n  def initialize(rows) = @rows = rows\n  def last = @rows.last\nend\n", RUN, "Cart#title"],
  ["CV26 a new list of literals", "#{OPEN}  def more = @title << nil\n  def fill\n    @seen << 2\n    @title = [1, 2]\n  end\nend\n", "c = Cart.new; c.fill; c.more; c.title", "Cart#title"],
  ["CV27 an argument that chooses the type", "#{OPEN}  def fill\n    @seen << 2\n    @title = Integer(\"1\", exception: @seen.last)\n  end\nend\n", RUN, "Cart#title"],
  ["CV28 a rescued exception that holds one", "class Held < StandardError\n  def initialize(rows) = @rows = rows\n  def top = @rows.last\nend\n#{OPEN}  def fill\n    raise Held.new(@seen)\n  rescue Held => e\n    @title = e.top\n  end\nend\n", RUN, "Cart#title"],
  ["CV29 a set the element went into", "require \"set\"\n#{OPEN}  def fill\n    box = Set.new([1])\n    box.add(@seen.last)\n    @title = box.to_a.last\n  end\nend\n", RUN, "Cart#title"],
  ["CV30 a variable set by name", "#{OPEN}  def keep = @kept = 1\n  def fill\n    @seen.size\n    instance_variable_set(:@kept, @seen.last)\n    @title = @kept\n  end\nend\n", "c = Cart.new; c.keep; c.add(nil); c.fill; c.title", "Cart#title"],
  ["CV31 an object that an element was put in", "#{OPEN}  def fill\n    box = Box.new\n    box.put(@seen.last)\n    @title = box.held\n  end\nend\nclass Box\n  def initialize = @held = 1\n  def put(x) = @held = x\n  def held = @held\nend\n", RUN, "Cart#title"],
  ["CV32 an attribute that an element was written to", "#{OPEN}  def fill\n    box = Box.new\n    box.held = @seen.last\n    @title = box.held\n  end\nend\nclass Box\n  attr_accessor :held\n  def initialize = @held = 1\nend\n", RUN, "Cart#title"],
  ["CV33 a struct's member", "Pair = Struct.new(:a)\n#{OPEN}  def fill\n    box = Pair.new(1)\n    box.a = @seen.last\n    @title = box.a\n  end\nend\n", RUN, "Cart#title"],
  ["CV34 a super that passes a local", "class Base\n  def fill(x) = x\nend\n#{OPEN.sub("class Cart", "class Cart < Base")}  def fill(x)\n    x = @seen.last\n    @title = super\n  end\nend\n", "c = Cart.new; c.add(nil); c.fill(1); c.title", "Cart#title"],
  ["CV35 arguments handed on with no name", "#{OPEN}  def one(x) = x\n  def pick(*)\n    @seen.size\n    @title = one(*)\n  end\n  def fill = pick(*@seen)\nend\n", "c = Cart.new; c.rows.clear; c.add(nil); c.fill; c.title", "Cart#title"],
  ["CV36 every argument handed on", "#{OPEN}  def one(x) = x\n  def pick(...)\n    @seen.size\n    @title = one(...)\n  end\n  def fill = pick(@seen.last)\nend\n", RUN, "Cart#title"],
  ["CV37 a keyword that names the local alone", "#{OPEN}  def one(top:) = top\n  def fill\n    top = @seen.last\n    @title = one(top:)\n  end\nend\n", RUN, "Cart#title"],
  ["CV38 a method that yields what its block gives", "#{OPEN}  def pick = yield\n  def fill\n    @seen.size\n    @title = pick { newest }\n  end\n  def newest = @seen.last\nend\n", RUN, "Cart#title"],
  ["CV39 a local that a loop writes later", "#{OPEN}  def fill\n    top = 1\n    2.times do\n      @title = top\n      top = @seen.last\n    end\n  end\nend\n", RUN, "Cart#title"],
  ["CV40 a local that an operator changes", "#{OPEN}  def fill\n    top = 1\n    top &&= @seen.last\n    @title = top\n  end\nend\n", RUN, "Cart#title"],
  ["CV41 a thread's value", "#{OPEN}  def fill\n    Thread.current[:top] = @seen.last\n    @title = Thread.current[:top]\n  end\nend\n", RUN, "Cart#title"],
  ["CV42 a value that an ensure writes", "#{OPEN}  def fill\n    @title = top\n  ensure\n    @kept = @seen.last\n  end\n  def top = @kept\nend\n", "c = Cart.new; c.add(nil); c.fill; c.fill; c.title", "Cart#title"],
  ["CV43 a write beside a clear one on its line", "#{OPEN}  def fill\n    @seen.size\n    @title = 1; @title = @seen.last\n  end\nend\n", RUN, "Cart#title"],
  ["CV44 a regular expression's named group", "#{OPEN}  def fill\n    @seen.size\n    /(?<top>x)/ =~ \"a\"\n    @title = top\n  end\nend\n", RUN, "Cart#title"]
].freeze
