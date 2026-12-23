# Does the type of an override have to hold for a call that runs before Ruby has read the def?

## What is unsure

Ruby runs a class body from top to bottom, so a method that a call reaches while the app still loads may be the one above it:

```ruby
class Box
  def title = "t"
end

class Crate < Box
  EMPTY = new
  FIRST = EMPTY.title # "t", from Box
  def title = 1
end
```

The goals ask for a type that is true of every value.
They do not say whether a value that only a half-loaded app gives counts.
Another file can make the same call while `Crate` is half read, and no text shows that order.

## What the code does now

Where a statement above the def, in the same class body, makes an object of the class or calls the method on self, the result stays `untyped` (`Outline.called_early`, read by `Results`).
This holds only for a method that has another body above or below it, or that overrides one of a library.
A call from another file, or through a method of the class, is not seen: the type is the one that holds once the app is loaded.

## Size

Measured on the four target applications at main 501d331e with this change: no result is held by it, and no false finding depends on it.

## What would settle it

A sentence in the goals on whether types speak of the loaded app alone, or a real app where such a call runs.
