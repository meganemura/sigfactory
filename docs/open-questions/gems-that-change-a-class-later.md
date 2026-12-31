# May a type stand on it that no gem changes a class of the application when the application calls the gem later?

## What is unsure

A gem can mix a module into the class it is handed, or define a method on a module of its own, in a method that the application calls after it has booted:

```ruby
module Kit
  def self.widen(on) = on.include(Wide)
end

class Order
  def self.widen = Kit.widen(self)
end
```

The booted application does not hold `Wide` above `Order` yet, and no text of the application names it.
Where `Wide` has a method that `Order` has too, or a `to_str` that lets a record stand for a text, a type written for `Order` may not hold after the call.

## What the code does now

What the boot ran is in what the process shows, and a text of the application that mixes a module in or defines a method later takes the types away (`ClosedWorld.mixins_later`, `Redefined.definitions`).
The code of a gem is read for the names it hands to the application's own methods (`Facts#library_calls`) and for the methods that define one by a name they are handed (`Facts#name_definers`).
It is not read for a mixin on what it is handed, or for a definition on a module of its own, that runs later.
So the types stand there, which is not the safe side: every type of an application would go as soon as one gem in its bundle has such a method, and Active Support alone has several.

## Size

Not measured in applications.
Two invented forms in a booted copy of the fixture shop, one that mixes in and one that defines, give a wrong type, with and without the rule for a record of Devise.
Across 6,124 Ruby files (81,173 `def`s) in installed gems on 2026-12-31, 114 `def`s (0.14%) in 96 files (1.57%) call `include`, `prepend`, or `extend` with a parameter as the receiver, so the surface of gem-side mixers is small enough for a `NameDefiners`-style pass.

## What would settle it

`NameDefiners` for mixers: each method of a library that mixes a module into what it is handed, and each call of the application that reaches one with a class of its own.
A gem's method that takes no class, as `Wide.open!`, needs the definitions in its body as well, held against the modules that the application's classes have.
