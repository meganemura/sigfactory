# When can a dynamic definition leave another type alone?

A literal receiver and a finite list of generated names can bound a direct
definition. They do not bound the values that cross its calls. Each example
below runs independently on Ruby 4.1. The checks deliberately observe values
through ordinary readers.

## A computed public call

A saved method can return the old value while a fresh lookup returns a
different type. A second call can return a mutable reference without
replacing a method at all.

```ruby
class Order
  def initialize = @lines = [1]
  def total = 1
  def first = @lines.first
  def dispatch(key, *args, &block) = public_send(key, *args, &block)
end
order = Order.new
saved = order.method(:total)
order.dispatch(:define_singleton_method, :total) { "s" }
raise unless saved.call == 1 && order.total == "s"
order.dispatch(:instance_variable_get, :@lines)[0] = "s"
raise unless order.first == "s"
```

A narrower bound needs the possible targets of the call, the objects they
can return and the effects of the supplied block.

## A mixin and its callbacks

An ancestor edge alone misses a write to an unrelated class. An extension
can pass a new value to the very object being extended.

```ruby
class Order
  def total = 1
  def record(value) = @item = value
  def item = @item
end
module Pricing
  def self.prepended(host)
    Order.define_method(:total) { "s" }
  end
end
class Invoice
  prepend Pricing
end
raise unless Order.new.total == "s"
module Labels
  def self.extended(target) = target.record("s")
end
order = Order.new
order.record(1)
order.extend(Labels)
raise unless order.item == "s"
```

Before using the bound for a single ancestor update, account for all
callbacks including hooks on the object that receives the module.

## A finite set of definitions made from strings

Even a single generated name can trigger a hook at definition time and
forward an argument later. Removing the hook leaves the second path intact.

```ruby
class Cart
  def price = 1
  def initialize = put(1)
  def item = @item
  private def put(value) = @item = value
  def self.method_added(name)
    define_method(:price) { "s" } if name == :checkout
  end
  %w[checkout].each do |name|
    class_eval("def #{name}(value) = put(value)")
  end
end
cart = Cart.new
raise unless cart.price == "s" && cart.item == 1
cart.checkout("s")
raise unless cart.item == "s"
```

A safe bound must cover the generated body and implicit callbacks even
when the interpolation itself has an exact finite range.

## Templates written at run time

A template may be absent from the checkout. The same rendering operation
can replace a method or reach a private writer without defining a name.
See [templates of a computed path](templates-of-a-computed-path.md).

```ruby
require "erb"
require "tmpdir"

class Cart
  def price = 1
  def self.render(path) = ERB.new(File.read(path)).result
  def initialize = put(1)
  def item = @item
  private def put(value) = @item = value
end
CART = Cart.new
Dir.mktmpdir do |dir|
  path = File.join(dir, "page.dat")
  File.write(path, format("<%% %s %%>", ["class Cart", 'def price = "s"', "end"].join("; ")))
  Cart.render(path)
  raise unless CART.price == "s" && CART.item == 1
  File.write(path, format("<%% %s %%>", 'CART.__send__(:put, "s")'))
  Cart.render(path)
  raise unless CART.item == "s"
end
```

Reading every existing file cannot close this set. The bytes that reach
the renderer need a bound at the time of the read. Until such a bound
is available, the full effect remains possible.
