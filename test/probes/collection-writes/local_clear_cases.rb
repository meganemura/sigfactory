CASES = [["LV1 a new object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    @title = Shop.new\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "Cart.new.tap(&:fill).title",
  "Cart#title"],
 ["LV2 a call on a constant's object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    @title = Shop.new.name\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV3 a string with an element in it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    @title = \"a \#{Shop.new.name}\"\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV4 a local from no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    shop = Shop.new\n" +
  "    @title = shop.name\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV5 a method that reads no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def label = \"b\"\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    @title = label\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV6 an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    @title = seen.last\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV7 an element through the reader",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = rows.last\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV8 an element through another method",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def newest\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.last\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = newest\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV9 an element through a method two away",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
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
  "    @title = top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV10 an element kept in another variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def keep\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    @kept = seen.last\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = @kept\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.keep; c.fill; c.title",
  "Cart#title"],
 ["LV11 a numbered parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.each { @title = _1 }\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV12 the parameter it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.each { @title = it }\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV13 a block's parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.each { |x| @title = x }\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV14 a local written in a block",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    seen.each { |x| top = x }\n" +
  "    @title = top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV15 a local written by a pattern",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    case seen\n" +
  "    in [*, top] then @title = top\n" +
  "    end\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV16 a local of a multiple write",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top, low = seen.last, 1\n" +
  "    @title = top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV17 an element through another object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = Peek.new(self).last\n" +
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
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV18 a global variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    $top = seen.last\n" +
  "    @title = $top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV19 a class variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    @@top = seen.last\n" +
  "    @title = @@top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV20 a constant's list that changes",
  "class Cart\n" +
  "  LIST = [1]\n" +
  "  def add(x) = LIST << \"s\"\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen = LIST\n" +
  "    seen.size\n" +
  "    @title = LIST.last\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV21 a method with a block that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def pick\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    yield(seen)\n" +
  "  end\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = pick { |rows| rows.last }\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV22 the value of an assignment in the value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    @title = (top = seen.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV23 a frame that writes a local",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    binding.local_variable_set(:top, seen.last)\n" +
  "    @title = top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV24 a lambda that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    take = -> { seen.last }\n" +
  "    @title = take.call\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV25 an object that the collection was handed to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Box.new(seen)\n" +
  "    @title = box.last\n" +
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
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV26 a new list of literals",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def more = @title << nil\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    @title = [1, 2]\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.more; c.title",
  "Cart#title"],
 ["LV27 an argument that chooses the type",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen << 2\n" +
  "    @title = Integer(\"1\", exception: seen.last)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV28 a rescued exception that holds one",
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
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    raise Held.new(seen)\n" +
  "  rescue Held => e\n" +
  "    @title = e.top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV29 a set the element went into",
  "require \"set\"\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Set.new([1])\n" +
  "    box.add(seen.last)\n" +
  "    @title = box.to_a.last\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV30 a variable set by name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def keep = @kept = 1\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    instance_variable_set(:@kept, seen.last)\n" +
  "    @title = @kept\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.keep; c.fill; c.title",
  "Cart#title"],
 ["LV31 an object that an element was put in",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Box.new\n" +
  "    box.put(seen.last)\n" +
  "    @title = box.held\n" +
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
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV32 an attribute that an element was written to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Box.new\n" +
  "    box.held = seen.last\n" +
  "    @title = box.held\n" +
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
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV33 a struct's member",
  "Pair = Struct.new(:a)\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    box = Pair.new(1)\n" +
  "    box.a = seen.last\n" +
  "    @title = box.a\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV34 a super that passes a local",
  "class Base\n" +
  "  def fill(x) = x\n" +
  "end\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart < Base\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill(x)\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    x = seen.last\n" +
  "    @title = super\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill(1); c.title",
  "Cart#title"],
 ["LV35 arguments handed on with no name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def one(x) = x\n" +
  "  def pick(*)\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = one(*)\n" +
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
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV36 every argument handed on",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def one(x) = x\n" +
  "  def pick(...)\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = one(...)\n" +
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
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV37 a keyword that names the local alone",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def one(top:) = top\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = seen.last\n" +
  "    @title = one(top:)\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV38 a method that yields what its block gives",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def pick = yield\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = pick { newest }\n" +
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
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV39 a local that a loop writes later",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    2.times do\n" +
  "      @title = top\n" +
  "      top = seen.last\n" +
  "    end\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV40 a local that an operator changes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    top = 1\n" +
  "    top &&= seen.last\n" +
  "    @title = top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV41 a thread's value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    Thread.current[:top] = seen.last\n" +
  "    @title = Thread.current[:top]\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV42 a value that an ensure writes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    @title = top\n" +
  "  ensure\n" +
  "    @kept = seen.last\n" +
  "  end\n" +
  "  def top = @kept\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.fill; c.title",
  "Cart#title"],
 ["LV43 a write beside a clear one on its line",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    @title = 1; @title = seen.last\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"],
 ["LV44 a regular expression's named group",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def rows = [1].push(\"s\")\n" +
  "  def title = @title\n" +
  "  def fill\n" +
  "    seen = [1]\n" +
  "    Grow.new.on(seen)\n" +
  "    seen.size\n" +
  "    /(?<top>x)/ =~ \"a\"\n" +
  "    @title = top\n" +
  "  end\n" +
  "end\n" +
  "class Grow\n" +
  "  def on(list) = send(:more, list)\n" +
  "  def more(list) = list << \"s\"\n" +
  "end\n",
  "c = Cart.new; c.fill; c.title",
  "Cart#title"]].freeze
