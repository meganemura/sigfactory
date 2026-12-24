CASES = [["CR1 a new object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    return (Shop.new)\n" +
  "  end\n" +
  "end\n",
  "Cart.new.fill",
  "Cart#fill"],
 ["CR2 a call on a constant's object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    return (Shop.new.name)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR3 a string with an element in it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    return (\"a \#{Shop.new.name}\")\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR4 a local from no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    shop = Shop.new\n" +
  "    return (shop.name)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR5 a method that reads no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def label = \"b\"\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    return (label)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR6 an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill = (@seen.last)\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR7 an element through the reader",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    return (rows.last)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR8 an element through another method",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def newest = @seen.last\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    return (newest)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR9 an element through a method two away",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def newest = @seen.last\n" +
  "  def top = newest\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR10 an element kept in another variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def keep = @kept = @seen.last\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    return (@kept)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.keep; c.fill",
  "Cart#fill"],
 ["CR11 a numbered parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill = @seen.each { return (_1) }\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR12 the parameter it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill = @seen.each { return (it) }\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR13 a block's parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill = @seen.each { |x| return (x) }\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR14 a local written in a block",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    @seen.each { |x| top = x }\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR15 a local written by a pattern",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    case @seen\n" +
  "    in [*, top] then return (top)\n" +
  "    end\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR16 a local of a multiple write",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    top, low = @seen.last, 1\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR17 an element through another object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    return (Peek.new(self).last)\n" +
  "  end\n" +
  "end\n" +
  "class Peek\n" +
  "  def initialize(cart) = @cart = cart\n" +
  "  def last = @cart.rows.last\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR18 a global variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    $top = @seen.last\n" +
  "    return ($top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR19 a class variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @@top = @seen.last\n" +
  "    return (@@top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR20 a constant's list that changes",
  "class Cart\n" +
  "  LIST = [1]\n" +
  "  def add(x) = LIST << \"s\"\n" +
  "  def fill\n" +
  "    @seen = LIST\n" +
  "    @seen.size\n" +
  "    return (LIST.last)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR21 a method with a block that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def pick = yield(@seen)\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    return (pick { |rows| rows.last })\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR22 the value of an assignment in the value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill = ((top = @seen.last))\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR23 a frame that writes a local",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    binding.local_variable_set(:top, @seen.last)\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR24 a lambda that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    take = -> { @seen.last }\n" +
  "    return (take.call)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR25 an object that the collection was handed to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    box = Box.new(@seen)\n" +
  "    return (box.last)\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  def initialize(rows) = @rows = rows\n" +
  "  def last = @rows.last\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR27 an argument that chooses the type",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    return (Integer(\"1\", exception: @seen.last))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR28 a rescued exception that holds one",
  "class Held < StandardError\n" +
  "  def initialize(rows) = @rows = rows\n" +
  "  def top = @rows.last\n" +
  "end\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    raise Held.new(@seen)\n" +
  "  rescue Held => e\n" +
  "    return (e.top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR29 a set the element went into",
  "require \"set\"\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    box = Set.new([1])\n" +
  "    box.add(@seen.last)\n" +
  "    return (box.to_a.last)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR30 a variable set by name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def keep = @kept = 1\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    instance_variable_set(:@kept, @seen.last)\n" +
  "    return (@kept)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.keep; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR31 an object that an element was put in",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    box = Box.new\n" +
  "    box.put(@seen.last)\n" +
  "    return (box.held)\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  def initialize = @held = 1\n" +
  "  def put(x) = @held = x\n" +
  "  def held = @held\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR32 an attribute that an element was written to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    box = Box.new\n" +
  "    box.held = @seen.last\n" +
  "    return (box.held)\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  attr_accessor :held\n" +
  "  def initialize = @held = 1\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR33 a struct's member",
  "Pair = Struct.new(:a)\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    box = Pair.new(1)\n" +
  "    box.a = @seen.last\n" +
  "    return (box.a)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR34 a super that passes a local",
  "class Base\n" +
  "  def fill(x) = x\n" +
  "end\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart < Base\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill(x)\n" +
  "    x = @seen.last\n" +
  "    return (super)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill(1)",
  "Cart#fill"],
 ["CR35 arguments handed on with no name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def one(x) = x\n" +
  "  def pick(*)\n" +
  "    @seen.size\n" +
  "    return (one(*))\n" +
  "  end\n" +
  "  def fill = pick(*@seen)\n" +
  "end\n",
  "c = Cart.new; c.rows.clear; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR36 every argument handed on",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def one(x) = x\n" +
  "  def pick(...)\n" +
  "    @seen.size\n" +
  "    return (one(...))\n" +
  "  end\n" +
  "  def fill = pick(@seen.last)\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR37 a keyword that names the local alone",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def one(top:) = top\n" +
  "  def fill\n" +
  "    top = @seen.last\n" +
  "    return (one(top:))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR38 a method that yields what its block gives",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def pick = yield\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    return (pick { newest })\n" +
  "  end\n" +
  "  def newest = @seen.last\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR39 a local that a loop writes later",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    2.times do\n" +
  "      return (top)\n" +
  "      top = @seen.last\n" +
  "    end\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR40 a local that an operator changes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    top &&= @seen.last\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR41 a thread's value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    Thread.current[:top] = @seen.last\n" +
  "    return (Thread.current[:top])\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR42 a value that an ensure writes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    return (top)\n" +
  "  ensure\n" +
  "    @kept = @seen.last\n" +
  "  end\n" +
  "  def top = @kept\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.fill",
  "Cart#fill"],
 ["CR43 a write beside a clear one on its line",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    @title = 1; return (@seen.last)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"],
 ["CR44 a regular expression's named group",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    /(?<top>x)/ =~ \"a\"\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill",
  "Cart#fill"]].freeze
