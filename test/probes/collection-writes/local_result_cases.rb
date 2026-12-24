CASES = [["LR1 a new object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    return (Shop.new)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "Cart.new.fill",
  "Cart#fill"],
 ["LR2 a call on a constant's object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    return (Shop.new.name)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR3 a string with an element in it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    return (\"a \#{Shop.new.name}\")\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR4 a local from no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    shop = Shop.new\n" +
  "    return (shop.name)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR5 a method that reads no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def label = \"b\"\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    return (label)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR6 an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    (seen.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR7 an element through the reader",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (rows.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR8 an element through another method",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def newest\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.last\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (newest)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR9 an element through a method two away",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def newest\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.last\n" +
  "  end\n" +
  "  def top = newest\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR10 an element kept in another variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def keep\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    @kept = seen.last\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (@kept)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.keep; c.fill",
  "Cart#fill"],
 ["LR11 a numbered parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.each { return (_1) }\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR12 the parameter it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.each { return (it) }\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR13 a block's parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.each { |x| return (x) }\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR14 a local written in a block",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    seen.each { |x| top = x }\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR15 a local written by a pattern",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    case seen\n" +
  "    in [*, top] then return (top)\n" +
  "    end\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR16 a local of a multiple write",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top, low = seen.last, 1\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR17 an element through another object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (Peek.new(self).last)\n" +
  "  end\n" +
  "end\n" +
  "class Peek\n" +
  "  def initialize(cart) = @cart = cart\n" +
  "  def last = @cart.rows.last\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR18 a global variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    $top = seen.last\n" +
  "    return ($top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR19 a class variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    @@top = seen.last\n" +
  "    return (@@top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR20 a constant's list that changes",
  "class Cart\n" +
  "  LIST = [1]\n" +
  "  def add(x) = LIST << \"s\"\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen = LIST\n" +
  "    seen.size\n" +
  "    return (LIST.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR21 a method with a block that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def pick\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    yield(seen)\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (pick { |rows| rows.last })\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR22 the value of an assignment in the value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    ((top = seen.last))\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR23 a frame that writes a local",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    binding.local_variable_set(:top, seen.last)\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR24 a lambda that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    take = -> { seen.last }\n" +
  "    return (take.call)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR25 an object that the collection was handed to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Box.new(seen)\n" +
  "    return (box.last)\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  def initialize(rows) = @rows = rows\n" +
  "  def last = @rows.last\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR27 an argument that chooses the type",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    return (Integer(\"1\", exception: seen.last))\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR28 a rescued exception that holds one",
  "class Held < StandardError\n" +
  "  def initialize(rows) = @rows = rows\n" +
  "  def top = @rows.last\n" +
  "end\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    raise Held.new(seen)\n" +
  "  rescue Held => e\n" +
  "    return (e.top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR29 a set the element went into",
  "require \"set\"\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Set.new([1])\n" +
  "    box.add(seen.last)\n" +
  "    return (box.to_a.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR30 a variable set by name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def keep = @kept = 1\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    instance_variable_set(:@kept, seen.last)\n" +
  "    return (@kept)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.keep; c.fill",
  "Cart#fill"],
 ["LR31 an object that an element was put in",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Box.new\n" +
  "    box.put(seen.last)\n" +
  "    return (box.held)\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  def initialize = @held = 1\n" +
  "  def put(x) = @held = x\n" +
  "  def held = @held\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR32 an attribute that an element was written to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Box.new\n" +
  "    box.held = seen.last\n" +
  "    return (box.held)\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  attr_accessor :held\n" +
  "  def initialize = @held = 1\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR33 a struct's member",
  "Pair = Struct.new(:a)\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Pair.new(1)\n" +
  "    box.a = seen.last\n" +
  "    return (box.a)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR34 a super that passes a local",
  "class Base\n" +
  "  def fill(x) = x\n" +
  "end\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart < Base\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill(x)\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    x = seen.last\n" +
  "    return (super)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill(1)",
  "Cart#fill"],
 ["LR35 arguments handed on with no name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def one(x) = x\n" +
  "  def pick(*)\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (one(*))\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    pick(*seen)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR36 every argument handed on",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def one(x) = x\n" +
  "  def pick(...)\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (one(...))\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    pick(seen.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR37 a keyword that names the local alone",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def one(top:) = top\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = seen.last\n" +
  "    return (one(top:))\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR38 a method that yields what its block gives",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def pick = yield\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    return (pick { newest })\n" +
  "  end\n" +
  "  def newest\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.last\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR39 a local that a loop writes later",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    2.times do\n" +
  "      return (top)\n" +
  "      top = seen.last\n" +
  "    end\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR40 a local that an operator changes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    top &&= seen.last\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR41 a thread's value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    Thread.current[:top] = seen.last\n" +
  "    return (Thread.current[:top])\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR42 a value that an ensure writes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    return (top)\n" +
  "  ensure\n" +
  "    @kept = seen.last\n" +
  "  end\n" +
  "  def top = @kept\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.fill",
  "Cart#fill"],
 ["LR43 a write beside a clear one on its line",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = 1; return (seen.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"],
 ["LR44 a regular expression's named group",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    /(?<top>x)/ =~ \"a\"\n" +
  "    return (top)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill",
  "Cart#fill"]].freeze
