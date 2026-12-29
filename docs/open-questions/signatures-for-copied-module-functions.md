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

## Size

There are two places on each side. Without a direct singleton member,
Steep uses the extension at singleton calls. With generated signatures,
out of four. The command prints the two singleton places as missing in
`typing-list`.

## What would settle it

Identify the copied definition and both final visibilities across all
reopenings that can change them. Resolve the RBS extension to the
actual module, including a same-named constant inside the module.
Show that keeping the handwritten extension makes the checker enforce
its argument and result types, and that an independent singleton
definition keeps its own signature.
