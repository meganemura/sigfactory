# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A private method's parameters are typed by the calls on self, so any other
# way to call it has to keep them untyped: a class that makes it public
# again, and a block that runs on an instance.
CART = "class Cart\n  def show = loud(\"a\")\n  def title = @title\n  private def loud(text) = @title = text\nend\n"
RUN = "class Run\n  def go(x) = x.loud(5)\nend\n"
CASES = [
  ["PC1 only calls on self", CART, "c = Cart.new; c.show; c.title", "Cart#title"],
  ["PC2 a subclass makes it public", "#{CART}class Box < Cart\n  public :loud\nend\n#{RUN}", "c = Box.new; Run.new.go(c); c.title", "Cart#title"],
  ["PC3 a list makes it public", "#{CART}class Box < Cart\n  public(*private_instance_methods)\nend\n#{RUN}", "c = Box.new; Run.new.go(c); c.title", "Cart#title"],
  ["PC4 an array makes it public", "#{CART}class Box < Cart\n  public %i[loud]\nend\n#{RUN}", "c = Box.new; Run.new.go(c); c.title", "Cart#title"],
  ["PC5 public called on the class", "#{CART}Class.new(Cart)\nclass Box < Cart\nend\nBox.public(\"lo\" + \"ud\")\n#{RUN}", "c = Box.new; Run.new.go(c); c.title", "Cart#title"],
  ["PC6 protected, called on another instance", "#{CART}class Box < Cart\n  protected :loud\n  def go(x) = x.loud(5)\nend\n", "c = Box.new; Box.new.go(c); c.title", "Cart#title"],
  ["PC7 instance_eval beside a method of the name", "#{CART}class Other\n  def go(c) = c.instance_eval { loud(5) }\n  def loud(x) = x\nend\n", "c = Cart.new; Other.new.go(c); c.title", "Cart#title"],
  ["PC8 the same with self written", "#{CART}class Other\n  def go(c) = c.instance_exec(5) { |n| self.loud(n) }\n  def loud(x) = x\nend\n", "c = Cart.new; Other.new.go(c); c.title", "Cart#title"],
  ["PC9 a lambda run on an instance", "#{CART}class Other\n  def go(c)\n    body = -> { loud(5) }\n    c.instance_exec(&body)\n  end\n  def loud(x) = x\nend\n", "c = Cart.new; Other.new.go(c); c.title", "Cart#title"],
  ["PC10 a def in the block", "#{CART}class Other\n  def go(c)\n    c.instance_eval { def shout = loud(5) }\n    c.shout\n  end\n  def loud(x) = x\nend\n", "c = Cart.new; Other.new.go(c); c.title", "Cart#title"],
  ["PC11 a bare new in a block run on the class", "class Cart\n  def initialize(text) = @title = text\n  def title = @title\n  def self.open = new(\"a\")\nend\nclass Other\n  def initialize(x) = @x = x\n  def self.go(k) = k.class_eval { new(5) }\nend\n", "Cart.open; Other.go(Cart).title", "Cart#title"],
  ["PC13 an iterator of the app's own that runs its block on another object", "#{CART}class Pile\n  def initialize(cart) = @cart = cart\n  def map(&) = @cart.instance_exec(&)\nend\nclass Other\n  def go(c) = c.map { loud(5) }\n  def loud(x) = x\nend\n", "c = Cart.new; Other.new.go(Pile.new(c)); c.title", "Cart#title"],
  ["PC12 a block of the class itself", "class Cart\n  def show = [1].each { loud(\"a\") }\n  def title = @title\n  private def loud(text) = @title = text\nend\n", "c = Cart.new; c.show; c.title", "Cart#title"]
].freeze
