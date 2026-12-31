# When does a handwritten extension also type a copied module function?

## What is unsure

A module can write a private instance method and copy it to its singleton
class. A signature can describe the shared method through an extension.

```ruby
module Box
  module_function

  def label(value) = value.to_s
  private_class_method :label
end
```

```rbs
module Box
  extend ::Box

  private
  def label: (String value) -> String
end
```

The singleton copy and the original method can diverge. Reopening the
module and defining a new instance `label` leaves the old singleton copy
in place. A new singleton definition or a visibility directive can
also change only one side.

## What the code does now

The generator writes a separate singleton declaration when the signatures
have no direct singleton member. The generated declaration can override
the type from the extension. `typing-list` then shows the singleton slots
as untyped. An explicit `private def self.label` states the type for the
singleton copy when the source contract justifies it.

## The same body can return two types

Run this example on its own (Ruby 4.1.0).

```ruby
module Box
  module_function
  def value = "1"
  def label = value
end

item = Object.new.extend(Box)
read = -> { [Box.label, item.send(:label)] }
p read.call

module Box
  private
  def value = 1
end

p read.call
p Box.method(:label).source_location == item.method(:label).source_location
p [Box.respond_to?(:label), item.private_methods.include?(:label)]
```

The pairs are `["1", "1"]` and `["1", 1]`. The last two lines print
`true` and `[true, true]`. Only the instance helper changed. Inside
`label`, Ruby sends `value` to the receiver of that call. The module
still has the original singleton helper.

A type inferred from the instance result alone would put `Integer`
on a singleton call that returns a string. Tracking every definition
and visibility change of `label` alone misses this case. Before sharing
a result, check that the proposed type covers the helper results on
both receivers, or keep the two results separate. This example tests
Ruby dispatch only.

## Size

Read on 2026-12-31, with Steep 2.2.0 and Ruby 3.4.8, on the example above and on two reopenings of it.

With the extension alone, a call of `label(1)` inside the module is refused for the `Integer`.
A call of `Box.label(1)` outside the module is refused as a missing method, because the instance declaration is private.
Ruby raises `NoMethodError` for that outside call, since `private_class_method` made the copy private.
An untyped `def self.label: (untyped value) -> untyped` beside the extension makes Steep report nothing, including the inside call of `label(1)`.
A private `def self.label: (String value) -> String` makes Steep refuse `Integer` on both the inside call and the outside call.
Ruby still raises `NoMethodError` for the outside call.

After `module_function`, a second `def label` that returns its argument leaves the singleton copy in place.
Ruby returns `"1"` for `Box.label(1)`, and an object that includes the module returns `1` for `label(1)`.
With the extension alone and `def label: (String value) -> String`, Steep still refuses `Integer` on `Box.label(1)`.

A later `def Box.label` that calls `upcase` replaces the copy.
Ruby returns `"A"` for `Box.label("a")` and raises `NoMethodError` for `Box.label(1)`.
With the extension alone and `def label: (untyped value) -> untyped`, Steep reports nothing for `Box.label(1)`.

So the extension types a singleton call only while the signature has no direct singleton member, and that type is the instance declaration.
A singleton definition that the instance declaration does not describe is not checked.

## What would settle it

Identify the copied definition and both final visibilities across all
reopenings that can change them. Resolve the RBS extension to the
actual module, including a same-named constant inside the module.
Show that keeping the handwritten extension makes the checker enforce
its argument and result types, and that an independent singleton
definition keeps its own signature.
