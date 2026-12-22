# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A def that names a collection other code changes keeps the type of an
# instance variable it writes from a scalar literal, or from a parameter it
# names nowhere else, with SIGFACTORY_COLLECTION_WRITES=1; the cases run
# with the switch off and on. CW1 to CW3 are the ones the switch types.
OPEN = "class Cart\n  def initialize = fill(\"a\")\n  def add(x) = @seen << x\n  def title = @title\n"
CASES = [
  ["CW1 a parameter named once", "#{OPEN}  private def fill(title)\n    @seen = [1]\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW2 a literal", "#{OPEN}  private def fill(title)\n    @seen = [1]\n    @title = 3\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW3 a parameter beside a pushed one", "class Cart\n  def initialize = fill(\"a\", 2)\n  def add(x) = @seen << x\n  def title = @title\n  private def fill(title, count)\n    @seen = [1]\n    @seen << count\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW4 a parameter written before the write", "#{OPEN}  private def fill(title)\n    @seen = [nil]\n    title = @seen.last\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW5 a parameter written in a block", "#{OPEN}  private def fill(title)\n    @seen = [nil]\n    @seen.each { title = _1 }\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW6 a block parameter of the same name", "#{OPEN}  private def fill(title)\n    @seen = [nil]\n    @seen.each { |title| @title = title }\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW7 two writes on one line", "#{OPEN}  private def fill(title)\n    @seen = [1]\n    @seen << nil\n    @title = title; @title = @seen.last\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW8 a binding writes the parameter", "#{OPEN}  private def fill(title)\n    @seen = [1]\n    binding.local_variable_set(:title, 5)\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW9 a string run in the frame writes the parameter", "#{OPEN}  private def fill(title)\n    @seen = [1]\n    eval(\"title = 5\")\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW10 a literal and a later write from the collection", "#{OPEN}  def pick = @title = @seen.last\n  private def fill(title)\n    @seen = [1]\n    @title = nil\n  end\nend\n", "c = Cart.new; c.add(\"s\"); c.pick; c.title", "Cart#title"],
  ["CW11 the collection held in the parameter too", "class Cart\n  def initialize = fill([1])\n  def add(x) = @seen.first << x\n  def last = @one.last\n  private def fill(one)\n    @seen = [one]\n    @one = one\n  end\nend\n", "c = Cart.new; c.add(\"s\"); c.last", "Cart#last"],
  ["CW12 a parameter that is a collection changed through the variable", "class Cart\n  def initialize = start\n  def start\n    list = [1]\n    fill(list)\n  end\n  def add(x) = @list << x\n  def last = @list.last\n  private def fill(list)\n    @seen = [1]\n    @seen << 2\n    @list = list\n  end\nend\n", "c = Cart.new; c.add(\"s\"); c.last", "Cart#last"],
  ["CW13 a super that takes the parameter", "class Base\n  def fill(title) = title << 1\nend\nclass Cart < Base\n  def initialize = start\n  def start = fill([\"a\"])\n  def add(x) = @seen << x\n  def last = @title.last\n  private def fill(title)\n    super\n    @seen = [1]\n    @title = title\n  end\nend\n", "Cart.new.last", "Cart#last"],
  ["CW14 a nested def with a parameter of the name", "#{OPEN}  private def fill(title)\n    @seen = [nil]\n    def inner(title) = @title = title\n    inner(@seen.last)\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW15 a multiple write beside the write", "#{OPEN}  private def fill(title)\n    @seen = [nil]\n    @title = title\n    @title, @b = @seen.last, 1\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW16 a default that reads the collection", "class Cart\n  def initialize\n    @seen = [1]\n    @seen << nil\n    fill\n  end\n  def title = @title\n  private def fill(title = @seen.last)\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"],
  ["CW17 a second caller that passes an element", "#{OPEN}  def again = fill(@seen.last)\n  private def fill(title)\n    @seen = [1]\n    @title = title\n  end\nend\n", "c = Cart.new; c.add(nil); c.again; c.title", "Cart#title"],
  ["CW18 a conditional write of the parameter", "#{OPEN}  private def fill(title)\n    @seen = [nil]\n    title &&= @seen.last\n    @title = title\n  end\nend\n", "Cart.new.title", "Cart#title"]
].freeze
