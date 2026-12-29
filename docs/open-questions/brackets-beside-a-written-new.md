# May `Book[...]` take the types that a signature of `Book.new` says?

## What is unsure

Ruby gives a class of `Data.define` or `Struct.new` one function under two names, `new` and `[]`.
A person who writes a signature for `new` alone gets no finding for the same mistake in brackets.

```ruby
Book = Data.define(:title) # def self.new: (String title) -> instance

Book.new(42) # refused
Book[42]     # passes, and title is typed String while it holds 42
```

## What the code does now

`Signatures` writes `[]` with untyped arguments (`record_methods`).
A signature that a person writes for `[]` itself is read, and is the way to close the gap.

## Size

One plain gem had 25 classes whose `[]` was written so.
No wrong call was seen there.

## What would settle it

A form that copies the types and refuses no right code.
Two forms were tried, an alias of `new` and the argument types alone.
Both checkers then refused these, which Ruby runs and the present form accepts:

- `Novel[42]`, where `class Novel < Book` has `def initialize(title:) = super(title: title.to_s)` and a signature of its own `new`.
  A list of the uses of `Book` in the text does not find every such class: `Base = self` in the body of `Book`, `Kinds.add(self)`, and `Book.new("a").class` each lead to one.
  A `[]` of its own on each class below may answer this.
- `Book[ENV["A"]] if ENV["A"]`, while `Book.new(ENV["A"]) if ENV["A"]` passes.
  The line holds two calls of the name `[]`, and `TestedValues` asks for the calls of a line by their name alone.
  The class of the receiver tells them apart only where the name is written in full.
- `Book["a"]` where the signature says that `new` is private, and `Novel["a"].blurb` where it says `-> Book`, with the alias alone.

The alias also gave a wrong type: with `private_class_method :new` and the true line `def self.new: (Integer title) -> bot`, a variable written `a ? "x" : Book[7]` was typed `String`.
