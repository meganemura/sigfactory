CASES = [["CA1 a new object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    take((Shop.new))\n" +
  "  end\n" +
  "end\n",
  "Cart.new.tap(&:fill).title",
  "Cart#title"],
 ["CA2 a call on a constant's object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    take((Shop.new.name))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA3 a string with an element in it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    take((\"a \#{Shop.new.name}\"))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA4 a local from no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    shop = Shop.new\n" +
  "    take((shop.name))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA5 a method that reads no collection",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def label = \"b\"\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    take((label))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA6 an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill = take((@seen.last))\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA7 an element through the reader",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    take((rows.last))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA8 an element through another method",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def newest = @seen.last\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    take((newest))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA9 an element through a method two away",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def newest = @seen.last\n" +
  "  def top = newest\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    take((top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA10 an element kept in another variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def keep = @kept = @seen.last\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    take((@kept))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.keep; c.fill; c.title",
  "Cart#title"],
 ["CA11 a numbered parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill = @seen.each { take((_1)) }\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA12 the parameter it",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill = @seen.each { take((it)) }\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA13 a block's parameter",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill = @seen.each { |x| take((x)) }\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA14 a local written in a block",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    @seen.each { |x| top = x }\n" +
  "    take((top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA15 a local written by a pattern",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    case @seen\n" +
  "    in [*, top] then take((top))\n" +
  "    end\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA16 a local of a multiple write",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    top, low = @seen.last, 1\n" +
  "    take((top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA17 an element through another object",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    take((Peek.new(self).last))\n" +
  "  end\n" +
  "end\n" +
  "class Peek\n" +
  "  def initialize(cart) = @cart = cart\n" +
  "  def last = @cart.rows.last\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA18 a global variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    $top = @seen.last\n" +
  "    take(($top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA19 a class variable",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @@top = @seen.last\n" +
  "    take((@@top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA20 a constant's list that changes",
  "class Cart\n" +
  "  LIST = [1]\n" +
  "  def add(x) = LIST << \"s\"\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen = LIST\n" +
  "    @seen.size\n" +
  "    take((LIST.last))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA21 a method with a block that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def pick = yield(@seen)\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    take((pick { |rows| rows.last)) }\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA22 the value of an assignment in the value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill = take(((top = @seen.last)))\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA23 a frame that writes a local",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    binding.local_variable_set(:top, @seen.last)\n" +
  "    take((top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA24 a lambda that gives an element",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    take = -> { @seen.last }\n" +
  "    take((take.call))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA25 an object that the collection was handed to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    box = Box.new(@seen)\n" +
  "    take((box.last))\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  def initialize(rows) = @rows = rows\n" +
  "  def last = @rows.last\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA27 an argument that chooses the type",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen << 2\n" +
  "    take((Integer(\"1\", exception: @seen.last)))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA28 a rescued exception that holds one",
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
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    raise Held.new(@seen)\n" +
  "  rescue Held => e\n" +
  "    take((e.top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA29 a set the element went into",
  "require \"set\"\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    box = Set.new([1])\n" +
  "    box.add(@seen.last)\n" +
  "    take((box.to_a.last))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA30 a variable set by name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def keep = @kept = 1\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    instance_variable_set(:@kept, @seen.last)\n" +
  "    take((@kept))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.keep; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA31 an object that an element was put in",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    box = Box.new\n" +
  "    box.put(@seen.last)\n" +
  "    take((box.held))\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  def initialize = @held = 1\n" +
  "  def put(x) = @held = x\n" +
  "  def held = @held\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA32 an attribute that an element was written to",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    box = Box.new\n" +
  "    box.held = @seen.last\n" +
  "    take((box.held))\n" +
  "  end\n" +
  "end\n" +
  "class Box\n" +
  "  attr_accessor :held\n" +
  "  def initialize = @held = 1\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA33 a struct's member",
  "Pair = Struct.new(:a)\n" +
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    box = Pair.new(1)\n" +
  "    box.a = @seen.last\n" +
  "    take((box.a))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA34 a super that passes a local",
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
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill(x)\n" +
  "    x = @seen.last\n" +
  "    take((super))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill(1); c.title",
  "Cart#title"],
 ["CA35 arguments handed on with no name",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def one(x) = x\n" +
  "  def pick(*)\n" +
  "    @seen.size\n" +
  "    take((one(*)))\n" +
  "  end\n" +
  "  def fill = pick(*@seen)\n" +
  "end\n",
  "c = Cart.new; c.rows.clear; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA36 every argument handed on",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def one(x) = x\n" +
  "  def pick(...)\n" +
  "    @seen.size\n" +
  "    take((one(...)))\n" +
  "  end\n" +
  "  def fill = pick(@seen.last)\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA37 a keyword that names the local alone",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def one(top:) = top\n" +
  "  def fill\n" +
  "    top = @seen.last\n" +
  "    take((one(top:)))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA38 a method that yields what its block gives",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def pick = yield\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    take((pick { newest)) }\n" +
  "  end\n" +
  "  def newest = @seen.last\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA39 a local that a loop writes later",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    2.times do\n" +
  "      take((top))\n" +
  "      top = @seen.last\n" +
  "    end\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA40 a local that an operator changes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    top = 1\n" +
  "    top &&= @seen.last\n" +
  "    take((top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA41 a thread's value",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    Thread.current[:top] = @seen.last\n" +
  "    take((Thread.current[:top]))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA42 a value that an ensure writes",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    take((top))\n" +
  "  ensure\n" +
  "    @kept = @seen.last\n" +
  "  end\n" +
  "  def top = @kept\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.fill; c.title",
  "Cart#title"],
 ["CA43 a write beside a clear one on its line",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    @title = 1; take((@seen.last))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"],
 ["CA44 a regular expression's named group",
  "class Shop\n" +
  "  def name = \"a\"\n" +
  "  def find(x) = \"b\"\n" +
  "end\n" +
  "class Cart\n" +
  "  def initialize = @seen = [1]\n" +
  "  def add(x) = @seen << \"s\"\n" +
  "  def rows = @seen\n" +
  "  def title = @title\n" +
  "  def take(x) = @title = x\n" +
  "  private :take\n" +
  "  def fill\n" +
  "    @seen.size\n" +
  "    /(?<top>x)/ =~ \"a\"\n" +
  "    take((top))\n" +
  "  end\n" +
  "end\n",
  "c = Cart.new; c.add(nil); c.fill; c.title",
  "Cart#title"]].freeze
