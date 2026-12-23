# A call that nil cannot answer

`x.tell` with `x` an `Item` or nil raises for nil. Where it returns, its value is what `Item#tell` gives. A rule on paper takes that type during body inference: for the round, the project's signatures give NilClass the name with `-> bot`.

```bash
bin/probe --checker scarp verification/nil_calls/cases.rb        # 70 forms
bin/probe --checker scarp verification/nil_calls/ways_out.rb     # 63: a stale nil, by the way a value leaves the def
WITHOUT=1 bin/probe ...                                          # the same with no such declaration
TAKEN=1 bin/probe ... ways_out.rb                                # the same with a stale Item
```

The rule is not built here. Each project declares the names on NilClass in a signature of its own.

## What it gave, on dfb0d2ad8

`cases.rb`: 29 of the 70 have a type that holds, 12 without the declaration. A `rescue`, a modifier, an `ensure`, a thread, and a local or an instance variable written ahead of the call are right: the checker joins them. `x.tell = 5` is right too, since its value is the right-hand side. One has a wrong type, with Steep and scarp alike.

That one is the call on **nil alone**. What the checker takes for nil may hold something else, since a block, a lambda, or a loop wrote it:

```ruby
x = nil
[Item.new].each { |one| x = one }
y = if flag
  x.tell      # -> bot, so the checker drops this branch
  "a"
else
  1
end
keep(y)       # Integer, and it gets "a"
```

The def's own result stays untyped, and yet the value leaves by other ways. `ways_out.rb` crosses seven ways to write `x` with nine ways out. 20 of the 63 have a wrong type: an argument, a keyword, an instance variable, another object's `initialize`, and the result of a method that hands its parameter back, each after a block, a lambda, `times`, and `while`. Without the declaration there is none, since the refused call leaves the branch in.

## Conditions

1. **A name is out where some call of it has a receiver that the checker types nil alone**, `list.map(&:tell)` on a list of nil included. That is one question for the name, and it closes all 20. Holding the def is not enough.
2. **A file with `using` of a module that is not the app's own** has no such name: a refinement is not among the ancestors that the boot shows.
3. The four conditions of the paper stand. The one on interfaces is needed: with `to_proc` on nil, Steep types `[3].map(&nothing)` as an Array, and it is an Enumerator.

## Found on the way, without the rule

A local that a block writes loses that mark when another local carries what is read of it.

```ruby
x = Item.new
[Other.new].each { |one| x = one }
y = x.tell
keep(y)       # Integer, and it gets :other
```

`TAKEN=1 WITHOUT=1`: four ways out have a wrong type with both checkers (an argument, a keyword, an instance variable, another object's `initialize`). `keep(x.tell)` on one line is held. With the rule the same holds for an `Item` or nil. The fifth HOLE it prints, "a method below", is the script's own: its expression hands a text over.
